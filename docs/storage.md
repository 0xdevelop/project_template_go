[← 返回 README](../README.md)

# 数据库

每种数据库各有一份独立配置，全项目共用。程序自身的存储由 `storage_cfg.primary` 从中选一个，`main.go` 启动时传给 xjbBox 的 `xjb_storage`，业务代码用 `xjb_storage.Instance().DB(ctx)`。

## 切换数据库

连接参数都可以先写好，换库只改 `primary`：

```yaml
mysql_cfg:
  dbname: project_template_go
  dbuser: project_template_go
  dbpwd: ""
  dbaddress: 127.0.0.1
  dbport: 3306
sqlite_cfg:
  path: ./data/project_template_go.db
storage_cfg:
  primary: sqlite # sqlite、mysql 或 postgresql
```

PostgreSQL 写在 `postgresql_cfg`，Redis 写在 `redis_cfg`，完整示例见 `example_files/config_example.yaml`。

- 只写连接参数不会打开数据库。`primary` 选中的自动打开，还要同时打开其他库时，在那份配置里设 `enabled: true`，再用 `DBByType` 或 `Redis()` 取。
- 已部署的配置不用改。只有 `mysql_cfg` 的继续用 MySQL，写在 `storage_cfg.storage_mysql`、`storage_sqlite` 等位置的继续有效；同一种库两处都写时，以 `storage_cfg` 里的为准。
- `dbtimezone` 写 `UTC` 或 `Asia/Shanghai`，缺省为 UTC。
- 账户、API key 和异步任务都存在主库。
- MySQL 需要 8.0 以上。并发较高时设置 `connmaxopen`，并低于数据库自身的上限。
- 相对路径的 SQLite 文件以程序所在目录为准，macOS 应用包放在用户目录。

## 外部数据源

2026-11-03 用户明确：「storage 是程序本身用的，ability 动态处理的那是基于 gtbox_xxx 新建的实体去实例化处理的」「默认有全局，也能支持独立创建」。

业务运行中连接的外部数据库，用 `xjb_storage.New` 或 `xjb_orm_xxx` 的 `New` 另建实例，自己负责 `Close`，不与程序固定存储混用。

要用公共配置里的库，直接把那一份传进去，其他数据库写法相同：

```go
mysql, err := xjb_orm_mysql.New(config.GlobalConfig.MysqlCfg.XJBORMMysqlConfig)
if err != nil {
	return err
}
defer mysql.Close()
```
