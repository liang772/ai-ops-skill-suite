#!/bin/bash
# ============================================================
# AI API 网关健康检查脚本
# 用法: ./gateway-health-check.sh [log_dir]
# 示例: ./gateway-health-check.sh /var/log/gateway
# ============================================================

set -euo pipefail

LOG_DIR=${1:-"/var/log/gateway"}
ACCESS_LOG="${LOG_DIR}/access.log"
ERROR_LOG="${LOG_DIR}/error.log"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
REPORT_FILE="gateway_health_$(date '+%Y%m%d_%H%M%S').txt"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

pass() { echo -e "  ${GREEN}✓${NC} $1"; }
fail() { echo -e "  ${RED}✗${NC} $1"; }
warn() { echo -e "  ${YELLOW}⚠${NC} $1"; }
info() { echo -e "  ${CYAN}ℹ${NC} $1"; }
section() { echo -e "\n${BLUE}▶ $1${NC}"; }

print_header() {
    echo -e "${BLUE}"
    echo "╔══════════════════════════════════════════════╗"
    echo "║     AI API 网关健康检查报告                  ║"
    echo "║     $TIMESTAMP          ║"
    echo "╚══════════════════════════════════════════════╝"
    echo -e "${NC}"
}

# ── 错误率统计 ────────────────────────────────────────────
check_error_rates() {
    section "最近 1 小时错误率统计"

    if [ ! -f "$ACCESS_LOG" ]; then
        warn "访问日志不存在: $ACCESS_LOG（跳过）"
        return
    fi

    HOUR_AGO=$(date -d '1 hour ago' '+%Y-%m-%d %H' 2>/dev/null || date -v-1H '+%Y-%m-%d %H')
    TOTAL=$(grep "$HOUR_AGO" "$ACCESS_LOG" 2>/dev/null | wc -l || echo 0)

    if [ "$TOTAL" -eq 0 ]; then
        info "最近 1 小时无请求记录"
        return
    fi

    # 各状态码统计
    for CODE in 429 500 502 503 504 524; do
        COUNT=$(grep "$HOUR_AGO" "$ACCESS_LOG" 2>/dev/null | grep -c " $CODE " || echo 0)
        if [ "$COUNT" -gt 0 ]; then
            PCT=$(echo "scale=1; $COUNT * 100 / $TOTAL" | bc 2>/dev/null || echo "?")
            case $CODE in
                429) warn "限速(429): $COUNT 次 (${PCT}%)" ;;
                504|524) warn "超时($CODE): $COUNT 次 (${PCT}%)" ;;
                500|502|503) fail "服务错误($CODE): $COUNT 次 (${PCT}%)" ;;
            esac
        fi
    done

    SUCCESS=$(grep "$HOUR_AGO" "$ACCESS_LOG" 2>/dev/null | grep -c " 200 " || echo 0)
    SUCCESS_PCT=$(echo "scale=1; $SUCCESS * 100 / $TOTAL" | bc 2>/dev/null || echo "?")
    pass "成功请求(200): $SUCCESS 次 (${SUCCESS_PCT}%)"
    info "总请求量: $TOTAL 次"
}

# ── 限速告警检查 ──────────────────────────────────────────
check_rate_limits() {
    section "限速触发情况"

    if [ ! -f "$ERROR_LOG" ]; then
        warn "错误日志不存在: $ERROR_LOG（跳过）"
        return
    fi

    RL_COUNT=$(grep -c "rate_limit\|Rate limit\|429" "$ERROR_LOG" 2>/dev/null || echo 0)
    if [ "$RL_COUNT" -gt 100 ]; then
        fail "限速触发次数过多: $RL_COUNT 次（最近日志）"
        echo ""
        echo "  Top 5 触发限速的 Key："
        grep "rate_limit\|429" "$ERROR_LOG" 2>/dev/null | \
            grep -oP 'sk-[a-zA-Z0-9*]{6,}' | \
            sort | uniq -c | sort -rn | head -5 | \
            awk '{printf "    %s 次: %s\n", $1, $2}' || true
    elif [ "$RL_COUNT" -gt 10 ]; then
        warn "限速触发: $RL_COUNT 次"
    else
        pass "限速触发正常: $RL_COUNT 次"
    fi
}

# ── 超时统计 ──────────────────────────────────────────────
check_timeouts() {
    section "超时情况"

    if [ ! -f "$ERROR_LOG" ]; then return; fi

    TIMEOUT_COUNT=$(grep -c "504\|524\|timeout\|timed out" "$ERROR_LOG" 2>/dev/null || echo 0)
    if [ "$TIMEOUT_COUNT" -gt 50 ]; then
        fail "超时次数过多: $TIMEOUT_COUNT 次"
    elif [ "$TIMEOUT_COUNT" -gt 10 ]; then
        warn "超时次数偏高: $TIMEOUT_COUNT 次"
    else
        pass "超时情况正常: $TIMEOUT_COUNT 次"
    fi
}

