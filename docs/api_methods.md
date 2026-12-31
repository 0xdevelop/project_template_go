> 本文件由 `gen_api_docs.sh` 从方法注册表生成（v0.0.27，共 21 个方法），禁止手改；新增方法后重新执行生成。

# 1. 统一调用方式

所有方法经同一入口调用，JSON-RPC over HTTP、MCP、WebSocket、gRPC 只是外壳不同，
运输同一份请求和同一份结果。业务方法由 `params.name` 选择，业务入参放在
`params.arguments`：

```json
{
  "jsonrpc": "2.0",
  "id": "request-id",
  "method": "tools/call",
  "params": {
    "name": "auth.login.email",
    "arguments": {
      "login_method": "password",
      "email": "user@example.com",
      "password": "password"
    }
  }
}
```

统一返回 MCP `CallToolResult`：成功 `isError=false`，`content[0].text`
直接承载业务 JSON；业务失败（含未注册方法、参数不合法、鉴权失败）HTTP 状态仍为
200，`isError=true`，`content[0].text` 为
`{"error_code":...,"error_msg":"..."}`。

**凭证怎么带**：公开方法不需要凭证。其他方法在 HTTP 请求头带 `Authorization: Bearer <凭证>`，
gRPC 用 `authorization` metadata，WebSocket 在握手请求头中携带。一次调用只带一种凭证。

- 登录后拿到的 `jwt_token` 可以调用全部方法。
- 以 `key_` 开头的 API key 供第三方程序使用，只能调用标明接受 API key 的方法。
  登录后用 `auth.api_key.issue` 签发，明文只返回一次。

浏览器原生 WebSocket 不能设置请求头，JSON-RPC、WebSocket、gRPC 也可以把凭证放在 `arguments.jwt_token`，优先于请求头。
MCP 的 `tools/list` 只列出当前凭证能调用的方法。

**方法节怎么读**：每个方法节给出方法语义、`arguments` **传参举例**（必填字段的
实际请求形态，占位值按真实值替换）与 `arguments` **JSON Schema**（机器可校验的
约束说明——`required` 数组表示「哪些字段必填」，`properties` 内是各字段
类型与长度约束；**schema 本身不是请求体的一部分，不要照抄进请求**）。

# 2. 业务错误码

| error_code | error_msg |
| ---------- | --------- |
| 0 | 成功 |
| 10001 | method not found |
| 10002 | method is not supported |
| 10003 | invalid arguments |
| 10004 | permission denied |
| 10005 | verification code delivery failed |

# 3. Auth

## 3.1. auth.verify_code.send.email

准入：公开，无需凭证。

发送邮箱验证码

`arguments` 传参举例（仅含必填字段）：

```json
{
  "email": "<email>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "email": {
      "format": "email",
      "maxLength": 320,
      "minLength": 3,
      "type": "string"
    }
  },
  "required": [
    "email"
  ],
  "type": "object"
}
```

## 3.2. auth.verify_code.check.email

准入：公开，无需凭证。

检查邮箱验证码

`arguments` 传参举例（仅含必填字段）：

```json
{
  "email": "<email>",
  "verify_code": "<verify_code>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "email": {
      "format": "email",
      "maxLength": 320,
      "minLength": 3,
      "type": "string"
    },
    "verify_code": {
      "pattern": "^[0-9]{6}$",
      "type": "string"
    }
  },
  "required": [
    "email",
    "verify_code"
  ],
  "type": "object"
}
```

## 3.3. auth.verify_code.send.sms

准入：公开，无需凭证。

发送短信验证码

`arguments` 传参举例（仅含必填字段）：

```json
{
  "phone": "<phone>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "phone": {
      "pattern": "^\\+[1-9][0-9]{7,14}$",
      "type": "string"
    }
  },
  "required": [
    "phone"
  ],
  "type": "object"
}
```

## 3.4. auth.verify_code.check.sms

准入：公开，无需凭证。

检查短信验证码

`arguments` 传参举例（仅含必填字段）：

```json
{
  "phone": "<phone>",
  "verify_code": "<verify_code>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "phone": {
      "pattern": "^\\+[1-9][0-9]{7,14}$",
      "type": "string"
    },
    "verify_code": {
      "pattern": "^[0-9]{6}$",
      "type": "string"
    }
  },
  "required": [
    "phone",
    "verify_code"
  ],
  "type": "object"
}
```

## 3.5. auth.register

准入：公开，无需凭证。

使用邮箱验证码注册账户

`arguments` 传参举例（仅含必填字段）：

```json
{
  "email": "<email>",
  "password": "<password>",
  "user_name": "<user_name>",
  "verify_code": "<verify_code>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "email": {
      "format": "email",
      "maxLength": 320,
      "minLength": 3,
      "type": "string"
    },
    "password": {
      "maxLength": 128,
      "minLength": 15,
      "type": "string"
    },
    "user_name": {
      "maxLength": 32,
      "minLength": 3,
      "type": "string"
    },
    "verify_code": {
      "pattern": "^[0-9]{6}$",
      "type": "string"
    }
  },
  "required": [
    "user_name",
    "email",
    "password",
    "verify_code"
  ],
  "type": "object"
}
```

## 3.6. auth.login.email

准入：公开，无需凭证。

使用邮箱登录

`arguments` 传参举例（仅含必填字段）：

```json
{
  "email": "<email>",
  "login_method": "password",
  "password": "<password>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "email": {
      "format": "email",
      "maxLength": 320,
      "minLength": 3,
      "type": "string"
    },
    "login_method": {
      "enum": [
        "password"
      ],
      "type": "string"
    },
    "password": {
      "maxLength": 128,
      "minLength": 1,
      "type": "string"
    }
  },
  "required": [
    "login_method",
    "email",
    "password"
  ],
  "type": "object"
}
```

