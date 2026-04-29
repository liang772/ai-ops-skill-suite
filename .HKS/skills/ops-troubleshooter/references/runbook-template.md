# 故障处理 Runbook 模板

## 使用说明

将此模板复制到你的项目 Wiki 或文档系统，为每个核心服务创建专属 Runbook。

---

# [服务名称] 故障处理 Runbook

**服务负责人**：@xxx  
**备用联系人**：@xxx  
**最后更新**：YYYY-MM-DD  
**文档版本**：v1.0

---

## 服务概述

| 项目 | 内容 |
|------|------|
| 服务名称 | |
| 服务描述 | |
| 部署环境 | 生产 / 预发 / 测试 |
| 部署方式 | K8s / Docker / 物理机 |
| 依赖服务 | MySQL / Redis / MQ / ... |
| 监控地址 | http://grafana/... |
| 日志地址 | http://kibana/... |
| 告警群组 | 钉钉群 / 企微群 |

---

## 健康检查

```bash
# 服务健康检查接口
curl http://<service-host>:<port>/health

# 预期返回
{"status": "ok", "version": "x.x.x"}

# 检查进程
ps aux | grep <process-name>

# 检查端口
ss -tlnp | grep <port>
```

---

## 常见故障处理

### 故障1：服务无响应

**现象**：健康检查接口超时，监控显示服务不可达

**排查步骤**：
1. 检查进程是否存在
2. 检查端口是否监听
3. 查看最近错误日志
4. 检查依赖服务（数据库、缓存）是否正常

**处理方式**：
```bash
# 重启服务
systemctl restart <service-name>

# 或 K8s 重启
kubectl rollout restart deployment/<name> -n <namespace>
```

**验证**：重启后等待 30 秒，再次执行健康检查

---

### 故障2：响应时间过长

**现象**：P99 响应时间超过 2 秒，告警触发

**排查步骤**：
1. 检查数据库慢查询
2. 检查 Redis 连接和命中率
3. 检查 GC 日志（Java 服务）
4. 检查系统 CPU/内存/IO

**处理方式**：
- 临时扩容：增加实例数
- 开启限流：保护服务不被打垮
- 联系 DBA 处理慢查询

---

### 故障3：内存溢出（OOM）

**现象**：进程被系统 Kill，日志中出现 OOM Killed

**排查步骤**：
```bash
# 查看系统 OOM 日志
dmesg | grep -i "out of memory"
journalctl -k | grep -i "oom"

# 查看内存使用趋势（监控面板）
```

**处理方式**：
1. 立即重启服务恢复可用性
2. 调整 JVM 堆大小或容器内存 limit
3. 排查内存泄漏（heap dump 分析）

---

## 回滚操作

```bash
# 查看历史版本
kubectl rollout history deployment/<name> -n <namespace>

# 回滚到上一版本
kubectl rollout undo deployment/<name> -n <namespace>

# 回滚到指定版本
kubectl rollout undo deployment/<name> --to-revision=<n> -n <namespace>

# 确认回滚状态
kubectl rollout status deployment/<name> -n <namespace>
```

---

## 联系升级路径

```
值班工程师
    ↓ (15分钟未解决)
服务负责人
    ↓ (30分钟未解决)
技术负责人
    ↓ (P0故障立即)
CTO / 管理层
```

---

## 相关资源

- 监控面板：[链接]
- 日志系统：[链接]
- 部署系统：[链接]
- 告警配置：[链接]
- 架构文档：[链接]
