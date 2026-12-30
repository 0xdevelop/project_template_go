// Package api 把本项目的配置和业务方法交给 xjbBox 的 API SDK。
// 协议、鉴权和异步任务都由 SDK 提供，新增业务方法只改 ability，不改这里。
package api

import (
	"github.com/0xdevelop/project_template_go/ability"
	"github.com/0xdevelop/project_template_go/config"
	"github.com/0xdevelop/xjbBox/xjb_api_services"
	"gorm.io/gorm"
)

// Options 汇总启动 API 服务的全部输入。cfg 和 db 为空时只能用来查看方法清单。
func Options(cfg *config.FileConfig, db *gorm.DB) xjb_api_services.XJBAPIOptions {
	options := xjb_api_services.XJBAPIOptions{
		ServerName:    config.ProjectName,
		ServerVersion: config.ProjectVersion,
		DB:            db,
		Methods:       ability.APIMethods(),
	}
	if cfg != nil {
		options.API = cfg.ApiCfg
		options.Auth = cfg.AuthCfg
		options.AsyncTask = cfg.PolicyCfg
	}
	return options
}