# ── Token 异常检查 ────────────────────────────────────────
check_token_issues() {
    section "Token 异常情况"

    if [ ! -f "$ERROR_LOG" ]; then return; fi

    # Token 被禁用
    DISABLED=$(grep -c "Token Status Unavailable\|token_disabled\|token.*unavailable" "$ERROR_LOG" 2>/dev/null || echo 0)
    if [ "$DISABLED" -gt 0 ]; then
        warn "Token 被禁用错误: $DISABLED 次"
        echo "  涉及 Token："
        grep "Token Status Unavailable\|token_disabled" "$ERROR_LOG" 2>/dev/null | \
            grep -oP 'sk-[a-zA-Z0-9*]{6,}' | sort -u | head -5 | \
            awk '{print "    " $0}' || true
    else
        pass "无 Token 被禁用错误"
    fi

    # 额度耗尽
    QUOTA=$(grep -c "quota_exceeded\|额度已用尽\|令牌额度" "$ERROR_LOG" 2>/dev/null || echo 0)
    if [ "$QUOTA" -gt 0 ]; then
        warn "额度耗尽错误: $QUOTA 次"
    else
        pass "无额度耗尽错误"
    fi

    # 余额不足
    BALANCE=$(grep -c "Insufficient balance\|insufficient_balance" "$ERROR_LOG" 2>/dev/null || echo 0)
    if [ "$BALANCE" -gt 0 ]; then
        fail "⚠️  平台余额不足错误: $BALANCE 次 — 请立即检查上游账号余额！"
    else
        pass "平台余额正常"
    fi
}

# ── 签名/兼容性问题 ───────────────────────────────────────
check_compatibility() {
    section "签名与兼容性问题"

    if [ ! -f "$ERROR_LOG" ]; then return; fi

    SIG=$(grep -c "Invalid signature\|thinking.*signature\|signature.*invalid" "$ERROR_LOG" 2>/dev/null || echo 0)
    if [ "$SIG" -gt 0 ]; then
        warn "Thinking Block 签名错误: $SIG 次（需关注 new-api 版本）"
    else
        pass "无签名错误"
    fi

    COMPAT=$(grep -c "output_config\|not supported\|not_supported_error" "$ERROR_LOG" 2>/dev/null || echo 0)
    if [ "$COMPAT" -gt 0 ]; then
        warn "模型兼容性错误: $COMPAT 次（可能是 Bedrock 不支持的参数）"
    else
        pass "无兼容性错误"
    fi
}

# ── 上游过载检查 ──────────────────────────────────────────
check_upstream_overload() {
    section "上游服务状态"

    if [ ! -f "$ERROR_LOG" ]; then return; fi

    OVERLOAD=$(grep -c "overloaded_error\|529\|upstream.*overload" "$ERROR_LOG" 2>/dev/null || echo 0)
    if [ "$OVERLOAD" -gt 20 ]; then
        fail "上游过载(529): $OVERLOAD 次 — Claude/Bedrock 服务繁忙"
    elif [ "$OVERLOAD" -gt 5 ]; then
        warn "上游过载(529): $OVERLOAD 次"
    else
        pass "上游服务正常"
    fi
}

# ── 生成摘要建议 ──────────────────────────────────────────
generate_summary() {
    section "巡检摘要与建议"
    echo ""
    echo "  如发现以下问题，建议处理优先级："
    echo ""
    echo "  🔴 P0 立即处理："
    echo "     - 平台余额不足 → 紧急补充余额，切换备用账号"
    echo ""
    echo "  🟡 P1 尽快处理（15分钟内）："
    echo "     - Token 被禁用 → 通知客户更换 Token"
    echo "     - 上游大量过载 → 检查 Anthropic/Bedrock 服务状态"
    echo ""
    echo "  🔵 P2 今日内处理："
    echo "     - 限速触发频繁 → 评估是否需要增加上游 Key"
    echo "     - 超时次数偏高 → 检查 Nginx 超时配置"
    echo "     - 签名错误 → 升级 new-api 版本"
    echo ""
    echo "  参考文档：skills/ai-gateway-ops/SKILL.md"
}

# ── 主函数 ────────────────────────────────────────────────
main() {
    print_header
    check_error_rates
    check_rate_limits
    check_timeouts
    check_token_issues
    check_compatibility
    check_upstream_overload
    generate_summary

    echo ""
    echo -e "${BLUE}══════════════════════════════════════════════${NC}"
    echo -e "${GREEN}  巡检完成 - $TIMESTAMP${NC}"
    echo -e "${BLUE}══════════════════════════════════════════════${NC}"
    echo ""
}

main "$@"
