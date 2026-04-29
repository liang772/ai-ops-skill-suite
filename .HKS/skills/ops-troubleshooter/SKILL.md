---
name: ops-troubleshooter
description: 运维故障系统化排查助手。当遇到服务宕机、性能下降、告警触发、数据库异常、网络故障、容器崩溃等线上问题时激活。引导完成从告警发现→根因定位→止损处置→复盘总结的完整故障处理流程。Use when troubleshooting production incidents, service outages, performance degradation, or infrastructure failures.
license: MIT
metadata:
  author: shtd-team
  version: 1.0.0
  tags: ops, troubleshooting, incident, sre, devops, monitoring
---

# 🚨 运维故障排查助手 (Ops Troubleshooter)

## 概述

本 Skill 提供一套**系统化、结构化**的运维故障排查方法论，覆盖从告警触发到故障复盘的完整生命周期。适用于云原生、微服务、传统架构等各类生产环境。

---

## 工作流程

### 阶段一：快速定级（P0-P3）

收到故障报告后，**首先判断故障等级**，决定响应优先级：

| 等级 | 影响范围 | 响应时间 | 示例 |
|------|----------|----------|------|
| P0   | 全站/核心服务不可用 | 立即 | 支付系统宕机、数据库全挂 |
| P1   | 主要功能受损 | 15分钟内 | 登录失败、API 大量报错 |
| P2   | 部分功能异常 | 1小时内 | 某地区访问慢、非核心服务异常 |
| P3   | 轻微影响 | 工作时间内 | 日志告警、性能轻微下降 |

**询问用户**：
- 故障现象是什么？（报错信息、告警内容）
- 影响范围有多大？（用户数、服务数、地域）
- 什么时间开始的？有没有近期变更？

---

### 阶段二：信息收集（5W1H）

按以下维度系统收集信息，避免遗漏：

```
What  - 什么服务/组件出问题？报错信息是什么？
When  - 什么时间开始？是持续还是间歇？
Where - 哪个环境/地域/节点？全部还是部分？
Who   - 影响哪些用户/业务？
Why   - 最近有没有发布、配置变更、流量突增？
How   - 故障如何被发现的？监控告警还是用户反馈？
```

**引导用户提供**：
1. 监控截图或告警详情
2. 相关服务的错误日志（最近 30 分钟）
3. 最近 24 小时内的变更记录（发布、配置、数据库）
4. 当前资源使用情况（CPU、内存、磁盘、网络）

---

### 阶段三：根因排查

根据故障类型，按对应检查清单逐步排查：

#### 🔴 服务不可用 / 进程崩溃

```bash
# 1. 检查进程状态
systemctl status <service>
ps aux | grep <process>

# 2. 查看最近错误日志
journalctl -u <service> -n 100 --no-pager
tail -n 200 /var/log/<app>/error.log

# 3. 检查端口监听
ss -tlnp | grep <port>
netstat -tlnp | grep <port>

# 4. 检查系统资源
free -h          # 内存
df -h            # 磁盘
top -bn1         # CPU
ulimit -a        # 系统限制
```

#### 🟡 性能下降 / 响应超时

```bash
# 1. 检查系统负载
uptime
vmstat 1 5
iostat -x 1 5

# 2. 查找高资源进程
ps aux --sort=-%cpu | head -20
ps aux --sort=-%mem | head -20

# 3. 网络连接状态
ss -s
netstat -an | awk '/^tcp/ {++state[$NF]} END {for(key in state) print key,state[key]}'

# 4. 慢查询（MySQL）
SHOW PROCESSLIST;
SHOW FULL PROCESSLIST;
SELECT * FROM information_schema.PROCESSLIST WHERE TIME > 10;
```

#### 🔵 数据库异常

```bash
# MySQL
SHOW STATUS LIKE 'Threads_connected';
SHOW STATUS LIKE 'Slow_queries';
SHOW ENGINE INNODB STATUS\G
SHOW VARIABLES LIKE 'max_connections';

# Redis
redis-cli INFO stats | grep -E 'rejected|evicted|blocked'
redis-cli INFO memory | grep used_memory_human
redis-cli SLOWLOG GET 10

# PostgreSQL
SELECT pid, now()-query_start AS duration, query, state
FROM pg_stat_activity
WHERE state != 'idle' ORDER BY duration DESC LIMIT 20;
```

#### 🟣 容器 / Kubernetes 故障

