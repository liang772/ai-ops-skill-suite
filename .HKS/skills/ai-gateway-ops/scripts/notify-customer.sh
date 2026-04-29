#!/bin/bash
# ============================================================
# 客户通知生成脚本
# 用法: ./notify-customer.sh <error_type>
# 示例: ./notify-customer.sh rate_limit
#
# 支持的错误类型:
#   rate_limit       - 限速通知
#   token_disabled   - Token 被禁用
#   quota_exceeded   - 额度耗尽
#   timeout          - 超时问题
#   service_outage   - 服务中断
#   maintenance      - 维护通知
# ============================================================

ERROR_TYPE=${1:-""}
TIMESTAMP=$(date '+%Y-%m-%d %H:%M')

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

show_usage() {
    echo "用法: $0 <error_type>"
    echo ""
    echo "支持的类型:"
    echo "  rate_limit      限速通知"
    echo "  token_disabled  Token 被禁用"
    echo "  quota_exceeded  额度耗尽"
    echo "  timeout         超时问题"
    echo "  service_outage  服务中断"
    echo "  maintenance     维护通知"
    echo "  balance_low     余额不足恢复通知"
}

print_template() {
    local title=$1
    local content=$2
    echo -e "${BLUE}══════════════════════════════════════════${NC}"
    echo -e "${GREEN}  通知模板：$title${NC}"
    echo -e "${BLUE}══════════════════════════════════════════${NC}"
    echo ""
    echo "$content"
    echo ""
    echo -e "${BLUE}══════════════════════════════════════════${NC}"
    echo -e "${YELLOW}  复制以上内容发送给客户${NC}"
    echo -e "${BLUE}══════════════════════════════════════════${NC}"
}

case "$ERROR_TYPE" in
  rate_limit)
    print_template "API 限速通知" "
您好，

我们注意到您的 API Key 近期触发了请求频率限制（Rate Limit Exceeded）。

【问题说明】
您的请求频率超过了当前套餐的限制：
- 每分钟请求数（RPM）上限已达到
- 或每分钟 Token 数（TPM）上限已达到

【建议处理方式】

1. 添加重试逻辑（推荐）
   在代码中实现指数退避重试：

   Python 示例：
   import time, random, anthropic

   def call_with_retry(client, max_retries=3, **kwargs):
       for i in range(max_retries):
           try:
               return client.messages.create(**kwargs)
           except anthropic.RateLimitError:
               if i == max_retries - 1:
                   raise
               wait = (2 ** i) + random.random()
               time.sleep(wait)

2. 控制并发请求数
   建议同时并发请求数不超过 5 个

3. 升级套餐
   如业务需要更高配额，请联系我们升级

如有疑问，欢迎随时联系技术支持。

此致
技术支持团队
$TIMESTAMP"
    ;;

  token_disabled)
    print_template "Token 状态异常通知" "
您好，

您当前使用的 API Token 已被系统标记为不可用状态，导致请求失败。

【错误信息】
Token Status Unavailable

【处理步骤】

1. 登录控制台检查 Token 状态
   - 访问：https://[your-platform]/console/tokens
   - 查看 Token 是否显示「已禁用」或「已过期」

2. 申请新 Token
   - 在控制台创建新的 API Token
   - 更新您代码中的 API Key 配置

3. 如 Token 被误禁
   - 请联系我们，提供 Token 前缀（sk-xxx***）
   - 我们将协助排查原因

【注意】
请勿将 Token 泄露给他人，如怀疑 Token 已泄露，请立即在控制台禁用并重新申请。

如有疑问，欢迎随时联系技术支持。

此致
技术支持团队
$TIMESTAMP"
    ;;

  quota_exceeded)
    print_template "Token 额度耗尽通知" "
您好，

您的 API Token 使用额度已达到上限，后续请求将被拒绝。

【错误信息】
令牌额度已用尽 / Quota Exceeded

【处理方式】

方式一：调整额度限制
- 登录控制台 → Token 管理 → 修改额度上限
- 如您未主动设置限制，可能是套餐默认上限

