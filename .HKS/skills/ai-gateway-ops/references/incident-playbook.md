# AI 网关故障处理 Playbook

> 针对 AI API 网关平台的标准化故障处理手册，每类故障都有明确的处理步骤和决策树。

---

## Playbook 1：大规模限速（429 风暴）

**触发条件**：5 分钟内 429 错误超过 100 次，或多个客户同时反馈限速

### 决策树

```
429 错误激增
    │
    ├─ 是单个客户触发？
    │       ├─ 是 → 通知该客户降低并发，临时限制其请求频率
    │       └─ 否 ↓
    │
    ├─ 是业务高峰（整点/活动）？
    │       ├─ 是 → 临时增加上游 Key 数量，扩充 Key 池
    │       └─ 否 ↓
    │
    ├─ 是某个上游 Key 触发了 Anthropic 限速？
    │       ├─ 是 → 将流量切换到其他 Key，联系 Anthropic 申请提升限额
    │       └─ 否 ↓
    │
    └─ 是否有客户代码异常（死循环请求）？
            ├─ 是 → 临时封禁异常 Key，通知客户排查代码
            └─ 否 → 上报，等待自然恢复
```

### 处理步骤

```bash
# Step 1: 确认规模
grep "429\|rate_limit" /var/log/gateway/error.log | \
  awk -v d="$(date -d '5 minutes ago' '+%H:%M')" '$0 >= d' | wc -l

# Step 2: 找出触发源
grep "429" /var/log/gateway/access.log | \
  awk '{print $5}' | sort | uniq -c | sort -rn | head -10

# Step 3: 检查上游 Key 状态
# （在管理后台查看各 Key 的当前用量）

# Step 4: 如需切换 Key，更新负载均衡配置
# （根据实际系统操作）
```

**恢复标准**：429 错误率降至 1% 以下，持续 5 分钟

---

## Playbook 2：平台余额耗尽（P0）

**触发条件**：出现 `Insufficient balance` 错误，影响所有客户

### ⚡ 立即行动（前 5 分钟）

```
1. [0:00] 确认故障：grep "Insufficient balance" /var/log/gateway/error.log | tail -5
2. [0:02] 发送内部告警：通知团队负责人
3. [0:03] 切换到备用账号（如有）
4. [0:05] 发布服务公告（用 notify-customer.sh service_outage）
```

### 紧急补充余额流程

```
1. 登录 Anthropic Console / AWS 控制台
2. 确认余额状态
3. 走紧急付款流程（需财务审批）
4. 充值完成后验证 API 可用性：
   curl -X POST https://api.anthropic.com/v1/messages \
     -H "x-api-key: $KEY" \
     -H "anthropic-version: 2023-06-01" \
     -H "content-type: application/json" \
     -d '{"model":"claude-3-haiku-20240307","max_tokens":10,"messages":[{"role":"user","content":"hi"}]}'
5. 确认恢复后发送恢复通知（notify-customer.sh balance_low）
```

### 事后必做

- [ ] 分析余额耗尽原因（是否有异常消耗？）
- [ ] 设置余额告警（20%、10%、5% 三级）
- [ ] 建立备用账号机制
- [ ] 制定自动补充流程

---

## Playbook 3：大规模超时（504/524）

**触发条件**：超时错误率超过 2%，或客户集中反馈超时

### 快速判断：是网关问题还是上游问题？

```bash
# 测试直连上游（绕过网关）
time curl -X POST https://api.anthropic.com/v1/messages \
  -H "x-api-key: $UPSTREAM_KEY" \
  -H "anthropic-version: 2023-06-01" \
  -H "content-type: application/json" \
  -d '{
    "model": "claude-3-haiku-20240307",
    "max_tokens": 100,
    "messages": [{"role": "user", "content": "Say hi"}]
  }'

# 如果直连也慢 → 上游问题，等待 Anthropic 恢复
# 如果直连正常 → 网关配置问题，检查 Nginx 超时设置
```

### 处理步骤

```bash
# 1. 检查 Nginx 超时配置
grep -r "proxy_read_timeout\|proxy_connect_timeout" /etc/nginx/

# 2. 查看超时请求的特征（是否都是大 max_tokens 请求？）
grep "504\|524" /var/log/gateway/access.log | \
  awk '{print $0}' | tail -20

# 3. 检查是否有 Extended Thinking 请求（响应时间更长）
grep "thinking" /var/log/gateway/access.log | \
  awk '{print $NF}' | sort -n | tail -10

# 4. 临时措施：对超时请求自动降级到更快的模型
# （在网关配置中添加超时降级规则）
```

### Nginx 紧急修复

