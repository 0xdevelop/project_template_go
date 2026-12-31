[← 返回 README](../README.md)

# 给项目增加接口

协议、鉴权、账户、API key 和异步任务都由 xjbBox 的 [xjb_api_services](https://github.com/0xdevelop/xjbBox/tree/main/xjb_api_services) 提供。项目只写业务方法，不改底层。

可以直接照抄的完整代码在 [`ability/ability_example_test.go`](../ability/ability_example_test.go)，它不会编进成品。

## 三步加一个方法

1. 在 `ability` 下建业务子包，写一个普通函数，入参用结构体声明。
2. 在子包的 `APIMethods()` 里登记，按谁能调用选一个函数。
3. 在 `ability/ability.go` 的 `APIMethods()` 里加一行，把子包汇总进来。

```go
// ability/ability_order/ability_order.go
type orderInput struct {
    OrderID string `json:"order_id" jsonschema:"订单编号"`
}

func APIMethods() []xjb_api_services.XJBAPIMethod {
    return []xjb_api_services.XJBAPIMethod{
        xjb_api_services.PublicMethod("product.list", "浏览商品", listProducts),
        xjb_api_services.LoginMethod("order.get", "查询我的订单", getOrder),
        xjb_api_services.LoginMethod("order.export", "导出我的订单", exportOrders).RunAsync(),
        xjb_api_services.APIKeyMethod("order.sync", "同步我的订单", syncOrders),
    }
}
```

| 函数 | 匿名 | API key（第三方程序） | 登录（自有客户端） |
|---|---|---|---|
| `PublicMethod` | ✅ | ✅ | ✅ |
| `APIKeyMethod` | ❌ | ✅ | ✅ |
| `LoginMethod` | ❌ | ❌ | ✅ |

删除方法就删掉那一行，改准入方式就换一个函数。改完运行 `./gen_api_docs.sh` 更新 [方法清单](api_methods.md)。

## 查看有哪些方法

- 开发时看 [`docs/api_methods.md`](api_methods.md)，或打开调试台按准入方式筛选。
- 在代码里打印：`fmt.Print(xjb_api_services.Methods(api.Options(nil, nil)))`，按三种准入方式分组。

## 账户和 API key

内置方法已经覆盖，不用自己写：

| 要做的事 | 方法 |
|---|---|
| 注册、登录、刷新、退出 | `auth.register`、`auth.login.email`、`auth.jwt_token.refresh`、`auth.logout` |
| 新增、查看、吊销、删除 API key | `auth.api_key.issue`、`.list`、`.revoke`、`.delete` |
| 查当前凭证是谁的 | `auth.jwt_token.check` |

API key 前缀是 `config/config.go` 的 `APIKeyPrefix`，实例化时由 `new_project.sh` 写入。

## 使用外部身份系统

`auth_cfg.auth_type: bridge` 时，用户和令牌都归外部身份系统，配置样例见 `example_files/config_local_auth_bridge.yaml`。

用户在身份系统登出后，已经发出的令牌到过期前仍然有效，要由本服务拦下：

1. 在 `api/api.go` 的 `Options` 里设置 `options.Auth.Bridge.RevocationStore`。单实例用 `xjb_api_services.NewMemoryRevocationStore()`；多个实例必须自己实现共享存储，例如用 Redis，否则各实例的登出状态不一致。
2. 写一个登出方法，在身份系统登出成功后调用 `xjb_api_services.RevokeBridgeUser(ctx, caller.UserID)`。

不设置时只验证签名，启动日志会提示登出后的令牌仍可用。

## 常用写法

| 需要 | 写法 |
|---|---|
| 知道是谁在调用 | `xjb_api_services.Caller(ctx)`，同步和异步通用 |
| 返回业务失败 | `&xjb_api_services.XJBAPIError{Code: 20001, Message: "…"}`，错误码从 20000 开始 |
| 读写数据库 | `xjb_storage.Instance().DB(ctx)` |
| 功能域用独立的库 | `xjb_storage.New(...)`，见[功能域各用自己的实例](storage.md#功能域各用自己的实例) |
| 新建业务表 | 把模型加进 `ability/ability.go` 的 `Models()` |
| 上报异步进度 | `xjb_api_services.AsyncTask(ctx).UpdateProgress(ctx, 50, "…")` |
| 所有方法执行完统一做点事 | 在 `api/api.go` 的 `Options` 里设 `BeforeReturn` |

异步方法中断后会重跑，必须可以重复执行。

## 不要暴露给成品使用者

- 方法说明和参数说明会展示给调用方，不要写表名、内部服务或实现方式。
- 未归为业务错误的失败，对外一律是内部错误，原因只在服务日志里。
- 调试台和 `/docs_api` 只在 debug、test 模式启动，release 不提供。
- `Methods` 的结果含准入方式，只供开发使用，不要做成接口返回。
