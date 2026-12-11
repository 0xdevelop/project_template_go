package custom_cmd

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"time"

	"github.com/0xdevelop/project_template_go/config"
)

type releaseAsset struct {
	Name   string `json:"name"`
	Digest string `json:"digest"`
}

type releaseInfo struct {
	TagName string         `json:"tag_name"`
	Assets  []releaseAsset `json:"assets"`
}

type updateSettings struct {
	UpdateType  string
	UpstreamURL string
}

func loadUpdateSettings(configPath string) (updateSettings, error) {
	s := updateSettings{
		UpdateType:  "github-release",
		UpstreamURL: config.OnlineUpdateUpstreamURL,
	}
	raw, err := os.ReadFile(configPath)
	if err != nil {
		if os.IsNotExist(err) {
			return s, nil
		}
		return s, err
	}
	type wire struct {
		Update *struct {
			UpdateType  string `yaml:"update_type"`
			UpstreamURL string `yaml:"upstream_url"`
		} `yaml:"update"`
	}
	// Minimal parse via line scan to avoid pulling GlobalConfig / logging.
	lines := strings.Split(string(raw), "\n")
	inUpdate := false
	for _, line := range lines {
		trim := strings.TrimSpace(line)
		if strings.HasPrefix(trim, "#") {
			continue
		}
		if !inUpdate {
			if trim == "update:" || strings.HasPrefix(trim, "update:") {
				inUpdate = true
			}
			continue
		}
		if len(line) > 0 && (line[0] != ' ' && line[0] != '\t') && !strings.HasPrefix(trim, "#") {
			break
		}
		key, val, ok := strings.Cut(trim, ":")
		if !ok {
			continue
		}
		key = strings.TrimSpace(key)
		val = strings.TrimSpace(val)
		if i := strings.Index(val, " #"); i >= 0 {
			val = strings.TrimSpace(val[:i])
		}
		val = strings.Trim(val, `"'`)
		switch key {
		case "update_type":
			if val != "" {
				s.UpdateType = val
			}
		case "upstream_url":
			if val != "" {
				s.UpstreamURL = val
			}
		}
	}
	_ = wire{}
	return s, nil
}

func detectArch() string {
	switch runtime.GOARCH {
	case "amd64", "arm64":
		return runtime.GOARCH
	default:
		return runtime.GOARCH
	}
}

func releaseAPIURL(upstreamURL string) (string, error) {
	if v := strings.TrimSpace(os.Getenv("UPDATE_RELEASE_API_URL")); v != "" {
		return v, nil
	}
	re := regexp.MustCompile(`(?i)github\.com/([^/]+)/([^/]+)/releases/latest/download/`)
	m := re.FindStringSubmatch(upstreamURL)
	if m == nil {
		return "", fmt.Errorf("upstream_url must be a GitHub latest/download URL")
	}
	return fmt.Sprintf("https://api.github.com/repos/%s/%s/releases/latest", m[1], m[2]), nil
}

func resolveUpstreamURL(tpl, version, arch string) string {
	u := strings.ReplaceAll(tpl, "{version}", version)
	u = strings.ReplaceAll(u, "{arch}", arch)
	return u
}

func fetchLatestRelease(apiURL string) (*releaseInfo, error) {
	req, err := http.NewRequest(http.MethodGet, apiURL, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Accept", "application/vnd.github+json")
	client := &http.Client{Timeout: 60 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		body, _ := io.ReadAll(io.LimitReader(resp.Body, 512))
		return nil, fmt.Errorf("latest release HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(body)))
	}
	var info releaseInfo
	if err := json.NewDecoder(resp.Body).Decode(&info); err != nil {
		return nil, err
	}
	if strings.TrimSpace(info.TagName) == "" {
		return nil, fmt.Errorf("latest release missing tag_name")
	}
	return &info, nil
}

func assetDigest(info *releaseInfo, assetName string) (string, error) {
	for _, a := range info.Assets {
		if a.Name == assetName {
			if strings.TrimSpace(a.Digest) == "" {
				return "", fmt.Errorf("asset %s has no digest", assetName)
			}
			return a.Digest, nil
		}
	}
	return "", fmt.Errorf("asset %s not listed in latest release", assetName)
}

func parseDigest(digest string) (algo, hexSum string, err error) {
	digest = strings.TrimSpace(digest)
	if digest == "" {
		return "", "", fmt.Errorf("empty digest")
	}
	if i := strings.Index(digest, ":"); i >= 0 {
		algo = strings.ToLower(digest[:i])
		hexSum = strings.ToLower(digest[i+1:])
	} else {
		algo = "sha256"
		hexSum = strings.ToLower(digest)
	}
	if algo != "sha256" {
		return "", "", fmt.Errorf("unsupported digest algo %s", algo)
	}
	return algo, hexSum, nil
}

func downloadWithProgress(url, dest string) error {
	resp, err := http.Get(url)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("download HTTP %d", resp.StatusCode)
	}
	f, err := os.Create(dest)
	if err != nil {
		return err
	}
	defer f.Close()

	var total int64 = resp.ContentLength
	var written int64
	buf := make([]byte, 32*1024)
	lastPrint := time.Now()
	for {
		n, rerr := resp.Body.Read(buf)
		if n > 0 {
			if _, werr := f.Write(buf[:n]); werr != nil {
				return werr
			}
			written += int64(n)
			if time.Since(lastPrint) > 200*time.Millisecond || rerr == io.EOF {
				if total > 0 {
					fmt.Printf("\rdownload %d/%d bytes (%.0f%%)", written, total, float64(written)*100/float64(total))
				} else {
					fmt.Printf("\rdownload %d bytes", written)
				}
				lastPrint = time.Now()
			}
		}
		if rerr == io.EOF {
			break
		}
		if rerr != nil {
			return rerr
		}
	}
	fmt.Printf("\rdownload done: %d bytes\n", written)
	return nil
}

func verifySHA256File(path, digest string) error {
	_, want, err := parseDigest(digest)
	if err != nil {
		return err
	}
	f, err := os.Open(path)
	if err != nil {
		return err
	}
	defer f.Close()
	h := sha256.New()
	if _, err := io.Copy(h, f); err != nil {
		return err
	}
	got := hex.EncodeToString(h.Sum(nil))
	if got != want {
		return fmt.Errorf("sha256 mismatch: got %s want %s", got, want)
	}
	fmt.Printf("sha256 ok %s\n", got)
	return nil
}

func assetNameFromURL(u string) string {
	return path.Base(u)
}

func sameVersion(current, latest string) bool {
	return strings.TrimSpace(current) == strings.TrimSpace(latest)
}

func prepareDownloadURL(settings updateSettings, tag string) (finalURL, asset string, err error) {
	if settings.UpdateType != "" && settings.UpdateType != "github-release" {
		return "", "", fmt.Errorf("unsupported update_type %q", settings.UpdateType)
	}
	finalURL = resolveUpstreamURL(settings.UpstreamURL, tag, detectArch())
	asset = assetNameFromURL(finalURL)
	if asset == "" || asset == "." || asset == "/" {
		return "", "", fmt.Errorf("cannot derive asset name from %s", finalURL)
	}
	return finalURL, asset, nil
}

func cacheDir(appDir string) (string, error) {
	dir := filepath.Join(appDir, "tmp", "online-update")
	if err := os.MkdirAll(dir, 0755); err != nil {
		return "", err
	}
	return dir, nil
}
