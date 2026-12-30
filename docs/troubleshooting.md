# Troubleshooting & Fault Injection Log

> 本文件用于记录亲手复现并解决的真实故障案例。每个案例保留完整排查链路（现象 → 诊断命令与关键输出 → 根因 → 修复 → 防护/面试要点）。

---

## Case 1: `OOMKilled` (Exit Code 137) on Ollama Model Load

- **状态：** 待实验复现（Phase 1 / Phase 4）
- **故障注入设计：** 将 Ollama Deployment 的 `resources.limits.memory` 刻意设置为 `256Mi`，加载轻量量化模型（如 `Qwen2.5-0.5B`）时触发 cgroup 内存超限终止。
- **排查顺序：**
  1. `kubectl get pods -n ai-lab -w` — 观察状态进入 `OOMKilled` / `CrashLoopBackOff`
  2. `kubectl describe pod <ollama-pod> -n ai-lab` — 重点核对 `Last State.Terminated.Reason: OOMKilled` 与 `Exit Code: 137`
  3. `kubectl logs <ollama-pod> -n ai-lab --previous` — 查看容器被杀前的最后日志
- **关键输出 / 截图：** *(待补充)*
- **根因分析：** *(待补充)*
- **修复方案：** 合理设置 `requests` 与 `limits`（例如 `limits.memory: 2Gi`），确保与节点可用内存匹配。
- **面试要点：** 区分 `Exit Code 137`（SIGKILL / OOMKilled）与应用自身崩溃（Exit Code 1），说明 `requests`（调度依据）与 `limits`（cgroup 限制）的差异。

---

## Case 2: `Pending` Due to Taint/Toleration Mismatch, Node Affinity, or Resource Fragmentation

- **状态：** 待实验复现（Phase 1 / Phase 4）
- **故障注入设计：**
  - 子场景 A：向 `ai-inference-pool` 提交缺少 Toleration 的普通 Pod，或为 AI Pod 配置错误的 `nodeAffinity` 标签；
  - 子场景 B：在剩余总 CPU 足够但分散在多个节点时，提交一个单 Pod 无法满足的大规格请求（或需要同拓扑域的成组任务）。
- **排查顺序：**
  1. `kubectl get pods -n <ns> -o wide` — 确认长期处于 `Pending`
  2. `kubectl describe pod <pending-pod> -n <ns>` — 读取 `Events` 中的 `FailedScheduling` 原因（例如 `untolerated taint`、`didn't match Pod's node affinity`、`Insufficient cpu`）
  3. `kubectl describe nodes | grep -A 5 -E "Taints|Allocated resources"` — 对照节点污点与已分配资源碎片
- **关键输出 / 截图：** *(待补充)*
- **根因分析：** *(待补充)*
- **修复方案：** 补齐 Toleration + Node Affinity（或改由 Kueue `ResourceFlavor` 自动注入）；针对碎片/协同任务启用 Kueue 排队与 TAS。
- **面试要点：** 为什么单靠 `kubectl logs` 对 `Pending` 无效？普通 `kube-scheduler` 单 Pod 调度与 Kueue 准入/TAS 在面对碎片时的核心差异是什么？

---

## Case 3: Kueue Quota Borrowing & Preemption Graceful Eviction / Requeuing

- **状态：** 待实验复现（Phase 1 / Phase 4）
- **故障注入设计：** Team A 空闲时由 Team B 提交超出自身 `nominalQuota` 的 `batch/v1 Job` 借用配额；随后 Team A 提交高优/自有配额任务，触发 Kueue 抢占与优雅驱逐。
- **排查顺序：**
  1. `kubectl get workloads -A -w` — 观察 `ADMITTED`、`EVICTED` 与 `SUSPENDED` 状态流转
  2. `kubectl describe clusterqueue <cq-name>` — 查看 `Pending Workloads` 与借用配额（`Borrowed`）
  3. `kubectl describe workload <workload-name> -n team-b` — 读取抢占事件（`Evicted` / `Preempted`）与原因
  4. `kubectl get jobs -n team-b` — 验证被抢占任务重新挂起排队，并在算力释放后恢复调度
- **关键输出 / 截图：** *(待补充)*
- **根因分析：** *(待补充)*
- **修复 / 验证结果：** *(待补充)*
- **面试要点：** 节点进入 `NotReady`（超过默认 40s 心跳宽限期）且旧 Pod 尚未确认终止时，过早释放拓扑槽位或重调度可能引发什么状态一致性/双写风险？

---

## Appendix: Local Environment Verification Note

- **记录时间：** 2026-12-30
- **现象：** 使用 Antigravity GitHub 插件提供的 `gh` CLI 在 macOS 上访问 `api.github.com` 报 `x509: OSStatus -26276` / `certificate is not trusted`，而 `curl -vI https://api.github.com` 正常返回 Let's Encrypt `YE2` 官方证书。
- **根因：** 并非网络劫持；插件本地代理通过 `SSL_CERT_FILE` 注入临时 CA，Go 编译的 `gh` 在 macOS 上默认走系统钥匙串而非该环境变量；`git` 原生支持该环境变量，`git ls-remote` 正常连通。
- **结论：** GitHub 实际证书链正常，无需修改系统网络或关闭 HTTPS 校验。
