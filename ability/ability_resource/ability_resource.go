package ability_resource

import (
	"context"
	"errors"
	"github.com/0xdevelop/project_template_go/api/api_auth/api_auth_common"
	"github.com/0xdevelop/project_template_go/api/api_supported_methods"
	"github.com/0xdevelop/project_template_go/common/app_path"
	"github.com/0xdevelop/project_template_go/common/resource"
	"github.com/0xdevelop/project_template_go/config"
)

func controller() (resource.Controller, error) {
	root, err := app_path.ExecutableDir()
	return resource.Controller{Root: root, Sets: config.ConfiguredResourceSets()}, err
}
func Status(ctx context.Context, input interface{}) (interface{}, error) {
	p, ok := api_auth_common.InputObject(input)
	if !ok {
		return nil, errors.New("resource arguments must be object")
	}
	id, ok := api_auth_common.RequiredString(p, "set")
	if !ok {
		return nil, errors.New("resource set required")
	}
	c, err := controller()
	if err != nil {
		return nil, err
	}
	return c.Status(ctx, id)
}
func Prepare(ctx context.Context, input interface{}) (interface{}, error) {
	p, ok := api_auth_common.InputObject(input)
	if !ok {
		return nil, errors.New("resource arguments must be object")
	}
	id, ok := api_auth_common.RequiredString(p, "set")
	if !ok {
		return nil, errors.New("resource set required")
	}
	token, ok := api_auth_common.RequiredString(p, "confirmation_token")
	if !ok || len(token) != 64 {
		return nil, resource.ErrConfirmationRequired
	}
	c, err := controller()
	if err != nil {
		return nil, err
	}
	return c.Prepare(ctx, id, token)
}
func LoadAPIMethods() {
	api_supported_methods.AddMethod(&api_supported_methods.SupportedMethod{Name: "resource.status", Description: "查询已配置的资源集合和最近一次下载字节快照。查询不会触发下载。任务状态见 task.get。", APIKeyAllowed: true, InputSchema: api_auth_common.InputSchema(map[string]interface{}{"set": api_auth_common.StringSchema("", 1, 128)}, "set"), Execute: Status})
	api_supported_methods.AddMethod(&api_supported_methods.SupportedMethod{Name: "resource.prepare", Description: "确认 resource.status 返回的指纹后，提交持久异步任务准备指定资源集合。后续业务由调用方启动。", Async: true, APIKeyAllowed: true, InputSchema: api_auth_common.InputSchema(map[string]interface{}{"set": api_auth_common.StringSchema("", 1, 128), "confirmation_token": api_auth_common.StringSchema("", 64, 64)}, "set", "confirmation_token"), Execute: Prepare})
}