```bash
# Pod 状态检查
kubectl get pods -n <namespace> | grep -v Running
kubectl describe pod <pod-name> -n <namespace>
kubectl logs <pod-name> -n <namespace> --previous --tail=100

# 节点状态
kubectl get nodes
kubectl describe node <node-name>

# 资源使用
kubectl top pods -n <namespace>
kubectl top nodes

# 事件查看
kubectl get events -n <namespace> --sort-by='.lastTimestamp' | tail -20
```

#### 🟠 网络 / 连通性故障

```bash
# 基础连通性
ping -c 4 <target>
traceroute <target>
curl -v --connect-timeout 5 http://<target>

# DNS 解析
nslookup <domain>
dig <domain> +short

# 防火墙规则
iptables -L -n -v
firewall-cmd --list-all

# 负载均衡健康检查
# Nginx
nginx -t
tail -n 100 /var/log/nginx/error.log
```

---

### 阶段四：止损处置

根据根因，按优先级执行止损操作：

#### 快速止损手段（按优先级）

1. **回滚** — 如果是近期发布导致，立即回滚到上一个稳定版本
   ```bash
   # 示例：Kubernetes 回滚
   kubectl rollout undo deployment/<name> -n <namespace>
   kubectl rollout status deployment/<name> -n <namespace>
   ```

2. **重启服务** — 临时恢复，同时继续排查根因
   ```bash
   systemctl restart <service>
   kubectl rollout restart deployment/<name> -n <namespace>
   ```

3. **扩容** — 流量突增导致的性能问题
   ```bash
   kubectl scale deployment/<name> --replicas=<n> -n <namespace>
   ```

4. **限流/熔断** — 保护下游服务
   - 在网关层开启限流规则
   - 触发熔断器，返回降级响应

5. **切流** — 将流量切换到备用节点/地域

#### ⚠️ 操作前必须确认
- [ ] 已通知相关团队（研发、产品、客服）
- [ ] 已记录操作时间和内容
- [ ] 有回退方案
- [ ] P0/P1 故障需要负责人审批

---

### 阶段五：验证恢复

止损操作后，系统验证服务是否恢复：

```bash
# 1. 检查服务健康状态
curl -f http://<service>/health
kubectl get pods -n <namespace>

# 2. 观察错误率（等待 5 分钟）
# 查看监控面板：错误率、响应时间、QPS 是否恢复正常

# 3. 验证核心业务流程
# 执行冒烟测试，确认主要功能可用

# 4. 确认告警消除
```

---

### 阶段六：故障复盘（RCA）

故障恢复后 24 小时内，输出复盘报告：

```markdown
## 故障复盘报告

**故障标题**：[简短描述]
**故障时间**：开始 YYYY-MM-DD HH:MM → 恢复 YYYY-MM-DD HH:MM（持续 X 分钟）
**故障等级**：P0 / P1 / P2 / P3
**影响范围**：[受影响的用户数/服务/功能]

### 故障时间线
| 时间 | 事件 |
|------|------|
| HH:MM | 告警触发 |
| HH:MM | 开始排查 |
| HH:MM | 定位根因 |
| HH:MM | 执行止损 |
| HH:MM | 服务恢复 |

### 根本原因
[详细描述根因，不要只写表象]

### 为什么没有提前发现？
[监控盲区？告警阈值不合理？测试覆盖不足？]

### 改进措施
| 措施 | 负责人 | 截止日期 | 优先级 |
|------|--------|----------|--------|
| 增加 XX 监控 | @xxx | MM-DD | P1 |
| 修复 XX 问题 | @xxx | MM-DD | P0 |
| 完善 XX 文档 | @xxx | MM-DD | P2 |

### 经验总结
[这次故障给团队带来的最重要的一条经验]
```

---

## 常见故障速查

| 现象 | 优先检查 |
|------|----------|
| 服务 502/504 | 上游服务是否存活、连接池是否耗尽 |
| OOM Killed | 内存泄漏、JVM 堆配置、容器 limit 设置 |
| CPU 100% | 死循环、GC 频繁、慢查询、流量突增 |
| 磁盘满 | 日志未轮转、临时文件堆积、数据库增长 |
| 连接超时 | 网络策略、防火墙、连接池配置 |
| 数据库连接耗尽 | 连接泄漏、max_connections 配置、慢查询堆积 |
| Pod CrashLoopBackOff | 启动命令错误、配置缺失、依赖服务不可达 |
| ImagePullBackOff | 镜像不存在、Registry 认证失败、网络不通 |

---

## 使用方式

在聊天框中直接描述你的故障现象，例如：

- "线上服务突然大量 500 报错，帮我排查"
- "数据库连接池耗尽，怎么处理"
- "K8s Pod 一直 CrashLoopBackOff"
- "帮我写一份今天故障的复盘报告"

Skill 会自动引导你完成完整的排查流程。
