[← 返回 README](../README.md)

# 资源准备

程序运行前需要的大文件（例如数据包、模型）由 `common/resource` 下载并校验。模板不带任何资源清单，由项目自己在配置里写。

## 配置

```yaml
resource_cfg:
  my_set:
    enabled: true
    files:
      - path: ./data/resource/file.bin # 相对路径以程序所在目录为准
        url: https://example.com/file.bin
        sha256: "<可信来源给出的摘要>"
        size: 1048576
    download:
      download_enabled: true
      retry_enabled: true
      retry_count: 2 # 首次之外的次数，0 不重试
      parallelism: 4 # 1 到 16
      chunk_size: 8388608
```

- `sha256` 必填，没有可信摘要就拒绝准备。
- 从未压缩的 tar 中取一个文件时，在文件下加 `archive`，写归档自己的 `url`、`sha256`、`size` 和成员名 `entry`。不支持 gzip。
- 暂存区与目标须在同一个支持硬链接的文件系统上。

## 使用

1. 调用 `resource.status`，得到集合状态和 `confirmation_token`。
2. 需要下载时，带上这个 token 调用 `resource.prepare`。它是异步任务，用 `task.get` 查结果。
3. 状态为 `ready` 后再启动依赖这些文件的程序。

配置有变化后，旧的 token 失效，需要重新获取。代码里可以直接用 `resource.Controller` 的 `Status` 和 `Prepare`。

## 行为约定

- 文件已存在且摘要正确时不访问网络。已存在但不正确的文件不会被覆盖，需要人工处理。
- 准备集合前先检查全部文件，有一个已损坏就不开始下载。
- 同一目标在多个协程和进程之间只下载一次。锁文件会保留，不要手动删除。
- 支持断点续传和分片。服务器忽略分片请求或没有强 ETag 时改为单流下载；远端文件中途变化时丢弃已下载的部分。
- 校验通过后才出现在目标路径，取消或失败不会留下半个文件。
- 目标路径可以是软链接。内部暂存文件不能是软链接或多重硬链接。
- 状态里的进度是最近一次保存的值，不代表准备过程仍在运行。
