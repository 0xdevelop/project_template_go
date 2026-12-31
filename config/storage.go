package config

import (
	"github.com/0xdevelop/project_template_go/common/app_path"
	"github.com/0xdevelop/xjbBox/xjb_storage"
)

// StorageConfig 返回启动时传给 xjb_storage 的配置。选库规则见 docs/storage.md。
func (cfg *FileConfig) StorageConfig() xjb_storage.XJBStorageConfig {
	var storage xjb_storage.XJBStorageConfig
	if cfg.StorageCfg != nil {
		storage = *cfg.StorageCfg
	}
	var shared []xjb_storage.XJBStorageDBType
	if storage.Mysql == nil && cfg.MysqlCfg != nil {
		storage.Mysql = cfg.MysqlCfg
		shared = append(shared, xjb_storage.XJBStorageDBTypeMysql)
	}
	if storage.Sqlite == nil && cfg.SqliteCfg != nil {
		storage.Sqlite = cfg.SqliteCfg
		shared = append(shared, xjb_storage.XJBStorageDBTypeSqlite)
	}
	if storage.Postgres == nil && cfg.PostgresCfg != nil {
		storage.Postgres = cfg.PostgresCfg
		shared = append(shared, xjb_storage.XJBStorageDBTypePostgres)
	}
	if storage.Redis == nil {
		storage.Redis = cfg.RedisCfg
	}
	selected := storage.Primary != xjb_storage.XJBStorageDBTypeUnknown ||
		storage.Mysql != nil && storage.Mysql.Enabled ||
		storage.Sqlite != nil && storage.Sqlite.Enabled ||
		storage.Postgres != nil && storage.Postgres.Enabled
	if !selected && len(shared) == 1 {
		storage.Primary = shared[0]
	}
	return storage
}

// mergeDatabaseAliases 把别名键的值填进 SDK 字段，加载配置后调用一次。
func (cfg *FileConfig) mergeDatabaseAliases() {
	merge := func(alias, target *string) {
		if *target == "" {
			*target, *alias = *alias, ""
		}
	}
	if mysql := cfg.MysqlCfg; mysql != nil {
		merge(&mysql.DBAddress, &mysql.DBHost)
	}
	if sqlite := cfg.SqliteCfg; sqlite != nil {
		merge(&sqlite.Path, &sqlite.DBFilePath)
	}
	if postgres := cfg.PostgresCfg; postgres != nil {
		merge(&postgres.DBAddress, &postgres.DBHost)
		merge(&postgres.SSLMode, &postgres.DBSSLMode)
	}
	if redis := cfg.RedisCfg; redis != nil {
		merge(&redis.Password, &redis.Pwd)
		if redis.DBIndex != nil && redis.SocketBuck == 0 {
			redis.SocketBuck, redis.DBIndex = *redis.DBIndex, nil
		}
	}
}

// resolveSqlitePath 把相对路径的库文件定位到程序数据目录。
func resolveSqlitePath(root string, sqlite *xjb_storage.XJBStorageConfigSqlite) error {
	if sqlite == nil {
		return nil
	}
	for _, path := range []*string{&sqlite.Path, &sqlite.DBFilePath} {
		if *path == "" {
			continue
		}
		resolved, err := app_path.Resolve(root, *path)
		if err != nil {
			return err
		}
		*path = resolved
	}
	return nil
}
