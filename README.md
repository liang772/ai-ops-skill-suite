# AI Ops Skill Suite

> 面向 AI API 网关平台的完整运维 Skill 套件，覆盖基础设施层与 AI API 网关层的全链路故障排查。

## 套件概览

```
skills/
├── ops-troubleshooter/     # 基础设施层运维（服务器/容器/网络）
└── ai-gateway-ops/         # AI API 网关层运维（Claude/Bedrock/限速/Token）
```

两个 Skill 覆盖完整的运维链路：

```
线上故障
    │
    ├─ 服务器 CPU 高 / 内存溢出 / 磁盘满
    ├─ K8s Pod 崩溃 / 容器异常
    ├─ 数据库连接耗尽 / 慢查询          →  ops-troubleshooter
    ├─ 网络不通 / 502 / 服务宕机
    │
    ├─ Rate limit exceeded (429)
    ├─ Thinking block 签名错误
    ├─ 504/524 超时
    ├─ output_config 不支持             →  ai-gateway-ops
    ├─ 余额不足 / Token 失效
    └─ 上游过载 (529)
```

## 快速开始

在聊天框中直接描述问题，对应 Skill 会自动激活：

```
# 触发 ops-troubleshooter
服务器 CPU 100% 了，帮我排查

# 触发 ai-gateway-ops
客户反馈 rate limit exceeded，怎么处理？
```

## 关于

- **团队**：shtd
- **负责人**：finn
