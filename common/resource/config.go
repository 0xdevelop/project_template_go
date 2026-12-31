package resource

// Config 描述一个资源集合：要准备的文件和下载选项。
type Config struct {
	Enabled  bool    `json:"enabled" yaml:"enabled" toml:"enabled"`
	Files    []File  `json:"files" yaml:"files" toml:"files"`
	Download Options `json:"download" yaml:"download" toml:"download"`
}
