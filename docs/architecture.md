# Architecture & Design Trade-offs

本文档记录 `ephemeral-ai-k8s-lab` 的核心架构决策、调度链路与工程权衡，供评审与面试深挖参考。

## 1. Bidirectional Node-Pool Hard Isolation

集群划分为两个职责明确的节点池，防止普通流量挤占昂贵算力或 AI 任务拖垮基础 Web 服务：

| Node Pool | Node Label | Taint | Allowed Workloads |
| :--- | :--- | :--- | :--- |
| `web-pool` | `workload=web` | *(none)* | Nginx, ArgoCD, system/monitoring components |
| `ai-inference-pool` | `workload=ai` | `workload=ai:NoSchedule` | Ollama Deployment, Team A / Team B Kueue Jobs |

### Why Both Toleration and Node Affinity Are Required

- **仅配置 Taint + Toleration：** 只能阻止普通 Pod 进入 `ai-inference-pool`，**不能**阻止带 Toleration 的 AI Pod 被调度器塞进 `web-pool`。
- **双向硬隔离策略：** AI 工作负载必须同时声明：
  1. `tolerations` 容忍 `workload=ai:NoSchedule`；
  2. `nodeAffinity`（`requiredDuringSchedulingIgnoredDuringExecution`）强制匹配 `workload=ai`。
- **Kueue `ResourceFlavor` 自动注入：** 对批处理 `batch/v1 Job`，由平台侧在 `ResourceFlavor` 中声明 `nodeLabels` 与 `nodeTolerations`。业务团队无需在每个 Job YAML 里重复抄写节点选择逻辑，降低误配风险。

## 2. Multi-Tenant Kueue Queue Hierarchy

```mermaid
flowchart TB
  Cohort["Cohort: ai-shared-cohort\n(Borrowing & Preemption Domain)"]
  CQ_A["ClusterQueue: team-a-cq\n(nominalQuota + borrowingLimit)"]
  CQ_B["ClusterQueue: team-b-cq\n(nominalQuota + borrowingLimit)"]
  LQ_A["LocalQueue: team-a-queue\n(ns: team-a)"]
  LQ_B["LocalQueue: team-b-queue\n(ns: team-b)"]
  RF["ResourceFlavor: ai-flavor\n(workload=ai + topologyName)"]
  Topo["Topology: lab-topology\n(block -> rack -> hostname)"]

  Topo --> RF
  RF --> CQ_A
  RF --> CQ_B
  CQ_A --- Cohort
  CQ_B --- Cohort
  CQ_A --> LQ_A
  CQ_B --> LQ_B
```

### Workload Separation: Service vs Batch

- **在线服务（`Nginx` / `Ollama` Deployments）：** 用于验证常驻服务的双向节点池隔离与资源上限保护。
- **批处理作业（`batch/v1 Job`）：** Kueue 的核心优势在于作业级准入控制（Quota Borrowing、Fair Sharing、Preemption、All-or-Nothing Admission 与 TAS）。Team A 与 Team B 通过各自命名空间的 `LocalQueue` 提交批处理任务。

### Kueue vs Native K8s v1.37 `Workload` / `PodGroup`

- **本项目主线选择 Kueue：** 在 Kind 与 GKE 上行为一致，开箱支持多租户配额借用、抢占和层级拓扑（TAS），无需修改托管控制面 Feature Gate。
- **演进方向（K8s v1.37）：** 原生 `Workload` 与 `PodGroup` API 已推进至 `scheduling.k8s.io/v1beta1`，但依赖默认关闭的 `GenericWorkload` Feature Gate。托管云（如 GKE）上往往无法按需开启，因此作为本地 Kind 的可选对比实验，而非主线依赖。

## 3. Ephemeral Cluster Bootstrap & ArgoCD Sync Waves

在“用完即毁”模型中，全新集群拉起时不存在 Kueue CRD。如果 ArgoCD 一次性并发同步全部 YAML，队列资源会因 `no matches for kind "ClusterQueue"` 或 Webhook 未就绪而报错。

解决方案是 **App-of-Apps + Sync Waves**：

1. **Wave 0 (`argocd.argoproj.io/sync-wave: "0"`):** 安装 Kueue 控制器与 CRD（并等待部署就绪）。
2. **Wave 1 (`argocd.argoproj.io/sync-wave: "1"`):** 应用 `Topology`、`ResourceFlavor`、`ClusterQueue`、`LocalQueue` 及命名空间。
3. **Wave 2 (`argocd.argoproj.io/sync-wave: "2"`):** 应用 Nginx、Ollama 与演示用的批处理 Jobs。

## 4. Managed GKE Control Plane vs Self-Managed

- **为什么不自建 3 台 Control Plane 节点？**
  - 运维成本：`etcd` 备份恢复、API Server 证书轮换、控制面升级与高可用仲裁需要大量持续维护。
  - 成本考量：GCP 为每个结算账号每月提供 **\$74.40** 的 GKE 管理费抵扣额度，覆盖 **1 个 Zonal Standard（或 Autopilot）集群**；自建 3 台 VM 的持续算力成本反而更高且无法用完即毁到极低单价。
- **权衡（Trade-offs）：** 托管控制面牺牲了对 Feature Gate（如 `GenericWorkload`）和 `kube-scheduler` 启动参数的自由定制权，但换来了更高的可靠性与极简的 IaC 生命周期管理。

## 5. FinOps & State Lifecycle Guardrails

- **分离持久层与临时层：**
  - `terraform/bootstrap/`：存放 GCS `tfstate` Bucket（启用 Versioning，利用 GCS 原生对象锁）与预算告警指导，**长期保留**。
  - `terraform/environments/lab/`：存放 GKE Zonal 集群、节点池、VPC 与 IAM，实验结束即 **`terraform destroy`**。
- **CI 安全边界：** 未来接入 GitHub Actions + WIF 后，流水线只允许执行静态检查（Checkov/Trivy）、`terraform plan` 与本地 Kind 验证，**禁止 push 自动 `terraform apply` 到 GKE**，防止中途失败留下未销毁的计费资源。
