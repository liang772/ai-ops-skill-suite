#!/bin/bash
# ============================================================
# 服务健康快速检查脚本
# 用法: ./check-service-health.sh <service_name> [port]
# 示例: ./check-service-health.sh nginx 80
# ============================================================

set -euo pipefail

SERVICE=${1:-""}
PORT=${2:-""}
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

print_header() {
    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}  运维故障快速检查 - $TIMESTAMP${NC}"
    echo -e "${BLUE}========================================${NC}\n"
}

check_pass() { echo -e "  ${GREEN}✓${NC} $1"; }
check_fail() { echo -e "  ${RED}✗${NC} $1"; }
check_warn() { echo -e "  ${YELLOW}⚠${NC} $1"; }
section() { echo -e "\n${YELLOW}▶ $1${NC}"; }

# ── 系统资源检查 ──────────────────────────────────────────
check_system_resources() {
    section "系统资源"

    # CPU 负载
    LOAD=$(uptime | awk -F'load average:' '{print $2}' | awk '{print $1}' | tr -d ',')
    CPU_CORES=$(nproc)
    LOAD_INT=$(echo "$LOAD" | cut -d'.' -f1)
    if [ "$LOAD_INT" -gt "$CPU_CORES" ]; then
        check_fail "CPU 负载过高: $LOAD (核心数: $CPU_CORES)"
    else
        check_pass "CPU 负载正常: $LOAD (核心数: $CPU_CORES)"
    fi

    # 内存使用
    MEM_INFO=$(free -h | grep Mem)
    MEM_TOTAL=$(echo $MEM_INFO | awk '{print $2}')
    MEM_USED=$(echo $MEM_INFO | awk '{print $3}')
    MEM_PCT=$(free | grep Mem | awk '{printf "%.0f", $3/$2 * 100}')
    if [ "$MEM_PCT" -gt 90 ]; then
        check_fail "内存使用率过高: ${MEM_PCT}% (${MEM_USED}/${MEM_TOTAL})"
    elif [ "$MEM_PCT" -gt 75 ]; then
        check_warn "内存使用率偏高: ${MEM_PCT}% (${MEM_USED}/${MEM_TOTAL})"
    else
        check_pass "内存使用正常: ${MEM_PCT}% (${MEM_USED}/${MEM_TOTAL})"
    fi

    # 磁盘使用
    while IFS= read -r line; do
        USAGE=$(echo "$line" | awk '{print $5}' | tr -d '%')
        MOUNT=$(echo "$line" | awk '{print $6}')
        if [ "$USAGE" -gt 90 ]; then
            check_fail "磁盘空间不足: $MOUNT 使用率 ${USAGE}%"
        elif [ "$USAGE" -gt 80 ]; then
            check_warn "磁盘空间偏高: $MOUNT 使用率 ${USAGE}%"
        else
            check_pass "磁盘空间正常: $MOUNT 使用率 ${USAGE}%"
        fi
    done < <(df -h | grep -vE '^Filesystem|tmpfs|cdrom|udev' | awk 'NR>0')
}

# ── 服务进程检查 ──────────────────────────────────────────
check_service_process() {
    if [ -z "$SERVICE" ]; then return; fi
    section "服务进程: $SERVICE"

    # systemd 服务检查
    if systemctl is-active --quiet "$SERVICE" 2>/dev/null; then
        check_pass "systemd 服务运行中: $SERVICE"
        UPTIME=$(systemctl show "$SERVICE" --property=ActiveEnterTimestamp | cut -d'=' -f2)
        echo "     启动时间: $UPTIME"
    elif pgrep -x "$SERVICE" > /dev/null 2>&1; then
        check_pass "进程运行中: $SERVICE (PID: $(pgrep -x $SERVICE | head -1))"
    else
        check_fail "服务/进程未运行: $SERVICE"
        echo ""
        echo "  最近日志（最后20行）："
        journalctl -u "$SERVICE" -n 20 --no-pager 2>/dev/null || \
            echo "  无法获取 systemd 日志，请手动检查应用日志"
    fi
}

# ── 端口监听检查 ──────────────────────────────────────────
check_port() {
    if [ -z "$PORT" ]; then return; fi
    section "端口监听: $PORT"

    if ss -tlnp | grep -q ":$PORT "; then
        PROC=$(ss -tlnp | grep ":$PORT " | awk '{print $NF}')
        check_pass "端口 $PORT 正在监听 ($PROC)"
    else
        check_fail "端口 $PORT 未监听"
    fi
}

# ── 网络连接状态 ──────────────────────────────────────────
check_network_connections() {
    section "网络连接状态"

    # TCP 连接统计
    echo "  TCP 连接状态统计："
    ss -an | awk '/^tcp/ {state[$2]++} END {for(s in state) printf "    %-20s %d\n", s, state[s]}' | sort

    # TIME_WAIT 过多警告
    TW_COUNT=$(ss -an | grep TIME-WAIT | wc -l)
    if [ "$TW_COUNT" -gt 1000 ]; then
        check_warn "TIME_WAIT 连接过多: $TW_COUNT"
    fi

    # CLOSE_WAIT 检查（通常意味着连接泄漏）
    CW_COUNT=$(ss -an | grep CLOSE-WAIT | wc -l)
    if [ "$CW_COUNT" -gt 100 ]; then
        check_fail "CLOSE_WAIT 连接异常: $CW_COUNT (可能存在连接泄漏)"
    fi
}

# ── 最近系统错误 ──────────────────────────────────────────
check_recent_errors() {
    section "最近系统错误（最近1小时）"

    # OOM 检查
    OOM_COUNT=$(dmesg --since "1 hour ago" 2>/dev/null | grep -c "Out of memory" || true)
    if [ "$OOM_COUNT" -gt 0 ]; then
        check_fail "发现 OOM 事件: $OOM_COUNT 次"
        dmesg --since "1 hour ago" 2>/dev/null | grep "Out of memory" | tail -3
    else
        check_pass "无 OOM 事件"
    fi

    # 内核错误
    KERN_ERR=$(dmesg --since "1 hour ago" --level=err,crit,alert,emerg 2>/dev/null | wc -l || true)
    if [ "$KERN_ERR" -gt 0 ]; then
        check_warn "内核错误日志: $KERN_ERR 条"
        dmesg --since "1 hour ago" --level=err,crit,alert,emerg 2>/dev/null | tail -5
    else
        check_pass "无内核错误"
    fi
}

# ── 主函数 ────────────────────────────────────────────────
main() {
    print_header

    if [ -z "$SERVICE" ]; then
        echo -e "${YELLOW}提示: 可指定服务名进行详细检查${NC}"
        echo -e "用法: $0 <service_name> [port]\n"
    fi

    check_system_resources
    check_service_process
    check_port
    check_network_connections
    check_recent_errors

    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}  检查完成${NC}"
    echo -e "${BLUE}========================================${NC}\n"
}

main "$@"
