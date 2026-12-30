package config

import (
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/0xdevelop/xjbBox/xjb_storage"
)

// 首次启动写出的缺省配置，三种格式都要能原样读回并直接可用。
func TestDefaultConfigCanBeReadBack(t *testing.T) {
	previous := GlobalConfig
	t.Cleanup(func() { GlobalConfig = previous })
	for _, extension := range []string{".yaml", ".json", ".toml"} {
		t.Run(extension, func(t *testing.T) {
			file := filepath.Join(t.TempDir(), "config"+extension)
			if err := SaveConfig(file, generateDefaultConfig()); err != nil {
				t.Fatal(err)
			}
			if err := LoadConfig(file); err != nil {
				t.Fatal(err)
			}
			loaded := GlobalConfig
			storage, err := loaded.StorageCfg.Resolve()
			if err != nil {
				t.Fatal(err)
			}
			if storage.Primary != xjb_storage.XJBStorageDBTypeSqlite || storage.Mysql != nil || storage.Redis != nil {
				t.Fatalf("default storage = %+v", storage)
			}
			if err = loaded.ApiCfg.Validate(); err != nil || loaded.ApiCfg.APICfgMCP.Port != apiPortDefault+1 {
				t.Fatalf("api config = %+v %v", loaded.ApiCfg, err)
			}
			if loaded.AuthCfg.APIKeyPrefix != APIKeyPrefix || *loaded.AuthCfg.Verification.SendIntervalSeconds != 60 || loaded.PolicyCfg.PolicyDuration != "10s" {
				t.Fatalf("auth or policy config was lost: %+v %+v", loaded.AuthCfg, loaded.PolicyCfg)
			}
		})
	}
}

// 换库只改 primary 一个值。
func TestPrimaryAloneSwitchesTheDatabase(t *testing.T) {
	previous := GlobalConfig
	t.Cleanup(func() { GlobalConfig = previous })
	for primary, want := range map[string]xjb_storage.XJBStorageDBType{
		"sqlite": xjb_storage.XJBStorageDBTypeSqlite, "mysql": xjb_storage.XJBStorageDBTypeMysql, "postgresql": xjb_storage.XJBStorageDBTypePostgres,
	} {
		file := filepath.Join(t.TempDir(), "config.yaml")
		content := "storage_cfg:\n  primary: " + primary + "\n  storage_sqlite:\n    path: ./data/app.db\n  storage_mysql:\n    dbname: app\n    dbaddress: 127.0.0.1\n    dbport: 3306\n  storage_postgresql:\n    dbname: app\n    dbaddress: 127.0.0.1\n    dbport: 5432\n    sslmode: disable\n"
		if err := os.WriteFile(file, []byte(content), 0o600); err != nil {
			t.Fatal(err)
		}
		if err := LoadConfig(file); err != nil {
			t.Fatal(err)
		}
		storage, err := GlobalConfig.StorageCfg.Resolve()
		if err != nil || storage.Primary != want {
			t.Fatalf("%s resolved to %v %v", primary, storage.Primary, err)
		}
	}
}

// 旧实例升级时，只写了 mysql_cfg 的配置必须得到能照着改的提示，不能悄悄换成别的库。
func TestLegacyMysqlConfigExplainsTheMigration(t *testing.T) {
	previous := GlobalConfig
	t.Cleanup(func() { GlobalConfig = previous })
	legacy := "mysql_cfg:\n  dbname: app\n  dbuser: app\n  dbport: \"3306\"\n"
	for name, test := range map[string]struct {
		content string
		want    error
	}{
		"legacy only":             {legacy, errLegacyMysql},
		"legacy next to sqlite":   {legacy + "storage_cfg:\n  storage_sqlite:\n    enabled: true\n    path: ./data/app.db\n", errLegacyMysql},
		"already moved":           {legacy + "storage_cfg:\n  storage_mysql:\n    enabled: true\n    dbname: app\n", nil},
		"empty block in old file": {"mysql_cfg: null\nstorage_cfg:\n  storage_sqlite:\n    enabled: true\n    path: ./data/app.db\n", nil},
	} {
		t.Run(name, func(t *testing.T) {
			file := filepath.Join(t.TempDir(), "config.yaml")
			if err := os.WriteFile(file, []byte(test.content), 0o600); err != nil {
				t.Fatal(err)
			}
			if err := LoadConfig(file); !errors.Is(err, test.want) {
				t.Fatalf("error = %v, want %v", err, test.want)
			}
		})
	}
}
