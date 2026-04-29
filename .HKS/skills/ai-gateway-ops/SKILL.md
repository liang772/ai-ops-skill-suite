---
name: ai-gateway-ops
description: AI API 网关运维专家助手。当遇到 Claude/GPT/Bedrock 等 AI 模型 API 报错、限速、Token 额度异常、超时、签名错误、模型兼容性问题、客户 Key 失效等 AI 网关层故障时激活。覆盖从报错定位→根因分析→客户通知→复盘改进的完整处理流程。Use when troubleshooting AI API gateway errors including rate limits, token exhaustion, timeout, signature errors, model compatibility issues.
license: MIT
metadata:
  author: shtd-team
  version: 1.0.0
  tags: ai-gateway, claude, bedrock, api, rate-limit, token, ops, troubleshooting
---

# 🤖 AI API 网关运维专家 (AI Gateway Ops)

## 概述

本 Skill 专为 **AI API 网关平台**（如 R9S、new-api、one-api 等）的运维场景设计，覆盖 Claude、GPT、AWS Bedrock 等主流 AI 模型的 API 层故障排查。

与通用运维 Skill 不同，本 Skill 深入 AI 网关特有的故障模式：限速、Token 额度、模型兼容性、思维链签名、多云路由等。

---

## 故障快速定位矩阵

拿到报错后，先对照下表快速定位类型：

| 报错关键词 | 故障类型 | 严重程度 | 跳转 |
|-----------|---------|---------|------|
| `rate_limit_exceeded` / `429` | 限速 | P2 | → 限速处理 |
| `Invalid signature` / `thinking block` | 签名/兼容性 | P1 | → 签名问题 |
| `504` / `524` / `timeout` | 超时 | P1-P2 | → 超时处理 |
| `output_config` / `not supported` | 模型兼容性 | P2 | → 兼容性问题 |
| `Insufficient balance` | 平台余额不足 | P0 | → 余额处理 |
| `Token Status Unavailable` | Token 被禁用 | P1 | → Token 问题 |
| `令牌额度已用尽` / `quota exceeded` | 客户额度耗尽 | P2 | → 额度问题 |
| `invalid_api_key` / `401` | Key 无效 | P1 | → Key 问题 |
| `model_not_found` / `404` | 模型不存在 | P2 | → 模型问题 |
| `context_length_exceeded` | 上下文超长 | P3 | → 上下文问题 |
| `overloaded_error` / `529` | 上游过载 | P1 | → 过载处理 |

---

## 详细排查流程

### 🔴 限速问题（Rate Limit Exceeded / 429）

**现象**：客户收到 `rate_limit_exceeded`，请求被拒绝

**根因分析**：
```
触发限速的常见原因：
1. 单客户并发请求过高（超过 RPM/TPM 限制）
2. 多客户共用同一上游 Key，聚合流量超限
3. 业务高峰期（如整点、促销活动）流量突增
4. 客户代码 bug 导致请求死循环
```

**排查步骤**：
```bash
# 1. 查看触发限速的客户 Key
# 在网关日志中过滤 429 响应
grep "rate_limit\|429" /var/log/gateway/access.log | \
  awk '{print $5}' | sort | uniq -c | sort -rn | head -20

# 2. 统计最近 5 分钟的请求频率
grep "$(date -d '5 minutes ago' '+%H:%M')" /var/log/gateway/access.log | \
  awk '{print $5}' | sort | uniq -c | sort -rn

# 3. 查看上游 Key 的当前用量
# （根据实际监控系统调整）
```

**处理方案**：

| 场景 | 处理方式 |
|------|---------|
| 单客户触发 | 通知客户降低并发，或为其升级限速配额 |
| 多客户聚合触发 | 增加上游 Key 数量，分散流量 |
| 业务高峰 | 提前扩容上游 Key 池，配置自动重试 |
| 客户代码死循环 | 联系客户排查代码，临时封禁异常 Key |

