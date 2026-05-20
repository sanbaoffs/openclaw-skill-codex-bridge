# openclaw-skill-codex-bridge

OpenClaw Agent Skill — Codex + DeepSeek / MiniMax 桥接部署指南。

## 包含内容

| 文件 | 说明 |
|------|------|
| `SKILL.md` | 主入口，完整部署流程 |
| `scripts/patch-minimax.ps1` | 自动给 codex-bridge 注入 MiniMax 支持 |
| `references/files.md` | 配置文件详解、冒烟测试命令 |

## 功能

- 通过 codex-bridge 让 Codex CLI 接入 DeepSeek / MiniMax
- 支持 Responses API ↔ Chat Completions 协议互转
- 内置 ChatGPT 账号二步验证（Google Authenticator）说明
- 支持模型切换：`deepseek-v4-flash`、`MiniMax-M2.7` 等

## 安装方式

将本仓库克隆到 OpenClaw 的 skills 目录：

```bash
git clone https://github.com/sanbaoffs/openclaw-skill-codex-bridge.git ~/.agents/skills/codex-bridge
```

或让 Agent（我）直接加载本仓库的 SKILL.md 自动完成部署。

## 快速验证

```powershell
codex doctor
# 期望：13 ok · 0 fail
codex exec --model deepseek-v4-flash "回复hi"
codex exec --model MiniMax-M2.7 "回复hi"
```
