# ai-gateway-ops

> AI API 网关运维专家 Agent Skill

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Agent Skill](https://img.shields.io/badge/Agent-Skill-blue)](https://agentskills.io/)
[![Version](https://img.shields.io/badge/version-1.0.0-green)](./SKILL.md)
[![Platform](https://img.shields.io/badge/platform-Claude%20%7C%20Bedrock%20%7C%20OpenAI-orange)](./references/error-code-bible.md)

## 简介

`ai-gateway-ops` 是专为 **AI API 网关平台**（R9S、new-api、one-api 等）运维设计的 Agent Skill。

当你的平台出现 Claude/GPT/Bedrock API 报错时，不再需要翻文档、猜原因——Skill 会根据报错类型，直接给出根因分析、处理步骤和客户通知模板。

## 解决的核心问题

| 问题 | 传统方式 | 有了这个 Skill |
|------|---------|--------------|
| 客户反馈 429 限速 | 翻文档、凭经验 | 自动给出排查步骤和客户通知 |
| Thinking block 签名错误 | 不知道是什么问题 | 直接定位到 new-api 转发层 bug |
| 504 超时 | 不知道改哪里 | 给出 Nginx 配置和流式输出方案 |
| Bedrock 不支持 output_config | 不知道替代方案 | 直接给出 tools+tool_choice 代码 |
| 余额不足 P0 故障 | 手忙脚乱 | 5 步标准处理流程 |
| 写客户通知邮件 | 每次从头写 | 一条命令生成标准模板 |

## 文件结构

```
ai-gateway-ops/
├── SKILL.md                           # Skill 核心指令（激活时加载）
├── README.md                          # 本文件
├── scripts/
│   ├── gateway-health-check.sh        # 网关健康巡检脚本
│   └── notify-customer.sh             # 客户通知模板生成脚本
├── references/
│   ├── error-code-bible.md            # AI API 错误码完整手册
│   └── incident-playbook.md           # 5 类故障标准处理 Playbook
└── assets/
    └── rca-example-rate-limit.md      # 限速故障复盘报告示例
```

## 安装

### IDE 导入

1. 打开 IDE → **Agent Steering & Skills** 面板
2. 点击 `+` → **Import a skill** → **GitHub**
3. 粘贴本仓库地址，完成导入

### 手动安装

```bash
# 工作区级别
cp -r ai-gateway-ops .HKS/skills/

# 全局级别（所有项目可用）
cp -r ai-gateway-ops ~/.HKS/skills/
```

## 使用方式

### 在聊天框中直接描述问题

```
客户反馈 rate limit exceeded，帮我排查
```
```
出现大量 504 超时，怎么处理？
```
```
thinking block 签名错误是什么问题？
```
```
AWS Bedrock 上 output_config 不支持，有什么替代方案？
```
```
帮我写一封告知客户 Token 额度耗尽的通知邮件
```

### 运行脚本

```bash
# 网关健康巡检（每日运行）
chmod +x scripts/gateway-health-check.sh
./scripts/gateway-health-check.sh /var/log/gateway

# 生成客户通知（按错误类型）
chmod +x scripts/notify-customer.sh
./scripts/notify-customer.sh rate_limit      # 限速通知
./scripts/notify-customer.sh token_disabled  # Token 被禁用
./scripts/notify-customer.sh quota_exceeded  # 额度耗尽
./scripts/notify-customer.sh timeout         # 超时说明
./scripts/notify-customer.sh service_outage  # 服务中断公告
./scripts/notify-customer.sh balance_low     # 余额恢复通知
```

## 覆盖的故障场景

### 基于真实案例（R9S 平台 0428 报错记录）

| # | 报错 | Skill 支持 |
|---|------|-----------|
| 1 | Rate limit exceeded | ✅ 完整排查流程 + 客户通知 |
| 2 | Invalid signature in thinking block | ✅ 根因分析 + 临时修复方案 |
| 3 | 504 / 524 超时 | ✅ Nginx 配置 + 流式输出方案 |
| 4 | output_config 不支持 | ✅ tools+tool_choice 替代代码 |
| 5 | Insufficient balance | ✅ P0 处理流程 + 恢复通知 |
| 6 | Token Status Unavailable | ✅ 排查步骤 + 客户通知 |
| 7 | 令牌额度已用尽 | ✅ 处理流程 + 客户通知 |

### 额外覆盖

- `overloaded_error` (529) 上游过载处理
- `invalid_api_key` (401) 批量 Key 失效
- `context_length_exceeded` 上下文超长
- 多云兼容性问题（Anthropic / Bedrock / Azure）

## 与 ops-troubleshooter 的关系

两个 Skill 形成完整的运维覆盖：

```
线上故障
    │
    ├─ 基础设施层（服务器/容器/网络）→ ops-troubleshooter
    │
    └─ AI API 网关层（限速/Token/模型）→ ai-gateway-ops
```

## 适用平台

- **IDE**（Desktop）/ **CLI**
- 兼容 [Agent Skills](https://agentskills.io/) 开放标准
- 可在 Claude Code、Codex 等支持该标准的工具中使用

## License

MIT © shtd-team
