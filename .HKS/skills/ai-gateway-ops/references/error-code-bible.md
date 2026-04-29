# AI API 错误码圣经

> AI API 网关运维必备参考手册，覆盖 Anthropic Claude、AWS Bedrock、OpenAI 常见错误码

---

## Anthropic Claude API 错误码

### HTTP 状态码

| 状态码 | 错误类型 | 含义 | 处理方式 |
|--------|---------|------|---------|
| 400 | `invalid_request_error` | 请求参数错误 | 检查请求体格式和参数 |
| 401 | `authentication_error` | API Key 无效或缺失 | 检查 Key 是否正确、是否过期 |
| 403 | `permission_error` | 无权访问该资源 | 检查账号权限和模型访问权限 |
| 404 | `not_found_error` | 模型或资源不存在 | 检查模型名称是否正确 |
| 422 | `invalid_request_error` | 请求内容无法处理 | 检查消息格式、图片格式等 |
| 429 | `rate_limit_error` | 触发限速 | 降低请求频率，实现退避重试 |
| 500 | `api_error` | Anthropic 服务内部错误 | 重试，持续则联系 Anthropic |
| 529 | `overloaded_error` | Anthropic 服务过载 | 指数退避重试 |

### 常见错误消息

```json
// 限速
{
  "type": "error",
  "error": {
    "type": "rate_limit_error",
    "message": "Rate limit exceeded: You have exceeded your rate limit."
  }
}

// 认证失败
{
  "type": "error",
  "error": {
    "type": "authentication_error",
    "message": "invalid x-api-key"
  }
}

// 上下文超长
{
  "type": "error",
  "error": {
    "type": "invalid_request_error",
    "message": "prompt is too long: 210000 tokens > 200000 maximum"
  }
}

// 服务过载
{
  "type": "error",
  "error": {
    "type": "overloaded_error",
    "message": "Overloaded"
  }
}
```

---

## Claude 模型限速规格（2025）

### Claude 3.x 系列

| 模型 | RPM | TPM (输入) | TPM (输出) |
|------|-----|-----------|-----------|
| claude-3-haiku | 1000 | 100,000 | 20,000 |
| claude-3-sonnet | 500 | 80,000 | 16,000 |
| claude-3-opus | 50 | 40,000 | 8,000 |

### Claude 3.5 / 4.x 系列

| 模型 | RPM | TPM | 备注 |
|------|-----|-----|------|
| claude-3-5-haiku | 1000 | 100,000 | 最快，适合高并发 |
| claude-3-5-sonnet | 500 | 80,000 | 性价比最高 |
| claude-opus-4-5 | 50 | 40,000 | 最强，限速最严 |

> ⚠️ 以上为默认限制，企业账号可申请提升

---

## AWS Bedrock Claude 特有问题

### 不支持的参数

| 参数 | Anthropic 直连 | AWS Bedrock | 替代方案 |
|------|--------------|-------------|---------|
| `output_config` | ✅ | ❌ | 使用 `tools + tool_choice` |
| `files` (Files API) | ✅ | ❌ | Base64 编码内联 |
| `betas` | 部分 | ❌ | 无 |
| Batch API | ✅ | ❌ | 逐条请求 |

### Bedrock 特有错误

```json
// 模型访问未开通
{
  "message": "You don't have access to the model with the specified model ID."
}

// 区域不支持
{
  "message": "The model is not available in the requested region."
}

// 节流
{
  "message": "Too many requests, please wait before trying again."
}
```

### Bedrock 支持的 Claude 模型 ID

```
# Claude 3 系列
anthropic.claude-3-haiku-20240307-v1:0
anthropic.claude-3-sonnet-20240229-v1:0
anthropic.claude-3-opus-20240229-v1:0
anthropic.claude-3-5-sonnet-20240620-v1:0
anthropic.claude-3-5-sonnet-20241022-v2:0
anthropic.claude-3-5-haiku-20241022-v1:0

# Claude 3.7 / 4.x（按区域可用性）
anthropic.claude-3-7-sonnet-20250219-v1:0
us.anthropic.claude-opus-4-5-20251101-v1:0
```

---

## Extended Thinking（扩展思维）相关

### 签名问题

