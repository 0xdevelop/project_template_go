package config

import (
	"fmt"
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
			storage, err := loaded.StorageConfig().Resolve()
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

const sharedDatabases = `
mysql_cfg:
  dbname: shared
  dbuser: app
  dbaddress: mysql.internal
  dbport: "3306"
  dbtimezone: 0
sqlite_cfg:
  path: ./data/shared.db
postgresql_cfg:
  dbname: shared
  dbuser: app
  dbaddress: pg.internal
  dbport: 5432
  sslmode: disable
redis_cfg:
  addr: 127.0.0.1:6379
  password: secret
  db_index: 3
`

func loadYAML(t *testing.T, content string) *FileConfig {
	t.Helper()
	previous := GlobalConfig
	t.Cleanup(func() { GlobalConfig = previous })
	file := filepath.Join(t.TempDir(), "config.yaml")
	if err := os.WriteFile(file, []byte(content), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := LoadConfig(file); err != nil {
		t.Fatal(err)
	}
	return GlobalConfig
}

// 换库只改 primary 一个值，没选中的库不会打开。
func TestPrimaryAloneSwitchesTheDatabase(t *testing.T) {
	for primary, want := range map[string]xjb_storage.XJBStorageDBType{
		"sqlite": xjb_storage.XJBStorageDBTypeSqlite, "mysql": xjb_storage.XJBStorageDBTypeMysql, "postgresql": xjb_storage.XJBStorageDBTypePostgres,
	} {
		storage, err := loadYAML(t, sharedDatabases+"storage_cfg:\n  primary: "+primary+"\n").StorageConfig().Resolve()
		if err != nil || storage.Primary != want {
			t.Fatalf("%s resolved to %v %v", primary, storage.Primary, err)
		}
		if (storage.Mysql != nil) != (primary == "mysql") || (storage.Sqlite != nil) != (primary == "sqlite") ||
			(storage.Postgres != nil) != (primary == "postgresql") || storage.Redis != nil {
			t.Fatalf("%s also opens other databases: %+v", primary, storage)
		}
	}
}

// 公共数据库配置读进来就能直接传给 xjb_orm_xxx.New 和 xjb_redis.New。
func TestSharedDatabaseConfigsAreReadyToUse(t *testing.T) {
	cfg := loadYAML(t, sharedDatabases)
	if cfg.MysqlCfg.DBHost != "mysql.internal" || cfg.MysqlCfg.DBPort != 3306 || cfg.SqliteCfg.DBFilePath != "./data/shared.db" ||
		cfg.PostgresCfg.DBHost != "pg.internal" || cfg.PostgresCfg.DBSSLMode != "disable" ||
		cfg.RedisCfg.Pwd != "secret" || cfg.RedisCfg.SocketBuck != 3 {
		t.Fatalf("shared configs = %+v %+v %+v %+v", cfg.MysqlCfg, cfg.SqliteCfg, cfg.PostgresCfg, cfg.RedisCfg)
	}
}

// 已部署实例的写法不用改：只有 mysql_cfg 的，和写在 storage_cfg 里面的。
func TestExistingConfigsKeepTheirDatabase(t *testing.T) {
	mysql := "mysql_cfg:\n  dbname: old\n  dbuser: app\n  dbaddress: 127.0.0.1\n  dbport: \"3306\"\n"
	nested := "storage_cfg:\n  storage_sqlite:\n    enabled: true\n    path: ./data/old.db\n  storage_mysql:\n    enabled: false\n    dbname: nested\n    dbport: 3306\n"
	for name, test := range map[string]struct {
		content string
		want    xjb_storage.XJBStorageDBType
	}{
		"only mysql_cfg":           {mysql, xjb_storage.XJBStorageDBTypeMysql},
		"mysql_cfg, sqlite off":    {mysql + "storage_cfg:\n  storage_sqlite:\n    enabled: false\n    path: ./data/old.db\n", xjb_storage.XJBStorageDBTypeMysql},
		"nested in storage_cfg":    {nested, xjb_storage.XJBStorageDBTypeSqlite},
		"nested next to mysql_cfg": {mysql + nested, xjb_storage.XJBStorageDBTypeSqlite},
	} {
		t.Run(name, func(t *testing.T) {
			storage, err := loadYAML(t, test.content).StorageConfig().Resolve()
			if err != nil || storage.Primary != test.want {
				t.Fatalf("resolved to %v %v, want %v", storage.Primary, err, test.want)
			}
		})
	}
	// 两处都写时以 storage_cfg 里的为准，和以前一样。
	storage, err := loadYAML(t, mysql+"storage_cfg:\n  primary: mysql\n  storage_mysql:\n    dbname: nested\n").StorageConfig().Resolve()
	if err != nil || storage.Mysql.DBName != "nested" {
		t.Fatalf("nested mysql was replaced: %+v %v", storage.Mysql, err)
	}
}

// dbtimezone 写时区名或数字都可以，三种格式一致。
func TestMysqlTimeZoneSpellings(t *testing.T) {
	previous := GlobalConfig
	t.Cleanup(func() { GlobalConfig = previous })
	for extension, content := range map[string]string{
		".yaml": "mysql_cfg:\n  dbname: app\n  dbtimezone: %s\n",
		".json": `{"mysql_cfg":{"dbname":"app","dbtimezone":%s}}`,
		".toml": "[mysql_cfg]\ndbname = 'app'\ndbtimezone = %s\n",
	} {
		for text, want := range map[string]int{`0`: 0, `1`: 1, `"UTC"`: 0, `"Asia/Shanghai"`: 1, `"Europe/Paris"`: -1} {
			file := filepath.Join(t.TempDir(), "config"+extension)
			if err := os.WriteFile(file, []byte(fmt.Sprintf(content, text)), 0o600); err != nil {
				t.Fatal(err)
			}
			err := LoadConfig(file)
			if (err != nil) != (want < 0) || err == nil && int(GlobalConfig.MysqlCfg.DBTimeZone) != want {
				t.Fatalf("%s %s: got %+v %v", extension, text, GlobalConfig, err)
			}
		}
	}
}
