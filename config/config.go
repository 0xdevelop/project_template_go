package config

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"strings"

	"github.com/0xdevelop/project_template_go/common/resource"

	"github.com/0xdevelop/project_template_go/frontend/frontend_config"
	"github.com/0xdevelop/xjbBox/xjb_api_services"
	"github.com/0xdevelop/xjbBox/xjb_log"
	"github.com/0xdevelop/xjbBox/xjb_orm/xjb_orm_mysql"
	"github.com/0xdevelop/xjbBox/xjb_orm/xjb_orm_postgres"
	"github.com/0xdevelop/xjbBox/xjb_redis"
	"github.com/0xdevelop/xjbBox/xjb_storage"
	"github.com/goccy/go-json"
	"github.com/goccy/go-yaml"
	"github.com/pelletier/go-toml/v2"

	"github.com/0xdevelop/project_template_go/common/app_path"
)

const (
	ProjectName             = "project_template_go"
	ProjectVersion          = "v0.0.27"
	ProjectBundleID         = "com.project_template_go.project_template_go"
	APIKeyPrefix            = "key_" // 本项目签发的 API key 前缀，发布后不要改，否则已签发的 key 全部失效
	OnlineUpdateUpstreamURL = "https://github.com/0xdevelop/project_template_go/releases/latest/download/project_template_go_linux_{arch}_release_{version}.zip"
	apiPortDefault          = 7095
)

var (
	GlobalConfig *FileConfig
	HardSN       string
)

type TestUIConfig struct {
	Enabled     bool   `yaml:"enabled" json:"enabled" toml:"enabled"`
	BindAddress string `yaml:"bind_address" json:"bind_address" toml:"bind_address" comment:"监听地址（必填）：127.0.0.1 仅本机；0.0.0.0 对外"`
	Port        int    `yaml:"port" json:"port" toml:"port"`
}

type GuiConfig struct {
	Enabled bool `yaml:"enabled" json:"enabled" toml:"enabled" comment:"显示原生窗口。关闭窗口只隐藏界面，服务继续运行"`
}

type OnlineUpdateConfig struct {
	Auto        bool   `yaml:"auto" json:"auto" toml:"auto" comment:"保留兼容，不再用于启动时自动升级；请用命令 update"`
	UpdateType  string `yaml:"update_type" json:"update_type" toml:"update_type" comment:"取包方式，目前为 github-release"`
	UpstreamURL string `yaml:"upstream_url" json:"upstream_url" toml:"upstream_url" comment:"latest release 包地址；{version} 用 latest 标签替换，有 {arch} 时用本机架构替换"`
}

type FileConfig struct {
	ResourceCfg map[string]*resource.Config             `yaml:"resource_cfg" json:"resource_cfg" toml:"resource_cfg"`
	MysqlCfg    *xjb_storage.XJBStorageConfigMysql      `yaml:"mysql_cfg" json:"mysql_cfg" toml:"mysql_cfg" comment:"MySQL，全项目共用"`
	SqliteCfg   *xjb_storage.XJBStorageConfigSqlite     `yaml:"sqlite_cfg" json:"sqlite_cfg" toml:"sqlite_cfg" comment:"SQLite，全项目共用"`
	PostgresCfg *xjb_storage.XJBStorageConfigPostgres   `yaml:"postgresql_cfg" json:"postgresql_cfg" toml:"postgresql_cfg" comment:"PostgreSQL，全项目共用"`
	RedisCfg    *xjb_storage.XJBStorageConfigRedis      `yaml:"redis_cfg" json:"redis_cfg" toml:"redis_cfg" comment:"Redis，全项目共用"`
	StorageCfg  *xjb_storage.XJBStorageConfig           `yaml:"storage_cfg" json:"storage_cfg" toml:"storage_cfg" comment:"程序自身的存储。primary 选用上面哪个数据库"`
	ApiCfg      *xjb_api_services.XJBAPIConfig          `toml:"api_cfg" yaml:"api_cfg" json:"api_cfg" comment:"API configurations"`
	FrontendCfg *frontend_config.FrontendConfig         `yaml:"frontend_cfg" json:"frontend_cfg" toml:"frontend_cfg" comment:"前端页面服务配置"`
	GuiCfg      *GuiConfig                              `yaml:"gui_cfg" json:"gui_cfg" toml:"gui_cfg" comment:"原生窗口。仅 -tags gui 构建生效；缺省或 enabled true 时显示窗口"`
	TestUICfg   *TestUIConfig                           `yaml:"test_ui_cfg" json:"test_ui_cfg" toml:"test_ui_cfg" comment:"开发测试台"`
	AuthCfg     *xjb_api_services.XJBAPIAuthConfig      `yaml:"auth_cfg" json:"auth_cfg" toml:"auth_cfg" comment:"Auth configurations"`
	PolicyCfg   *xjb_api_services.XJBAPIAsyncTaskConfig `yaml:"policy_cfg" json:"policy_cfg" toml:"policy_cfg" comment:"Policy scheduling configurations"`
	UpdateCfg   *OnlineUpdateConfig                     `yaml:"update" json:"update" toml:"update" comment:"在线升级。用命令 update/rollback；不自动升级"`
}