```bash
# 临时增加超时时间
sudo sed -i 's/proxy_read_timeout [0-9]*s/proxy_read_timeout 600s/' /etc/nginx/conf.d/ai-gateway.conf
sudo nginx -t && sudo nginx -s reload
```

---

## Playbook 4：Thinking Block 签名错误

**触发条件**：出现 `Invalid signature in thinking block` 错误

### 影响范围确认

```bash
# 统计影响的请求数
grep "Invalid signature\|thinking.*signature" /var/log/gateway/error.log | \
  wc -l

# 确认是否只影响特定客户
grep "Invalid signature" /var/log/gateway/error.log | \
  grep -oP 'sk-[a-zA-Z0-9*]+' | sort | uniq -c
```

### 根因确认

```bash
# 检查 new-api 版本
docker exec new-api cat /app/version.txt 2>/dev/null || \
  docker inspect new-api --format='{{.Config.Image}}'

# 查看转发层是否修改了 thinking block
# 在日志中对比请求和响应的 content 结构
```

### 临时修复

```python
# 在转发层添加 thinking block 保护
def safe_forward(request_body: dict) -> dict:
    """确保 thinking block 的 signature 不被修改"""
    # 如果响应中包含 thinking block，原样透传
    if "messages" in request_body:
        for msg in request_body["messages"]:
            if isinstance(msg.get("content"), list):
                for block in msg["content"]:
                    if block.get("type") == "thinking":
                        # 确保 signature 字段存在且未被修改
                        assert "signature" in block, "thinking block 缺少 signature"
    return request_body
```

### 根本修复

1. 升级 new-api 到最新版本
2. 或在转发层对 `type=thinking` 的 block 完全透传，不做任何处理

---

## Playbook 5：客户 Key 批量失效

**触发条件**：多个客户同时反馈 `invalid_api_key` 或 `401` 错误

### 排查步骤

```bash
# 1. 确认规模
grep "401\|invalid_api_key\|authentication_error" /var/log/gateway/error.log | \
  awk -v d="$(date -d '30 minutes ago' '+%H:%M')" '$0 >= d' | wc -l

# 2. 是否是系统性问题（所有 Key 都失效）？
# 用一个已知有效的 Key 测试
curl -X POST https://api.anthropic.com/v1/messages \
  -H "x-api-key: $TEST_KEY" \
  -H "anthropic-version: 2023-06-01" \
  -d '{"model":"claude-3-haiku-20240307","max_tokens":10,"messages":[{"role":"user","content":"hi"}]}'

# 3. 检查是否是数据库/缓存问题导致 Key 验证失败
# （检查 Key 存储服务的状态）
```

### 常见原因

| 原因 | 特征 | 处理 |
|------|------|------|
| 数据库连接失败 | 所有 Key 都失效 | 修复数据库连接 |
| 缓存数据过期/损坏 | 随机 Key 失效 | 清除并重建缓存 |
| 批量误操作禁用 | 特定批次 Key 失效 | 回滚操作，重新启用 |
| 上游 Key 轮换 | 特定上游 Key 失效 | 更新上游 Key 配置 |

---

## 故障升级矩阵

| 故障持续时间 | 影响范围 | 升级对象 |
|------------|---------|---------|
| > 5 分钟 | 单个客户 | 值班工程师处理 |
| > 15 分钟 | 多个客户 | 通知技术负责人 |
| > 30 分钟 | 全部客户 | 通知管理层，启动应急预案 |
| > 1 小时 | 全部客户 | CEO 级别介入，考虑启动备用方案 |

---

## 常用应急命令速查

```bash
# 查看实时错误流
tail -f /var/log/gateway/error.log | grep --line-buffered -E "429|504|524|error|balance"

# 统计最近 10 分钟各错误类型
grep "$(date -d '10 minutes ago' '+%H:%M')\|$(date '+%H:%M')" /var/log/gateway/error.log | \
  grep -oP '"type":"[^"]*"' | sort | uniq -c | sort -rn

# 快速测试上游连通性
curl -w "响应时间: %{time_total}s\n状态码: %{http_code}\n" \
  -o /dev/null -s \
  -X POST https://api.anthropic.com/v1/messages \
  -H "x-api-key: $UPSTREAM_KEY" \
  -H "anthropic-version: 2023-06-01" \
  -H "content-type: application/json" \
  -d '{"model":"claude-3-haiku-20240307","max_tokens":10,"messages":[{"role":"user","content":"hi"}]}'

# 重载 Nginx（不中断连接）
sudo nginx -t && sudo nginx -s reload

# 查看网关进程状态
systemctl status ai-gateway
docker ps | grep gateway
kubectl get pods -n ai-gateway
```
