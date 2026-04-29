#!/bin/bash
# ============================================================
# 故障复盘报告生成脚本
# 用法: ./generate-rca-report.sh
# 交互式引导生成标准 RCA 报告
# ============================================================

set -euo pipefail

TIMESTAMP=$(date '+%Y%m%d_%H%M%S')
OUTPUT_FILE="rca_report_${TIMESTAMP}.md"

BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

prompt() {
    echo -e "${YELLOW}$1${NC}"
    read -r -p "> " INPUT
    echo "$INPUT"
}

echo -e "${BLUE}"
echo "============================================"
echo "  故障复盘报告生成器 (RCA Report Generator)"
echo "============================================"
echo -e "${NC}"
echo "请按提示输入故障信息，将自动生成标准复盘报告。"
echo ""

# 收集基本信息
echo -e "${GREEN}── 基本信息 ──────────────────────────────${NC}"
TITLE=$(prompt "故障标题（简短描述，如：支付服务大量500报错）")
START_TIME=$(prompt "故障开始时间（格式：2024-01-15 14:30）")
END_TIME=$(prompt "故障恢复时间（格式：2024-01-15 15:45）")
LEVEL=$(prompt "故障等级（P0/P1/P2/P3）")
IMPACT=$(prompt "影响范围（如：影响约5000用户无法完成支付，持续75分钟）")
OWNER=$(prompt "故障负责人")

echo ""
echo -e "${GREEN}── 根因分析 ──────────────────────────────${NC}"
ROOT_CAUSE=$(prompt "根本原因（详细描述，不只是表象）")
TRIGGER=$(prompt "直接触发因素（什么操作/事件触发了故障）")
WHY_NOT_FOUND=$(prompt "为什么没有提前发现？（监控盲区/告警阈值/测试不足等）")

echo ""
echo -e "${GREEN}── 处理过程 ──────────────────────────────${NC}"
echo "请输入故障时间线（每行一条，格式：HH:MM 事件描述，输入空行结束）："
TIMELINE=""
while true; do
    read -r -p "> " LINE
    if [ -z "$LINE" ]; then break; fi
    TIMELINE="${TIMELINE}| ${LINE%% *} | ${LINE#* } |\n"
done

MITIGATION=$(prompt "止损措施（如何恢复服务的）")

echo ""
echo -e "${GREEN}── 改进措施 ──────────────────────────────${NC}"
echo "请输入改进措施（每行一条，格式：措施描述|负责人|截止日期，输入空行结束）："
ACTIONS=""
while true; do
    read -r -p "> " LINE
    if [ -z "$LINE" ]; then break; fi
    IFS='|' read -r ACTION OWNER_A DEADLINE <<< "$LINE"
    ACTIONS="${ACTIONS}| ${ACTION} | @${OWNER_A} | ${DEADLINE} | P1 |\n"
done

LESSON=$(prompt "最重要的一条经验教训")

# 计算持续时间
START_EPOCH=$(date -d "$START_TIME" +%s 2>/dev/null || echo "0")
END_EPOCH=$(date -d "$END_TIME" +%s 2>/dev/null || echo "0")
if [ "$START_EPOCH" -gt 0 ] && [ "$END_EPOCH" -gt 0 ]; then
    DURATION=$(( (END_EPOCH - START_EPOCH) / 60 ))
    DURATION_STR="${DURATION} 分钟"
else
    DURATION_STR="请手动填写"
fi

# 生成报告
cat > "$OUTPUT_FILE" << EOF
# 故障复盘报告

> 文档状态：草稿  
> 生成时间：$(date '+%Y-%m-%d %H:%M:%S')  
> 负责人：${OWNER}

---

## 基本信息

| 项目 | 内容 |
|------|------|
| 故障标题 | ${TITLE} |
| 故障等级 | ${LEVEL} |
| 开始时间 | ${START_TIME} |
| 恢复时间 | ${END_TIME} |
| 持续时长 | ${DURATION_STR} |
| 影响范围 | ${IMPACT} |
| 故障负责人 | ${OWNER} |

---

## 故障时间线

| 时间 | 事件 |
|------|------|
$(echo -e "$TIMELINE")

---

## 根本原因分析

### 根本原因

${ROOT_CAUSE}

### 直接触发因素

${TRIGGER}

### 为什么没有提前发现？

${WHY_NOT_FOUND}

---

## 止损措施

${MITIGATION}

---

## 改进措施

| 措施 | 负责人 | 截止日期 | 优先级 |
|------|--------|----------|--------|
$(echo -e "$ACTIONS")

---

## 经验总结

> ${LESSON}

---

## 附录

- [ ] 相关监控截图
- [ ] 关键日志片段
- [ ] 变更记录链接

---

*本报告由 ops-troubleshooter 自动生成，请在分享前进行人工审核和补充。*
EOF

echo ""
echo -e "${GREEN}✓ 复盘报告已生成：${OUTPUT_FILE}${NC}"
echo ""
echo "下一步："
echo "  1. 打开报告文件进行审核和补充"
echo "  2. 分享给相关团队"
echo "  3. 跟踪改进措施的执行情况"
