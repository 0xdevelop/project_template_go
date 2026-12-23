package app_path

import (
	"path/filepath"
	"runtime"
	"testing"
)

func TestAppPathDataRoot(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	bundle := filepath.Join(home, "sample.app", "Contents", "MacOS")
	ordinary := filepath.Join(home, "sample", "Contents", "MacOS")
	for _, dir := range []string{home, ordinary, bundle} {
		want := dir
		if dir == bundle && runtime.GOOS == "darwin" {
			want = filepath.Join(home, "Library", "Application Support", "sample")
		}
		got, err := DataRoot(dir, "sample")
		if err != nil || got != want {
			t.Fatalf("DataRoot(%s) = %s, %v, want %s", dir, got, err, want)
		}
	}
}
