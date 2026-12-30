// Package ability_resource 提供资源集合的查询和准备。只处理运维配置过的集合，不接受调用方传入的地址或路径。
package ability_resource

import (
	"context"
	"errors"

	"github.com/0xdevelop/project_template_go/common/app_path"
	"github.com/0xdevelop/project_template_go/common/resource"
	"github.com/0xdevelop/project_template_go/config"
	"github.com/0xdevelop/xjbBox/xjb_api_services"
)

// 资源准备失败时调用方能处理的情况。其他失败原因只进服务日志。
var businessErrors = map[error]*xjb_api_services.XJBAPIError{
	resource.ErrSetUnavailable:       {Code: 20101, Message: "resource set is unavailable"},
	resource.ErrConfirmationRequired: {Code: 20102, Message: "resource download awaiting confirmation"},
	resource.ErrDownloadDisabled:     {Code: 20103, Message: "resource download is disabled"},
	resource.ErrIntegrity:            {Code: 20104, Message: "resource integrity verification failed"},
	resource.ErrPreparationFailed:    {Code: 20105, Message: "resource preparation failed"},
}

type statusInput struct {
	Set string `json:"set" jsonschema:"资源集合名"`
}

type prepareInput struct {
	Set               string `json:"set" jsonschema:"资源集合名"`
	ConfirmationToken string `json:"confirmation_token" jsonschema:"resource.status 返回的确认指纹"`
}

// APIMethods 返回本包提供的方法。
func APIMethods() []xjb_api_services.XJBAPIMethod {
	return []xjb_api_services.XJBAPIMethod{
		xjb_api_services.APIKeyMethod("resource.status", "查询资源集合和最近一次下载进度，不会触发下载", status),
		xjb_api_services.APIKeyMethod("resource.prepare", "确认指纹后在后台准备资源集合，用 task.get 查询结果", prepare).RunAsync(),
	}
}

func status(ctx context.Context, input statusInput) (resource.Snapshot, error) {
	resources, err := controller()
	if err != nil {
		return resource.Snapshot{}, err
	}
	snapshot, err := resources.Status(ctx, input.Set)
	return snapshot, businessError(err)
}

func prepare(ctx context.Context, input prepareInput) (resource.Snapshot, error) {
	resources, err := controller()
	if err != nil {
		return resource.Snapshot{}, err
	}
	snapshot, err := resources.Prepare(ctx, input.Set, input.ConfirmationToken)
	return snapshot, businessError(err)
}

func controller() (resource.Controller, error) {
	root, err := app_path.ExecutableDir()
	return resource.Controller{Root: root, Sets: config.ConfiguredResourceSets()}, err
}

func businessError(err error) error {
	for cause, business := range businessErrors {
		if errors.Is(err, cause) {
			return business
		}
	}
	return err
}