Thinking block 的结构：
```json
{
  "type": "thinking",
  "thinking": "Let me analyze this step by step...",
  "signature": "EqoBCkgIARAAGg..."
}
```

**关键规则**：
- `signature` 字段由 Anthropic 生成，**不能被修改**
- 转发层必须**原样透传** thinking block，不能重新序列化
- 如果 signature 被修改，后续对话会报 `Invalid signature in thinking block`

### 正确的多轮对话处理

```python
# ✅ 正确：将 thinking block 原样放回 messages
response = client.messages.create(
    model="claude-opus-4-5",
    max_tokens=16000,
    thinking={"type": "enabled", "budget_tokens": 10000},
    messages=[
        {"role": "user", "content": "分析这个问题..."},
        # 将上一轮的完整 content（包含 thinking block）原样放入
        {"role": "assistant", "content": previous_response.content},
        {"role": "user", "content": "继续..."}
    ]
)
```

---

## 网关层常见配置问题

### Nginx 超时配置

```nginx
# AI API 专用 location 配置
location /v1/messages {
    proxy_pass http://ai_backend;

    # 超时设置（AI 响应慢，需要较长超时）
    proxy_connect_timeout 10s;
    proxy_read_timeout 600s;    # 10 分钟，适应 Extended Thinking
    proxy_send_timeout 60s;

    # 流式响应必须关闭缓冲
    proxy_buffering off;
    proxy_cache off;
    proxy_http_version 1.1;

    # 保持连接
    proxy_set_header Connection "";
    chunked_transfer_encoding on;
}
```

### 常见配置错误

| 问题 | 错误配置 | 正确配置 |
|------|---------|---------|
| 流式响应被缓冲 | `proxy_buffering on` | `proxy_buffering off` |
| 超时太短 | `proxy_read_timeout 60s` | `proxy_read_timeout 300s+` |
| HTTP 版本不对 | `proxy_http_version 1.0` | `proxy_http_version 1.1` |
| 连接头未清除 | 未设置 | `proxy_set_header Connection ""` |

---

## 重试策略最佳实践

### 哪些错误应该重试

| 错误码 | 是否重试 | 重试策略 |
|--------|---------|---------|
| 429 | ✅ | 指数退避，读取 `retry-after` 头 |
| 500 | ✅ | 最多 3 次，间隔 1s |
| 529 | ✅ | 指数退避，最多 5 次 |
| 401 | ❌ | 不重试，检查 Key |
| 400 | ❌ | 不重试，修复请求 |
| 404 | ❌ | 不重试，检查模型名 |

### 标准重试实现

```python
import anthropic
import time
import random
from typing import Any

def call_with_retry(
    client: anthropic.Anthropic,
    max_retries: int = 5,
    **kwargs: Any
) -> anthropic.types.Message:
    """
    带指数退避的 Claude API 调用
    """
    retryable_codes = {429, 500, 529}

    for attempt in range(max_retries):
        try:
            return client.messages.create(**kwargs)

        except anthropic.RateLimitError as e:
            if attempt == max_retries - 1:
                raise
            # 优先使用 retry-after 头
            retry_after = float(e.response.headers.get("retry-after", 2 ** attempt))
            jitter = random.uniform(0, 1)
            wait = retry_after + jitter
            print(f"限速，{wait:.1f}s 后重试（{attempt+1}/{max_retries}）")
            time.sleep(wait)

        except anthropic.APIStatusError as e:
            if e.status_code not in retryable_codes or attempt == max_retries - 1:
                raise
            wait = (2 ** attempt) + random.uniform(0, 1)
            print(f"API 错误 {e.status_code}，{wait:.1f}s 后重试（{attempt+1}/{max_retries}）")
            time.sleep(wait)

    raise RuntimeError("超过最大重试次数")
```

---

## 监控指标参考

### 关键 SLI（服务水平指标）

| 指标 | 健康阈值 | 告警阈值 | 紧急阈值 |
|------|---------|---------|---------|
| 成功率 | > 99% | < 98% | < 95% |
| P50 响应时间 | < 3s | > 5s | > 10s |
| P99 响应时间 | < 30s | > 60s | > 120s |
| 限速率(429) | < 0.1% | > 1% | > 5% |
| 超时率(504) | < 0.1% | > 0.5% | > 2% |
| 上游余额 | > 30% | < 20% | < 10% |