func buildYAMLCommentMap(cfg interface{}, parentPath string) yaml.CommentMap {
	commentMap := yaml.CommentMap{}
	val := reflect.ValueOf(cfg)

	// 处理指针类型
	if val.Kind() == reflect.Ptr {
		if val.IsNil() {
			if parentPath != "" { // 只处理嵌套的nil指针
				val = reflect.New(val.Type().Elem())
			} else {
				return commentMap
			}
		}
		val = val.Elem()
	}

	if val.Kind() != reflect.Struct {
		return commentMap
	}

	typ := val.Type()
	for i := 0; i < typ.NumField(); i++ {
		field := typ.Field(i)

		if !field.IsExported() {
			continue
		}

		// 解析yaml tag
		yamlTag := field.Tag.Get("yaml")
		if yamlTag == "-" {
			continue
		}
		if yamlTag == "" {
			yamlTag = strings.ToLower(field.Name)
		} else if commaIdx := strings.Index(yamlTag, ","); commaIdx != -1 {
			yamlTag = yamlTag[:commaIdx]
		}

		// 修复路径：确保以$开头
		currentPath := parentPath
		if currentPath == "" {
			currentPath = "$." + yamlTag // 根路径
		} else {
			currentPath += "." + yamlTag // 嵌套路径
		}

		// 处理注释
		if comment, ok := field.Tag.Lookup("comment"); ok && comment != "" {
			commentLines := strings.Split(comment, "\n")
			comments := make([]string, 0, len(commentLines))
			for _, line := range commentLines {
				if line != "" {
					comments = append(comments, " "+line)
				}
			}
			commentMap[currentPath] = []*yaml.Comment{
				{
					Texts:    comments,
					Position: yaml.CommentLinePosition,
				},
			}
		}

		// 递归处理嵌套字段
		fieldVal := val.Field(i)
		if !fieldVal.CanInterface() {
			continue
		}

		var nested interface{}
		switch field.Type.Kind() {
		case reflect.Ptr:
			if fieldVal.IsNil() {
				continue
			}
			nested = fieldVal.Interface()
		case reflect.Struct:
			nested = fieldVal.Interface()
		case reflect.Slice:
			if fieldVal.Len() > 0 {
				nested = fieldVal.Index(0).Interface()
			} else if field.Type.Elem().Kind() == reflect.Ptr {
				nested = reflect.New(field.Type.Elem().Elem()).Interface()
			} else {
				nested = reflect.New(field.Type.Elem()).Interface()
			}
		case reflect.Map:
			if fieldVal.Len() > 0 {
				iter := fieldVal.MapRange()
				iter.Next()
				nested = iter.Value().Interface()
			} else {
				nested = reflect.New(field.Type.Elem()).Interface()
			}
		default:
			continue
		}

		nestedComments := buildYAMLCommentMap(nested, currentPath)
		for k, v := range nestedComments {
			commentMap[k] = v
		}
	}
	return commentMap
}