**客户通知模板**：
```
您好，

您的 API Key 触发了请求频率限制（Rate Limit）。

当前限制：每分钟 X 次请求 / X tokens
建议处理：
1. 在代码中添加请求间隔（建议 60s/请求数）
2. 实现指数退避重试逻辑
3. 如业务需要更高配额，请联系我们升级套餐

示例重试代码（Python）：
import time, random
def call_with_retry(func, max_retries=3):
    for i in range(max_retries):
        try:
            return func()
        except RateLimitError:
            wait = (2 ** i) + random.random()
            time.sleep(wait)
```

---

### 🟡 签名/兼容性问题（Invalid signature in thinking block）

**现象**：使用 Claude 扩展思维（Extended Thinking）时，转发层签名校验失败

**根因**：new-api / one-api 等中间层在转发 Claude thinking block 时，未正确处理 `thinking` 类型的 content block 签名字段

**排查步骤**：
```bash
# 1. 确认是否为 thinking block 相关请求
grep "thinking\|signature" /var/log/gateway/error.log | tail -50

# 2. 检查请求体中的 content 结构
# thinking block 格式：
# {"type": "thinking", "thinking": "...", "signature": "..."}
# 转发时 signature 字段不能被修改或丢弃

# 3. 确认 new-api 版本
cat /opt/new-api/version.txt
# 或查看容器镜像版本
docker inspect new-api | grep -i version
```

**临时处理**：
```bash
# 方案一：对 thinking block 请求绕过签名校验（临时）
# 在网关配置中添加白名单规则

# 方案二：直接透传，不修改 thinking block 内容
# 确保转发层对 type=thinking 的 block 原样透传
```

**根本修复**：
- 升级 new-api 到支持 thinking block 的版本
- 或在转发层添加对 `signature` 字段的保留逻辑
- 参考：https://docs.anthropic.com/en/docs/build-with-claude/extended-thinking

---

### 🟠 超时问题（504 / 524 Gateway Timeout）

**现象**：复杂请求响应时间超过 120 秒，Nginx/CDN 返回 504/524

**根因分析**：
```
AI 模型响应超时的常见原因：
1. 请求 max_tokens 设置过大（如 8192+）
2. 使用了 Extended Thinking，思考时间长
3. 上游模型服务本身负载高（Claude/Bedrock 侧问题）
4. 网关服务器与上游之间网络延迟
5. 流式响应（stream=true）未正确配置超时
```

**排查步骤**：
```bash
# 1. 查看超时请求的特征
grep "504\|524\|upstream timed out" /var/log/nginx/error.log | \
  tail -100 | awk '{print $NF}' | sort | uniq -c

# 2. 统计超时请求的平均响应时间
grep "504\|524" /var/log/gateway/access.log | \
  awk '{sum+=$NF; count++} END {print "avg:", sum/count, "ms"}'

# 3. 检查上游响应时间（是模型慢还是网络慢）
curl -w "@curl-format.txt" -o /dev/null -s \
  -X POST https://api.anthropic.com/v1/messages \
  -H "x-api-key: $API_KEY" \
  -d '{"model":"claude-3-haiku-20240307","max_tokens":100,"messages":[{"role":"user","content":"hi"}]}'
```

**处理方案**：

```nginx
# Nginx 超时配置优化（针对 AI API）
location /v1/ {
    proxy_read_timeout 300s;      # 普通请求 5 分钟
    proxy_send_timeout 300s;
    proxy_connect_timeout 10s;

    # 流式响应特殊配置
    proxy_buffering off;
    proxy_cache off;
    chunked_transfer_encoding on;
}
```

**客户通知模板**：
```
您好，

您的请求触发了超时错误（504/524）。

常见原因及解决方案：
1. max_tokens 设置过大 → 建议根据实际需求合理设置
2. 使用 Extended Thinking → 预期响应时间较长，建议使用流式输出（stream: true）
3. 请求内容过于复杂 → 考虑拆分为多个小请求

推荐配置（流式输出）：
{
  "stream": true,
  "max_tokens": 2048  // 按需调整
}
```

---

### 🔵 模型兼容性问题（output_config not supported）

**现象**：在 AWS Bedrock 上调用 Claude 时，使用 `output_config` 参数报错

