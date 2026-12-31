package config

import "github.com/0xdevelop/project_template_go/common/resource"

func ConfiguredResourceSets() map[string]*resource.Config {
	if GlobalConfig == nil {
		return nil
	}
	return GlobalConfig.ResourceCfg
}
