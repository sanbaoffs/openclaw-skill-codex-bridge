---
name: codex-bridge
description: "安装配置 codex-bridge 桥接服务，让 Codex CLI 通过本地代理接入 DeepSeek 和 MiniMax 模型，支持 Responses API 与 Chat Completions 协议互转。"
---

# Codex-Bridge 部署技能

通过 codex-bridge 将 Codex CLI（非桌面版）接入 DeepSeek / MiniMax，绕过 Codex Responses API 与各厂商 Chat Completions API 的协议不兼容问题。

## 前置说明：ChatGPT 账号与手机号

### 国内用户最常问的问题：注册 ChatGPT 需要美国手机吗？

**已有 ChatGPT 账号的人（任何方式注册的）**
→ 绑 Google Authenticator 二步验证后，`codex login` 只需：邮箱 + 验证码 ✅，完全不需要手机号

**没有任何 ChatGPT 账号、要新注册的人**
→ OpenAI 注册时强制要求手机号验证码，国内手机号（+86）基本收不到或直接被拒
→ 这是 OpenAI 的硬限制，无法绕过，与是否使用国产大模型无关
→ **解决办法**：借一个境外手机号接码注册 → 注册成功后立刻绑 Google Authenticator → 之后不再需要手机号

**如果你的场景是帮别人部署**
→ 帮人注册时建议：借一个一次性境外接码手机号 → 注册完立刻绑 Google Authenticator → 之后交给用户用邮箱+验证码登录

## 快速绑定 Google Authenticator

在 ChatGPT 网页版（chatgpt.com）操作：
1. 头像 → **Settings** → **Security** → **Two-factor authentication**
2. 选 **Google Authenticator**（或其他 TOTP 应用）
3. 扫码绑定

## 架构

```
Codex CLI → codex-bridge (:4000) → DeepSeek API / MiniMax API
         ↕ 协议转换 (Responses ↔ Chat Completions)
         ↕ 鉴权密钥 (PROXY_AUTH_KEY)
```

## 前置条件

- Node.js ≥ 18
- Codex CLI：`npm install -g @openai/codex`
- DeepSeek API Key（可选）
- MiniMax API Key（可选，至少配一个）

## 快速部署

### 步骤 1：克隆 codex-bridge

```powershell
cd ~/.codex
git clone https://github.com/wujfeng712-ui/codex-bridge.git codex-bridge --depth 1
```

### 步骤 2：配置 .env

```powershell
# 生成随机鉴权密钥（48字符）
$proxyKey = "sk-proxy-local-" + [Convert]::ToHexString([byte[]]::new(24))
$proxyKey  # 复制输出，后续用到

# 写入 .env（根据需要删减不需要的模型）
@"
PROXY_AUTH_KEY={YOUR_PROXY_KEY}
DEEPSEEK_API_KEY={YOUR_DEEPSEEK_KEY}
DEEPSEEK_MODELS=deepseek-v4-pro,deepseek-v4-flash,deepseek-chat
MINIMAX_API_KEY={YOUR_MINIMAX_KEY}
MINIMAX_MODELS=MiniMax-M2.7,MiniMax-M2.5,MiniMax-M2
DEFAULT_PROVIDER=deepseek
PROXY_PORT=4000
LOG_LEVEL=info
"@ | Out-File -Encoding UTF8 -FilePath "$env:USERPROFILE\.codex\codex-bridge\.env"
```

### 步骤 3：给 proxy.mjs 添加 MiniMax 支持

MiniMax 与 DeepSeek 共用 Chat Completions 适配层，运行注入脚本：

```powershell
. "$env:USERPROFILE\.agents\skills\codex-bridge\scripts\patch-minimax.ps1"
```

### 步骤 4：配置 Codex

编辑 `~/.codex/config.toml`：

```toml
model_provider = "local_proxy"
model = "deepseek-v4-flash"
model_reasoning_effort = "xhigh"

[model_providers.local_proxy]
name = "DeepSeek/MiniMax via codex-bridge"
base_url = "http://127.0.0.1:4000/v1"
wire_api = "responses"
requires_openai_auth = true
```

### 步骤 5：配置鉴权

编辑 `~/.codex/auth.json`，填入步骤 2 中的 `$proxyKey`：

```json
{
  "auth_mode": "apikey",
  "OPENAI_API_KEY": "sk-proxy-local-<你生成的48字符密钥>"
}
```

### 步骤 6：启动桥接服务

```powershell
cd ~/.codex/codex-bridge
node --env-file=.env proxy.mjs
```

后台运行（PowerShell 7+）：
```powershell
Start-Process -FilePath "node" -ArgumentList "--env-file=.env proxy.mjs" -WorkingDirectory "$env:USERPROFILE\.codex\codex-bridge" -WindowStyle Hidden
```

### 步骤 7：验证

```powershell
codex doctor
# 期望：13 ok · 0 fail

# 测试 DeepSeek
codex exec --model deepseek-v4-flash "回复hi"

# 测试 MiniMax
codex exec --model MiniMax-M2.7 "回复hi"
```

## Codex 登录

```powershell
codex login
# 输入 Gmail 邮箱 + 密码 + Google Authenticator 验证码
# 无需手机号
```

## 模型切换方式

| 方式 | 用法 |
|------|------|
| 命令行指定 | `codex exec --model MiniMax-M2.7 "写代码"` |
| 交互模式切换 | `/model deepseek-v4-flash` |
| 修改默认模型 | 编辑 config.toml 中 `model = "MiniMax-M2.7"` |

## 可用模型

| 模型 | 特点 |
|------|------|
| `deepseek-v4-flash` | 性价比高，日常编程 |
| `deepseek-v4-pro` | 复杂任务，能力更强 |
| `MiniMax-M2.7` | 百万 token 长上下文，中文强 |
| `MiniMax-M2.5` | 中等复杂度任务 |
| `MiniMax-M2` | 轻量级任务 |

## 常见问题

**404 on `/v1/responses`**
→ codex-bridge 未启动，或端口被占用。检查：`netstat -ano | Select-String ":4000"`

**401 Unauthorized**
→ auth.json 中的 `OPENAI_API_KEY` 与 .env 中 `PROXY_AUTH_KEY` 不一致。

**`wire_api = "chat" is no longer supported`**
→ config.toml 中用了旧的 `wire_api = "chat"`，改为 `wire_api = "responses"`。

**MiniMax 模型找不到**
→ 确认 .env 中 `MINIMAX_MODELS=MiniMax-M2.7,MiniMax-M2.5,MiniMax-M2`，且已执行 patch-minimax.ps1。

## 清理

停止桥接服务：
```powershell
taskkill /PID (Get-NetTCPConnection -LocalPort 4000 -OwningProcess) -Force 2>$null
```