**根因**：AWS Bedrock 上的 Claude 模型不支持 Anthropic 原生 API 的部分参数（如结构化输出 `output_config`）

**受影响模型**：AWS Bedrock 上的 Claude 3.x / Claude 4.x 系列

**解决方案**：

```python
# ❌ 不支持的方式（Anthropic 原生 API 的结构化输出）
response = client.messages.create(
    model="claude-opus-4-5",
    max_tokens=1024,
    output_config={"type": "json_object"}  # Bedrock 不支持
)

# ✅ 替代方案：使用 tools + tool_choice 实现结构化输出
response = client.messages.create(
    model="claude-opus-4-5",
    max_tokens=1024,
    tools=[{
        "name": "structured_output",
        "description": "输出结构化数据",
        "input_schema": {
            "type": "object",
            "properties": {
                "result": {"type": "string"},
                "confidence": {"type": "number"}
            },
            "required": ["result"]
        }
    }],
    tool_choice={"type": "tool", "name": "structured_output"},
    messages=[{"role": "user", "content": "你的问题"}]
)

# 提取结构化结果
tool_use = next(b for b in response.content if b.type == "tool_use")
structured_data = tool_use.input
```

**网关层自动转换**（推荐）：
```python
# 在网关转发层检测并自动转换
def transform_for_bedrock(request_body):
    if "output_config" in request_body:
        output_config = request_body.pop("output_config")
        # 自动转换为 tools 格式
        request_body["tools"] = build_tool_from_output_config(output_config)
        request_body["tool_choice"] = {"type": "auto"}
    return request_body
```

---

### 💰 平台余额不足（Insufficient Balance）

**现象**：所有请求返回余额不足错误，影响全部客户

**严重程度**：**P0** — 立即处理

**处理流程**：
```
1. 立即确认哪个上游账号余额不足
2. 紧急补充余额（走紧急审批流程）
3. 临时将流量切换到备用账号
4. 发送服务公告通知受影响客户
5. 事后分析：为什么没有提前告警？
```

**预防措施**：
```bash
# 设置余额告警（伪代码，根据实际系统调整）
# 当余额低于阈值时触发告警

# 建议告警阈值：
# - 余额 < 20%：发送警告通知
# - 余额 < 10%：发送紧急通知 + 自动补充
# - 余额 < 5%：触发备用账号切换
```

**服务公告模板**：
```
【服务通知】API 服务短暂中断

时间：HH:MM - HH:MM（约 X 分钟）
影响：部分 API 请求返回余额不足错误
原因：上游账号余额异常，已紧急处理
状态：✅ 已恢复正常

对受影响的用户深表歉意。
如有疑问请联系技术支持。
```

---

### 🔑 Token 状态异常（Token Status Unavailable / 令牌额度已用尽）

**现象一**：`Token Status Unavailable` — 客户使用了已被禁用的 Token

**排查**：
```bash
# 查找被禁用的 Token 使用记录
grep "Token Status Unavailable\|token_disabled" /var/log/gateway/error.log | \
  grep -oP 'sk-[a-zA-Z0-9*]+' | sort | uniq -c

# 在管理后台确认 Token 状态
# 检查 Token 被禁用的原因：
# - 管理员手动禁用
# - 触发安全策略自动禁用
# - Token 过期
```

**处理**：
```
1. 确认 Token 被禁用的原因
2. 如果是误操作：重新启用 Token
3. 如果是安全原因：通知客户申请新 Token
4. 通知客户更换 Token
```

**现象二**：`令牌额度已用尽` — 客户 Key 的额度上限已达到

**排查**：
```bash
# 查找额度耗尽的 Key
grep "quota_exceeded\|额度已用尽" /var/log/gateway/error.log | \
  grep -oP 'sk-[a-zA-Z0-9*]+' | sort | uniq
```

**处理**：
```
1. 确认是客户主动设置了额度上限，还是意外耗尽
2. 联系客户确认是否需要扩充额度
3. 如客户需要，走额度调整流程
```

