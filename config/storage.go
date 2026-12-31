package config

import (
	"github.com/0xdevelop/project_template_go/common/app_path"
	"github.com/0xdevelop/xjbBox/xjb_storage"
)

// StorageConfig 返回程序自身存储的配置，启动时传给 xjb_storage：storage_cfg 选库，连接参数取各数据库的公共配置。
// storage_cfg 里另写了 storage_xxx 的，以那一份为准。
// 什么都没选而公共配置只有一个关系库时，就用那个库。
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

// mergeDatabaseAliases 把公共配置里的别名并进 SDK 字段，业务拿到后可以直接传给 xjb_orm_xxx.New 和 xjb_redis.New。
// 两处都写了的保持原样，由 SDK 打开时报冲突。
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
