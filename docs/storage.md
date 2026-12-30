[← 返回 README](../README.md)

# 数据库

程序的固定存储由 xjbBox 的 `xjb_storage` 管理，`main.go` 按 `storage_cfg` 打开一次，业务代码用 `xjb_storage.Instance().DB(ctx)`。

## 切换数据库

各数据库的连接参数都可以先写好，换库只改 `primary`：

```yaml
storage_cfg:
  primary: sqlite # sqlite、mysql 或 postgresql
  storage_sqlite:
    path: ./data/project_template_go.db
  storage_mysql:
    dbname: project_template_go
    dbuser: project_template_go
    dbpwd: ""
    dbaddress: 127.0.0.1
    dbport: 3306
```

- `primary` 指定的数据库自动启用。其他数据库需要同时使用时设 `enabled: true`，再用 `DBByType` 取。
- 账户、API key 和异步任务都存在主库。
- MySQL 需要 8.0 以上。并发较高时设置 `connmaxopen`，并低于数据库自身的上限。
- 相对路径的 SQLite 文件以程序所在目录为准，macOS 应用包放在用户目录。

## 从旧配置迁移

旧的根配置 `mysql_cfg` 不再读取，只写了它的实例会拒绝启动并提示改法。字段名不变，移到 `storage_mysql` 下即可，数据不用动：

```yaml
# 旧
mysql_cfg:
  dbname: app
  dbuser: app
  dbpwd: "…"
  dbaddress: 127.0.0.1
  dbport: 3306

# 新
storage_cfg:
  primary: mysql
  storage_mysql:
    dbname: app
    dbuser: app
    dbpwd: "…"
    dbaddress: 127.0.0.1
    dbport: 3306
```

`dbport` 写数字。`dbtimezone` 写 `0`（UTC）或 `1`（上海），缺省为 UTC。

## 外部数据源

2026-11-03 用户明确：「storage 是程序本身用的，ability 动态处理的那是基于 gtbox_xxx 新建的实体去实例化处理的」「默认有全局，也能支持独立创建」。

业务运行中连接的外部数据库，用 `xjb_storage.New` 或 `xjb_orm_xxx` 的 `New` 另建实例，自己负责 `Close`，不与程序固定存储混用。