func LoadConfig(file string) error {
	// Decode a fresh snapshot: omitted email/mode fields must not inherit a previous file's delivery route.
	loadedConfig := &FileConfig{}

	buf, err := os.ReadFile(file)
	if err != nil {
		return err
	}

	ext := strings.ToLower(filepath.Ext(file))
	if err := validateAuthDeliveryDocument(buf, ext); err != nil {
		return err
	}
	var decodeErr error
	switch ext {
	case ".yaml", ".yml":
		decodeErr = yaml.Unmarshal(buf, loadedConfig)
	case ".json":
		decodeErr = json.Unmarshal(buf, loadedConfig)
	case ".toml":
		decodeErr = toml.Unmarshal(buf, loadedConfig)
	default:
		if decodeErr = yaml.Unmarshal(buf, loadedConfig); decodeErr != nil {
			if decodeErr = toml.Unmarshal(buf, loadedConfig); decodeErr != nil {
				decodeErr = json.Unmarshal(buf, loadedConfig)
			}
		}
	}
	if decodeErr != nil {
		return decodeErr
	}
	if err := loadedConfig.FrontendCfg.Validate(); err != nil {
		return err
	}
	if err := loadedConfig.PolicyCfg.Validate(); err != nil {
		return err
	}
	if loadedConfig.AuthCfg != nil && loadedConfig.AuthCfg.APIKeyPrefix == "" {
		loadedConfig.AuthCfg.APIKeyPrefix = APIKeyPrefix
	}
	if err := loadedConfig.AuthCfg.Validate(); err != nil {
		return err
	}
	loadedConfig.mergeDatabaseAliases()
	if CurrentApp != nil {
		dir, err := app_path.ExecutableDir()
		if err != nil {
			return err
		}
		root, err := app_path.DataRoot(dir, ProjectName)
		if err != nil {
			return err
		}
		if err = resolveSqlitePath(root, loadedConfig.SqliteCfg); err != nil {
			return err
		}
		if loadedConfig.StorageCfg != nil {
			if err = resolveSqlitePath(root, loadedConfig.StorageCfg.Sqlite); err != nil {
				return err
			}
		}
	}
	GlobalConfig = loadedConfig
	return nil
}

func SaveConfig(file string, content *FileConfig) error {
	if file == "" {
		file = CurrentApp.AppConfigFilePath
	}
	// 写入默认配置文件内容
	var err error
	var buf []byte
	// 根据文件扩展名决定使用哪种解析方式
	ext := strings.ToLower(filepath.Ext(file))
	switch ext {
	case ".yaml", ".yml":
		buf, err = yaml.MarshalWithOptions(content, yaml.WithComment(buildYAMLCommentMap(content, "")))
	case ".json":
		buf, err = json.MarshalIndent(content, "", "    ")
	case ".toml":
		buf, err = toml.Marshal(content)
	default:
		// 未知扩展名 → 优先 yaml，回退 toml，最后 json
		buf, err = yaml.MarshalWithOptions(content, yaml.WithComment(buildYAMLCommentMap(content, "")))
		if err != nil {
			if buf2, err2 := toml.Marshal(content); err2 == nil {
				buf, err = buf2, nil
			} else {
				buf, err = json.MarshalIndent(content, "", "    ")
			}
		}
	}

	if err != nil {
		return fmt.Errorf("无法编码配置文件 [%s]: %w", file, err)
	}
	err = os.WriteFile(file, buf, 0755)
	if err != nil {
		return errors.New(fmt.Sprintf("无法写入配置文件 [%s]: %s", file, err.Error()))
	}

	return nil
}