## 3.7. auth.login.phone

准入：公开，无需凭证。

使用手机号登录

`arguments` 传参举例（仅含必填字段）：

```json
{
  "login_method": "password",
  "phone": "<phone>"
}
```

可选字段：`password`、`verify_code`。

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "login_method": {
      "enum": [
        "password",
        "verify_code"
      ],
      "type": "string"
    },
    "password": {
      "maxLength": 128,
      "minLength": 1,
      "type": "string"
    },
    "phone": {
      "pattern": "^\\+[1-9][0-9]{7,14}$",
      "type": "string"
    },
    "verify_code": {
      "pattern": "^[0-9]{6}$",
      "type": "string"
    }
  },
  "required": [
    "login_method",
    "phone"
  ],
  "type": "object"
}
```

## 3.8. auth.logout

准入：登录凭证，不接受 API key。

撤销当前登录状态

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {},
  "type": "object"
}
```

## 3.9. auth.jwt_token.check

准入：登录凭证或 API key。

检查当前凭证，返回用户身份和凭证来源

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {},
  "type": "object"
}
```

## 3.10. auth.jwt_token.refresh

准入：公开，无需凭证。

轮换 refresh token 并签发新 JWT token

`arguments` 传参举例（仅含必填字段）：

```json
{
  "refresh_token": "<refresh_token>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "refresh_token": {
      "maxLength": 8192,
      "minLength": 1,
      "type": "string"
    }
  },
  "required": [
    "refresh_token"
  ],
  "type": "object"
}
```

## 3.11. auth.api_key.issue

准入：登录凭证，不接受 API key。

签发我的 API key，明文只返回一次；需要登录

`arguments` 传参举例（仅含必填字段）：

```json
{
  "name": "<name>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "name": {
      "maxLength": 64,
      "minLength": 1,
      "type": "string"
    }
  },
  "required": [
    "name"
  ],
  "type": "object"
}
```

## 3.12. auth.api_key.list

准入：登录凭证或 API key。

列出我的 API key，不含明文；时间为 UTC 毫秒字符串

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {},
  "type": "object"
}
```

## 3.13. auth.api_key.revoke

准入：登录凭证，不接受 API key。

吊销我的一把 API key，立即失效；需要登录

`arguments` 传参举例（仅含必填字段）：

```json
{
  "api_key_id": "<api_key_id>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "api_key_id": {
      "format": "uuid",
      "maxLength": 36,
      "minLength": 36,
      "type": "string"
    }
  },
  "required": [
    "api_key_id"
  ],
  "type": "object"
}
```

## 3.14. auth.api_key.delete

准入：登录凭证，不接受 API key。

删除我的一把已吊销的 API key；需要登录

`arguments` 传参举例（仅含必填字段）：

```json
{
  "api_key_id": "<api_key_id>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "api_key_id": {
      "format": "uuid",
      "maxLength": 36,
      "minLength": 36,
      "type": "string"
    }
  },
  "required": [
    "api_key_id"
  ],
  "type": "object"
}
```

# 4. User

## 4.1. user.nickname.change

准入：登录凭证，不接受 API key。

修改我的昵称

`arguments` 传参举例（仅含必填字段）：

```json
{
  "nick_name": "<nick_name>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "nick_name": {
      "maxLength": 32,
      "minLength": 1,
      "type": "string"
    }
  },
  "required": [
    "nick_name"
  ],
  "type": "object"
}
```

# 5. Task

## 5.1. task.get

准入：登录凭证或 API key。

查询我的异步任务状态、步进和结果

`arguments` 传参举例（仅含必填字段）：

```json
{
  "task_id": "<task_id>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "task_id": {
      "format": "uuid",
      "maxLength": 36,
      "minLength": 36,
      "type": "string"
    }
  },
  "required": [
    "task_id"
  ],
  "type": "object"
}
```

## 5.2. task.list

准入：登录凭证或 API key。

列出我的异步任务，新的在前，最多 50 条

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {},
  "type": "object"
}
```

## 5.3. task.cancel

准入：登录凭证或 API key。

取消我的排队中任务；执行中的任务不能取消

`arguments` 传参举例（仅含必填字段）：

```json
{
  "task_id": "<task_id>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "task_id": {
      "format": "uuid",
      "maxLength": 36,
      "minLength": 36,
      "type": "string"
    }
  },
  "required": [
    "task_id"
  ],
  "type": "object"
}
```

# 6. test

准入：公开，无需凭证。

检查 API 调用链是否可用

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "type": "object"
}
```

# 7. Resource

## 7.1. resource.status

准入：登录凭证或 API key。

查询资源集合和最近一次下载进度，不会触发下载

`arguments` 传参举例（仅含必填字段）：

```json
{
  "set": "<set>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "set": {
      "description": "资源集合名",
      "type": "string"
    }
  },
  "required": [
    "set"
  ],
  "type": "object"
}
```

## 7.2. resource.prepare

准入：登录凭证或 API key。

确认指纹后在后台准备资源集合，用 task.get 查询结果

异步方法：受理后返回 `task_id`，进度与结果经任务查询方法读取。

`arguments` 传参举例（仅含必填字段）：

```json
{
  "confirmation_token": "<confirmation_token>",
  "set": "<set>"
}
```

`arguments` JSON Schema（约束说明，非请求体；`required` 数组 = 必填字段清单）：

```json
{
  "additionalProperties": false,
  "properties": {
    "confirmation_token": {
      "description": "resource.status 返回的确认指纹",
      "type": "string"
    },
    "set": {
      "description": "资源集合名",
      "type": "string"
    }
  },
  "required": [
    "set",
    "confirmation_token"
  ],
  "type": "object"
}
```