方式二：购买额度
- 联系我们购买额度包
- 或升级至更高套餐

方式三：申请新 Token（临时）
- 如需立即恢复使用，可申请新 Token

【当前用量】
Token: sk-xxx***
已用额度: [请在控制台查看]
重置周期: [月度 / 按需]

如有疑问，欢迎随时联系技术支持。

此致
技术支持团队
$TIMESTAMP"
    ;;

  timeout)
    print_template "请求超时说明" "
您好，

您近期遇到的 504/524 超时错误，以下是原因说明和解决建议。

【问题说明】
AI 模型（尤其是 Claude）在处理复杂请求时，响应时间可能超过 120 秒，
触发网关超时限制。

【常见原因】
1. max_tokens 设置过大（如超过 4096）
2. 使用了 Extended Thinking（扩展思维模式）
3. 请求内容过于复杂或上下文过长
4. 上游模型服务繁忙

【推荐解决方案】

1. 启用流式输出（强烈推荐）
   流式输出可以避免超时，边生成边返回：

   Python 示例：
   with client.messages.stream(
       model=\"claude-opus-4-5\",
       max_tokens=2048,
       messages=[{\"role\": \"user\", \"content\": \"your prompt\"}]
   ) as stream:
       for text in stream.text_stream:
           print(text, end=\"\", flush=True)

2. 合理设置 max_tokens
   根据实际需求设置，避免不必要的大值

3. 拆分复杂请求
   将长任务拆分为多个小请求

如有疑问，欢迎随时联系技术支持。

此致
技术支持团队
$TIMESTAMP"
    ;;

  service_outage)
    print_template "服务中断公告" "
【服务通知】API 服务异常公告

尊敬的用户，

我们的 API 服务于 $TIMESTAMP 出现异常，影响部分请求正常处理。

【影响范围】
- 受影响服务：[填写具体服务]
- 影响时间：[开始时间] 至 [恢复时间]
- 影响用户：[受影响范围描述]

【故障原因】
[填写根因，如：上游服务异常 / 网络波动 / 配置变更]

【处理进展】
✅ 已恢复正常 / 🔧 正在处理中

【补偿说明】
本次故障期间受影响的请求，我们将：
- [填写补偿方案，如：自动退还对应额度]

对给您带来的不便，我们深表歉意。
我们将持续改进服务稳定性，防止类似问题再次发生。

如有疑问，欢迎随时联系技术支持。

此致
技术支持团队
$TIMESTAMP"
    ;;

  maintenance)
    print_template "维护通知" "
【维护通知】计划维护公告

尊敬的用户，

为提升服务质量，我们将于以下时间进行系统维护：

【维护时间】
开始：[YYYY-MM-DD HH:MM]
结束：[YYYY-MM-DD HH:MM]（预计 X 小时）

【影响说明】
维护期间，以下服务将暂时不可用：
- [填写受影响的服务]

【建议】
- 请在维护开始前完成重要操作
- 维护期间请暂停自动化任务
- 维护完成后服务将自动恢复

我们将尽力缩短维护时间，感谢您的理解与支持。

如有紧急需求，请联系：[联系方式]

此致
技术支持团队
$TIMESTAMP"
    ;;

  balance_low)
    print_template "服务恢复通知（余额补充后）" "
【服务恢复通知】

尊敬的用户，

此前由于平台账号余额异常导致的 API 服务中断，现已恢复正常。

【恢复时间】$TIMESTAMP

【影响回顾】
- 故障时间：[开始时间] 至 $TIMESTAMP
- 影响范围：部分请求返回「Insufficient Balance」错误

【已完成处理】
✅ 上游账号余额已补充
✅ 服务已完全恢复
✅ 受影响期间的请求额度将予以补偿

【预防措施】
我们已加强余额监控，设置多级告警，防止类似问题再次发生。

对给您带来的不便，我们深表歉意。

如有疑问，欢迎随时联系技术支持。

此致
技术支持团队
$TIMESTAMP"
    ;;

  *)
    echo -e "${YELLOW}请指定通知类型${NC}"
    echo ""
    show_usage
    exit 1
    ;;
esac
