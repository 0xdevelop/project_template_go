// Package ability 是业务方法的唯一装配入口。父包带子包：每个业务子包提供自己的 APIMethods，由直属父包汇总。
package ability

import (
	"context"
	"slices"

	"github.com/0xdevelop/project_template_go/ability/ability_resource"
	"github.com/0xdevelop/xjbBox/xjb_api_services"
)

const MethodTest = "test"

// APIMethods 返回本项目的全部业务方法。新增业务子包时在这里加一行。
// 怎么写一个方法、怎么选准入方式，见 ability_example_test.go。
func APIMethods() []xjb_api_services.XJBAPIMethod {
	return slices.Concat(
		[]xjb_api_services.XJBAPIMethod{
			xjb_api_services.PublicMethod(MethodTest, "检查 API 调用链是否可用", test),
		},
		ability_resource.APIMethods(),
	)
}

// Models 返回本项目的业务表，启动时自动建表。账户和任务表由 SDK 管理，不要写在这里。
func Models() []interface{} {
	return nil
}

func test(context.Context, struct{}) (string, error) {
	return "this is test method, request is success", nil
}
