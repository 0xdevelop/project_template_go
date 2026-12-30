[← 返回 README](../README.md)

# 验证码日志与可选邮件

验证码由 `auth.verify_code.send.email` 生成，生成和校验都在 xjbBox SDK 里，项目只需要配置。

- 每次真实生成的验证码都会写进服务 INFO 日志，不受运行模式和邮件开关影响。日志只带随机编号、验证码和过期时间，不带邮箱。日志能看到验证码，请限制日志的访问权限和保留时间。
- 日志里有验证码，不代表邮件已发出，也不代表验证码仍然有效。
- 响应里 `sent` 为 `true` 表示邮件供应商已受理，`false` 表示没有启用邮件或没有配齐。响应不包含验证码。
- 2026-11-27 用户明确「邮件未配置就日志中拿验证码」「未配置日志中提示一下即可」：邮件没有配齐不阻断启动，只记日志提示。
- 邮件配齐并启用后，发送失败会返回错误码 `10005`，该验证码作废。

```yaml
auth_cfg:
  email:
    enabled: false # 只控制发邮件，不影响验证码日志
    provider: "resend"
    api_key: ""
    from: ""
    reply_to: ""
    product_name: "your_service"
    verification_subject: "your_service verification code"
  verification:
    send_interval_seconds: 60
```

已填写的字段会在加载配置时检查，写错字段名、类型或供应商都会报错。旧键 `resend_interval_seconds` 等同 `send_interval_seconds`，同时填写时必须相等。
