package ability

import (
	"context"
	"fmt"
	"log"

	"github.com/0xdevelop/xjbBox/xjb_api_services"
)

// 本文件教怎么给项目增加方法。它是测试文件，不会编进成品，可以放心照抄后改成自己的业务。

// 入参是普通结构体，字段说明会展示给调用方。带 omitempty 的字段可选，其余必填。
type orderInput struct {
	OrderID string `json:"order_id" jsonschema:"订单编号"`
}

type order struct {
	OrderID string `json:"order_id"`
	Owner   string `json:"owner"`
}

// 公开方法：不需要凭证，拿不到调用方。
func listProducts(context.Context, struct{}) ([]string, error) {
	return []string{"book", "pen"}, nil
}

// 需要身份的方法：Caller 对登录用户和第三方 API key 用法相同。
func getOrder(ctx context.Context, input orderInput) (*order, error) {
	caller, err := xjb_api_services.Caller(ctx)
	if err != nil {
		return nil, err
	}
	if input.OrderID == "" {
		// 调用方能处理的失败用业务错误，本项目的错误码从 20000 开始。其他 error 只进日志，对外是内部错误。
		return nil, &xjb_api_services.XJBAPIError{Code: 20001, Message: "order not found"}
	}
	return &order{OrderID: input.OrderID, Owner: caller.UserID}, nil
}

// 耗时方法：写法不变，登记时加 RunAsync。中断后会重跑，必须可以重复执行。
func exportOrders(ctx context.Context, _ struct{}) (string, error) {
	task := xjb_api_services.AsyncTask(ctx)
	if err := task.UpdateProgress(ctx, 50, "生成文件"); err != nil {
		return "", err
	}
	return "orders-" + task.TaskID + ".csv", nil
}

// 每行一个方法，函数名就是谁能调用。实际项目里写在业务子包的 APIMethods，再到 ability.go 加一行汇总。
func exampleMethods() []xjb_api_services.XJBAPIMethod {
	return []xjb_api_services.XJBAPIMethod{
		xjb_api_services.PublicMethod("product.list", "浏览商品", listProducts),
		xjb_api_services.LoginMethod("order.get", "查询我的订单", getOrder),
		xjb_api_services.LoginMethod("order.export", "导出我的订单", exportOrders).RunAsync(),
		xjb_api_services.APIKeyMethod("order.sync", "同步我的订单", getOrder),
	}
}

// 按谁能调用分组查看方法，不需要启动服务。
func Example_methodsByAccess() {
	fmt.Print(xjb_api_services.XJBAPIMethods(exampleMethods()))
	// Output:
	// public（无需鉴权）1 个
	//   product.list                 浏览商品
	// login（登录后可用）2 个
	//   order.get                    查询我的订单
	//   order.export                 导出我的订单 [异步]
	// api_key（登录或 API key 可用）1 个
	//   order.sync                   同步我的订单
}

// 对所有方法统一做的事写在 BeforeReturn，在 api/api.go 的 Options 里设置。方法执行完、返回之前调用。
func Example_beforeReturn() {
	options := xjb_api_services.XJBAPIOptions{Methods: exampleMethods()}
	options.BeforeReturn = func(ctx context.Context, result xjb_api_services.XJBAPIMethodResult) (interface{}, error) {
		if caller, err := xjb_api_services.Caller(ctx); err == nil {
			log.Printf("audit user=%s method=%s cost=%s failed=%t", caller.UserID, result.Method, result.Elapsed, result.Err != nil)
		}
		return result.Value, result.Err // 返回什么，调用方就收到什么
	}
	_ = options
}
