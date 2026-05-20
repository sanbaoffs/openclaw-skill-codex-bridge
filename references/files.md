# codex-bridge 参考资料

## 前置准备：ChatGPT 账号二步验证

在 ChatGPT 网页版（chatgpt.com）绑 Google Authenticator 二步验证：
1. 头像 → **Settings** → **Security** → **Two-factor authentication**
2. 绑定 Google Authenticator（或任意 TOTP 应用）
3. 绑好后 Codex 登录只需邮箱 + 验证码，无需手机号，省去买号麻烦。

## 目录结构

```
~/.codex/codex-bridge/          # 桥接服务主目录
├── proxy.mjs                   # 核心代理脚本（已注入 MiniMax 支持）
├── .env                        # 环境变量配置（API Key 等）
└── README.zh-CN.md            # 原始文档

~/.codex/                       # Codex 配置目录
├── config.toml                 # Codex 主配置（指向 local_proxy）
├── auth.json                   # 鉴权密钥（与 .env 中 PROXY_AUTH_KEY 一致）
└── codex-bridge/               # 桥接服务克隆目录
    ├── proxy.mjs
    └── .env

~/.agents/skills/codex-bridge/  # AgentSkill
├── SKILL.md                    # 技能说明
├── scripts/
│   └── patch-minimax.ps1       # MiniMax 支持注入脚本
└── references/
    └── files.md               # 本文件
```

## .env 配置项说明

| 变量 | 必填 | 说明 |
|------|------|------|
| `PROXY_AUTH_KEY` | ✅ | 入站鉴权密钥（48字符），需与 auth.json 一致 |
| `DEEPSEEK_API_KEY` | ✅（至少一个） | DeepSeek API Key |
| `MINIMAX_API_KEY` | ✅（至少一个） | MiniMax API Key |
| `DEEPSEEK_MODELS` | 否 | DeepSeek 对外模型列表 |
| `MINIMAX_MODELS` | 否 | MiniMax 对外模型列表 |
| `DEFAULT_PROVIDER` | 否 | 默认 provider（无匹配时） |
| `PROXY_PORT` | 否 | 监听端口，默认 4000 |
| `LOG_LEVEL` | 否 | 日志级别：silent/error/warn/info/debug |

## config.toml 参考配置

```toml
model_provider = "local_proxy"
model = "deepseek-v4-flash"
model_reasoning_effort = "xhigh"

[model_providers.local_proxy]
name = "DeepSeek/MiniMax via codex-bridge"
base_url = "http://127.0.0.1:4000/v1"
wire_api = "responses"
requires_openai_auth = true

[profiles.deepseek-v4-flash]
model_provider = "local_proxy"
model = "deepseek-v4-flash"

[profiles.deepseek-v4-pro]
model_provider = "local_proxy"
model = "deepseek-v4-pro"

[profiles.minimax-m2.7]
model_provider = "local_proxy"
model = "MiniMax-M2.7"

[windows]
sandbox = "unelevated"
```

## auth.json 格式

```json
{
  "auth_mode": "apikey",
  "OPENAI_API_KEY": "sk-proxy-local-<PROXY_AUTH_KEY>"
}
```

## 端点说明

codex-bridge 暴露以下端点（均需要 `Authorization: Bearer <PROXY_AUTH_KEY>`）：

| 方法 | 路径 | 说明 |
|------|------|------|
| GET | `/health` | 健康检查（无需鉴权） |
| GET | `/v1/models` | 返回所有可用模型列表 |
| POST | `/v1/responses` | Codex 主端点（Responses API） |
| POST | `/v1/chat/completions` | 直接透传 Chat Completions |
| GET | `/cop?url=...` | URL 抓取（内置 web_fetch） |

## 模型路由优先级

1. 精确匹配：模型名在 `*_MODELS` 列表中
2. 前缀匹配：以 `gpt-`、`o1`、`o3` 等开头的 → OpenAI
3. 名称推断：名称含 `deepseek` → DeepSeek，含 `minimax`/`MiniMax` → MiniMax
4. 回落：优先 `DEFAULT_PROVIDER`，再退到第一个有 key 的 provider

## 思考强度翻译

Codex 发送：`none | minimal | low | medium | high | xhigh`

DeepSeek/MiniMax 均映射为：
- `none` → `thinking: {type: "disabled"}`
- `minimal` → `reasoning_effort: "low"`
- `xhigh` → `reasoning_effort: "xhigh"`
- 其他 → 透传

## 冒烟测试

```powershell
# 测试 bridge 本身
Invoke-RestMethod -Uri "http://127.0.0.1:4000/health"

# 测试模型列表
Invoke-RestMethod -Uri "http://127.0.0.1:4000/v1/models" -Headers @{"Authorization"="Bearer <KEY>"}

# 测试 Codex
codex exec --model deepseek-v4-flash "回复hi"
codex exec --model MiniMax-M2.7 "回复hi"
```

## 开机自启动（Windows）

```powershell
# 创建计划任务
$action = New-ScheduledTaskAction -Execute "node" -Argument "--env-file=$env:USERPROFILE\.codex\codex-bridge\.env proxy.mjs" -WorkingDirectory "$env:USERPROFILE\.codex\codex-bridge"
$trigger = New-ScheduledTaskTrigger -AtLogOn
Register-ScheduledTask -TaskName "codex-bridge" -Action $action -Trigger $trigger -RunLevel Limited
```

## 远程连接（同一网络内其他机器）

默认只监听 `localhost:4000`。如需远程访问，修改 `proxy.mjs` 启动参数：

```javascript
// proxy.mjs 启动时将 host 改为 "0.0.0.0"
// 找到 server.listen(PORT, ...) 改为 server.listen(PORT, "0.0.0.0")
// 注意：此时务必设置 PROXY_AUTH_KEY 防止未授权访问
```

## 卸载 / 回滚

```powershell
# 停止服务
taskkill /PID (Get-NetTCPConnection -LocalPort 4000 -OwningProcess) -Force

# 恢复原始 proxy.mjs（重新克隆）
Remove-Item -Recurse -Force "$env:USERPROFILE\.codex\codex-bridge"
cd "$env:USERPROFILE\.codex"
git clone https://github.com/wujfeng712-ui/codex-bridge.git codex-bridge --depth 1

# 恢复 config.toml（移除 local_proxy 配置）
# 手动删除 [model_providers.local_proxy] 等相关行
```