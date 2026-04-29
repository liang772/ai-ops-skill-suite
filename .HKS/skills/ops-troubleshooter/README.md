# ops-troubleshooter

> 运维故障系统化排查 Agent Skill

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Agent Skill](https://img.shields.io/badge/Agent-Skill-blue)](https://agentskills.io/)
[![Version](https://img.shields.io/badge/version-1.0.0-green)](./SKILL.md)

## 简介

`ops-troubleshooter` 是一个面向运维工程师和 SRE 的 Agent Skill，提供**系统化、结构化**的故障排查方法论。

当你遇到线上故障时，不再需要凭经验乱猜——Skill 会引导你完成从告警发现到故障复盘的完整流程。

## 功能特性

- 🚨 **快速定级** — P0-P3 故障等级判断，决定响应优先级
- 🔍 **系统化排查** — 5W1H 信息收集框架，覆盖服务、数据库、容器、网络等场景
- 🛠️ **止损处置** — 回滚、重启、扩容、限流等操作指引
- ✅ **恢复验证** — 确保服务真正恢复，不留隐患
- 📝 **复盘报告** — 标准 RCA 报告模板，自动化生成

## 文件结构

```
ops-troubleshooter/
├── SKILL.md                          # Skill 主文件（核心指令）
├── README.md                         # 本文件
├── scripts/
│   ├── check-service-health.sh       # 服务健康快速检查脚本
│   └── generate-rca-report.sh        # 复盘报告交互式生成脚本
├── references/
│   ├── runbook-template.md           # Runbook 模板
│   └── incident-checklist.md         # 故障响应检查清单
└── assets/
    └── rca-report-example.md         # 复盘报告示例
```

## 安装方式

### 方式一：IDE 导入（推荐）

1. 打开 IDE，进入 **Agent Steering & Skills** 面板
2. 点击 `+` → **Import a skill**
3. 选择 **GitHub**，粘贴本仓库地址
4. 完成导入

### 方式二：手动安装

```bash
# 工作区级别（仅当前项目）
cp -r ops-troubleshooter .HKS/skills/

# 全局级别（所有项目可用）
cp -r ops-troubleshooter ~/.HKS/skills/
```

## 使用方式

安装后，在聊天框中直接描述故障现象：

```
线上支付服务突然大量 500 报错，帮我排查
```

```
数据库连接池耗尽了，怎么处理？
```

```
K8s Pod 一直 CrashLoopBackOff，帮我看看
```

```
帮我生成今天故障的复盘报告
```

也可以输入 `/ops-troubleshooter` 直接激活 Skill。

## 脚本使用

```bash
# 快速检查服务健康状态
chmod +x scripts/check-service-health.sh
./scripts/check-service-health.sh nginx 80

# 交互式生成复盘报告
chmod +x scripts/generate-rca-report.sh
./scripts/generate-rca-report.sh
```

## 适用场景

| 场景 | 示例 |
|------|------|
| 服务宕机 | 进程崩溃、Pod 异常、502/504 |
| 性能下降 | 响应超时、CPU 飙高、内存泄漏 |
| 数据库异常 | 连接耗尽、慢查询、主从延迟 |
| 容器故障 | CrashLoopBackOff、OOMKilled、ImagePullBackOff |
| 网络问题 | 连通性故障、DNS 异常、防火墙拦截 |
| 故障复盘 | 生成 RCA 报告、制定改进措施 |

## 兼容性

- IDE（Desktop）
- CLI
- 兼容 [Agent Skills](https://agentskills.io/) 标准，可在其他支持该标准的 AI 工具中使用

## License

MIT © shtd-team