**客户通知模板**：
```
您好，

您的 API Token（sk-xxx***）已达到使用额度上限，请求已被暂停。

处理方式：
- 如您主动设置了额度限制，可在控制台调整上限
- 如需购买更多额度，请联系我们
- 如需申请新 Token，请登录控制台操作

感谢您的使用！
```

---

### 🌐 上游过载（Overloaded / 529）

**现象**：Claude API 返回 `overloaded_error`（529），上游服务繁忙

**根因**：Anthropic / AWS Bedrock 服务端负载过高，非网关侧问题

**处理方案**：
```python
# 实现带退避的重试逻辑
import anthropic
import time
import random

def call_claude_with_retry(client, **kwargs):
    max_retries = 5
    base_delay = 1

    for attempt in range(max_retries):
        try:
            return client.messages.create(**kwargs)
        except anthropic.APIStatusError as e:
            if e.status_code == 529:  # overloaded
                if attempt == max_retries - 1:
                    raise
                # 指数退避 + 随机抖动
                delay = base_delay * (2 ** attempt) + random.uniform(0, 1)
                print(f"上游过载，{delay:.1f}s 后重试（第 {attempt+1} 次）")
                time.sleep(delay)
            else:
                raise
```

**多 Key 负载均衡**（推荐）：
```python
# 配置多个上游 Key，自动轮询
UPSTREAM_KEYS = [
    {"key": "sk-ant-xxx1", "weight": 1, "status": "active"},
    {"key": "sk-ant-xxx2", "weight": 1, "status": "active"},
    {"key": "sk-ant-xxx3", "weight": 1, "status": "active"},
]

def get_available_key():
    active_keys = [k for k in UPSTREAM_KEYS if k["status"] == "active"]
    return random.choice(active_keys)["key"]
```

---

## 多云模型兼容性速查表

| 功能 | Anthropic 直连 | AWS Bedrock | Azure OpenAI |
|------|--------------|-------------|--------------|
| Extended Thinking | ✅ | ✅ (部分型号) | ❌ |
| output_config | ✅ | ❌ | ❌ |
| tools / function calling | ✅ | ✅ | ✅ |
| stream | ✅ | ✅ | ✅ |
| vision | ✅ | ✅ | ✅ |
| Files API | ✅ | ❌ | ❌ |
| Batch API | ✅ | ❌ | ❌ |

---

## 健康巡检清单（每日）

```
上游账号
- [ ] 所有上游 Key 余额 > 20%
- [ ] 无 Key 触发限速告警
- [ ] 备用 Key 池状态正常

客户侧
- [ ] 无长时间未处理的 Token 异常
- [ ] 无客户反馈的持续报错
- [ ] 额度即将耗尽的客户已通知

系统侧
- [ ] 网关错误率 < 1%
- [ ] P99 响应时间 < 30s
- [ ] 超时率 < 0.5%
```

---

## 常用诊断命令

```bash
# 查看最近 1 小时各类错误分布
grep "$(date -d '1 hour ago' '+%Y-%m-%d %H')" /var/log/gateway/error.log | \
  grep -oP '"error_type":"[^"]*"' | sort | uniq -c | sort -rn

# 查看响应时间分布
awk '{print $NF}' /var/log/gateway/access.log | \
  awk 'BEGIN{slow=0;total=0} {total++; if($1>30000) slow++} END{print "超时率:", slow/total*100"%"}'

# 查看 Top 10 高频报错客户
grep "error" /var/log/gateway/error.log | \
  grep -oP 'key":"sk-[^"]*"' | sort | uniq -c | sort -rn | head -10

# 实时监控错误流
tail -f /var/log/gateway/error.log | grep --line-buffered "error\|429\|504\|524"
```

---

## 使用方式

在聊天框中描述你遇到的 AI API 报错，例如：

- "客户反馈 rate limit exceeded，帮我排查"
- "出现大量 504 超时，怎么处理"
- "thinking block 签名错误是什么问题"
- "帮我写一封告知客户 Token 额度耗尽的通知邮件"
- "AWS Bedrock 上 output_config 不支持怎么办"