func generateDefaultConfig() *FileConfig {
	authGateEnabledDefault := true
	emailEnabledDefault := false
	sendIntervalDefault := 60
	// 生成的缺省配置只监听本机；对外部署由运维改成 0.0.0.0，不在代码里兜底。
	bindLocal := "127.0.0.1"
	fileCfg := &FileConfig{
		MysqlCfg: &xjb_storage.XJBStorageConfigMysql{XJBORMMysqlConfig: xjb_orm_mysql.XJBORMMysqlConfig{
			DBName: ProjectName, DBUser: ProjectName, DBHost: bindLocal, DBPort: 3306,
		}},
		SqliteCfg: &xjb_storage.XJBStorageConfigSqlite{Path: "./data/project_template_go.db"},
		PostgresCfg: &xjb_storage.XJBStorageConfigPostgres{XJBORMPostgresConfig: xjb_orm_postgres.XJBORMPostgresConfig{
			DBName: ProjectName, DBUser: ProjectName, DBHost: bindLocal, DBPort: 5432, DBSSLMode: "disable",
		}},
		RedisCfg:   &xjb_storage.XJBStorageConfigRedis{RedisConfig: xjb_redis.RedisConfig{Addr: "127.0.0.1:6379"}},
		StorageCfg: &xjb_storage.XJBStorageConfig{Primary: xjb_storage.XJBStorageDBTypeSqlite},
		ApiCfg: &xjb_api_services.XJBAPIConfig{
			APICfgJsonRPC: &xjb_api_services.XJBAPIConfigJsonRPC{
				Enabled:           true,
				BindAddress:       bindLocal,
				Port:              apiPortDefault,
				EncryptionEnabled: false,
			},
			APICfgMCP: &xjb_api_services.XJBAPIConfigMCP{
				Enabled:          true,
				BindAddress:      bindLocal,
				Port:             apiPortDefault + 1,
				MCPTransportType: xjb_api_services.MCPTransportTypeStreamableHTTP,
			},
			APICfgWebSocket: &xjb_api_services.XJBAPIConfigWebSocket{
				Enabled:     true,
				BindAddress: bindLocal,
				Port:        apiPortDefault + 3,
				AllowedOrigins: []string{
					"127.0.0.1:*",
					"localhost:*",
				},
			},
			APICfgGRPC: &xjb_api_services.XJBAPIConfigGRPC{
				Enabled:     true,
				BindAddress: bindLocal,
				Port:        apiPortDefault + 4,
			},
		},
		FrontendCfg: &frontend_config.FrontendConfig{
			Enabled:     true,
			BindAddress: bindLocal,
			Port:        apiPortDefault + 5,
		},
		GuiCfg: &GuiConfig{
			Enabled: true,
		},
		TestUICfg: &TestUIConfig{
			Enabled:     true,
			BindAddress: bindLocal,
			Port:        apiPortDefault + 2,
		},
		PolicyCfg: &xjb_api_services.XJBAPIAsyncTaskConfig{
			PolicyDuration:               "10s",
			WorkersScaller:               1,
			TaskLifecycleTimeoutEnabled:  false,
			TaskExecuteRetryLimitEnabled: false,
		},
		AuthCfg: &xjb_api_services.XJBAPIAuthConfig{
			Enabled:      &authGateEnabledDefault,
			AuthType:     xjb_api_services.AuthTypeJWT,
			APIKeyPrefix: APIKeyPrefix,
			Email: &xjb_api_services.XJBAPIAuthConfigEmail{
				Enabled:             &emailEnabledDefault,
				Provider:            xjb_api_services.EmailProviderResend,
				ProductName:         ProjectName,
				VerificationSubject: ProjectName + " verification code",
			},
			Verification: &xjb_api_services.XJBAPIAuthConfigVerification{
				CodeTTLSeconds:      10 * 60,
				MaxAttempts:         5,
				SendIntervalSeconds: &sendIntervalDefault,
				HourlySendLimit:     5,
			},
			Session: &xjb_api_services.XJBAPIAuthConfigSession{
				Issuer:                 ProjectName,
				Audience:               ProjectName,
				AccessTokenTTLSeconds:  15 * 60,
				RefreshTokenTTLSeconds: 30 * 24 * 60 * 60,
			},
		},
		UpdateCfg: &OnlineUpdateConfig{
			Auto:        false,
			UpdateType:  "github-release",
			UpstreamURL: OnlineUpdateUpstreamURL,
		},
	}
	return fileCfg
}

func SyncConfigFile(firstRunEnd func(error)) {

	if CurrentApp == nil {
		firstRunEnd(errors.New("App Not Setup "))
		return
	}

	xjb_log.LogInfof("加载配置文件 [%s]", CurrentApp.AppConfigFilePath)
	_, err := os.Stat(CurrentApp.AppConfigFilePath)
	if err != nil && errors.Is(err, os.ErrNotExist) {
		// 获取配置文件的父目录路径
		dir := filepath.Dir(CurrentApp.AppConfigFilePath)

		// 检查父目录是否存在
		if _, err = os.Stat(dir); errors.Is(err, os.ErrNotExist) {
			// 创建父目录
			if err = os.MkdirAll(dir, 0755); err != nil {
				firstRunEnd(errors.New(fmt.Sprintf("无法创建目录 [%s]: %s", dir, err.Error())))
				return
			}
		}

		// 写入默认配置文件内容
		err = SaveConfig(CurrentApp.AppConfigFilePath, generateDefaultConfig())
		if err != nil {
			firstRunEnd(err)
			return
		}
	} else {
		buf, err := os.ReadFile(CurrentApp.AppConfigFilePath)
		if err != nil {
			firstRunEnd(errors.New(fmt.Sprintf("读取配置文件 [%s] 错误: %s", CurrentApp.AppConfigFilePath, err.Error())))
			return
		}
		if len(buf) == 0 {
			xjb_log.LogErrorf("配置文件重置")
			err = SaveConfig(CurrentApp.AppConfigFilePath, generateDefaultConfig())
			if err != nil {
				firstRunEnd(err)
				return
			}
		}
	}

	err = LoadConfig(CurrentApp.AppConfigFilePath)

	if err != nil {
		firstRunEnd(errors.New(fmt.Sprintf("无法加载配置文件 [%s]: %s", CurrentApp.AppConfigFilePath, err.Error())))
		return
	}

}
