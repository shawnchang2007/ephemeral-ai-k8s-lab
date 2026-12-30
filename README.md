# ephemeral-ai-k8s-lab

> On-demand heterogeneous Kubernetes node pools with Kueue job queuing, Terraform, and ArgoCD GitOps.
>
> 基于 Kubernetes 与 Kueue 的按需异构 AI 算力调度平台

A reproducible Infrastructure / AI Infra PoC lab demonstrating how to separate general web workloads from AI inference/batch jobs, enforce multi-tenant fair-share queuing with Kueue, reconcile state via ArgoCD GitOps, and tear down cloud infrastructure to \$0 between experiments.

## Architecture Overview

```mermaid
flowchart LR
  subgraph IaC["Provisioning (Ephemeral)"]
    TF["Terraform\n(GCS Remote Backend)"] --> GKE["GKE Zonal Standard\n(us-central1-a, Spot)"]
    Kind["Kind\n(Local $0 Lab)"]
  end

  subgraph Cluster["Kubernetes Cluster"]
    subgraph WebPool["web-pool (workload=web)"]
      Nginx["Nginx Deployment"]
      Sys["System / Monitoring"]
    end

    subgraph AIPool["ai-inference-pool (workload=ai, NoSchedule)"]
      Ollama["Ollama Deployment\n(CPU Simulation)"]
      TeamA["Team A batch/v1 Jobs"]
      TeamB["Team B batch/v1 Jobs"]
    end

    Kueue["Kueue Controller\n(Cohort / Borrowing / Preemption / TAS)"]
    ArgoCD["ArgoCD\n(App-of-Apps + Sync Waves)"]
  end

  Git["GitHub Repo\n(k8s/)"] --> ArgoCD
  ArgoCD -->|Wave 0: CRDs| Kueue
  ArgoCD -->|Wave 1: Queues| Kueue
  ArgoCD -->|Wave 2: Workloads| WebPool
  ArgoCD -->|Wave 2: Workloads| AIPool
  Kueue -->|Admit & Inject Tolerations| TeamA
  Kueue -->|Admit & Inject Tolerations| TeamB
  GKE --> WebPool
  GKE --> AIPool
  Kind --> WebPool
  Kind --> AIPool
```

## Tech Stack

| Module | Choice | Notes |
| :--- | :--- | :--- |
| IaC | Terraform | GCS remote backend with versioning and native object locking |
| Local Cluster | Kind | Multi-node local Kubernetes simulation (\$0) |
| Cloud Cluster | GCP GKE (Zonal) | On-demand `us-central1-a` Standard cluster + Spot nodes |
| Job Queuing & Scheduling | Kueue | Multi-tenant quotas, borrowing, preemption, all-or-nothing admission, TAS |
| GitOps | ArgoCD | App-of-Apps with Sync Waves reconciling `k8s/` |
| AI Workload (Simulated) | Ollama | Lightweight quantized model (e.g., Qwen2.5-0.5B / Gemma-2B) on CPU |
| Web Workload | Nginx | Validates routing and isolation on `web-pool` |
| Security & CI (Optional) | GitHub Actions + WIF + Trivy/Checkov | Keyless auth, static scanning, `terraform plan` only |

## Repository Structure

```text
ephemeral-ai-k8s-lab/
├── .gitignore              # Blocks .terraform/, *.tfstate, *.tfvars, secrets, kubeconfig
├── README.md               # Overview, architecture diagram, quickstart & teardown
├── docs/
│   ├── architecture.md     # Architecture details, isolation rules, and trade-offs
│   └── troubleshooting.md  # Fault-injection scenarios and root-cause notes
├── terraform/
│   ├── bootstrap/          # Persistent foundation: GCS tfstate bucket & budget guidance
│   └── environments/
│       └── lab/            # Ephemeral GKE Zonal cluster, node pools, VPC, IAM
├── kind/                   # Local $0 multi-node Kind cluster config
└── k8s/
    ├── base/               # Base workloads (Nginx, Ollama, batch Jobs)
    ├── scheduling/         # Taints, Affinity, Kueue Topology/Flavor/Queues
    └── argocd/             # ArgoCD App-of-Apps and Sync Wave Applications
```

## Quickstart & Teardown

> **Status:** Phase 0 (repository skeleton & docs initialized). Manifests and Terraform modules will be added in upcoming phases.

### 1. Local Kind Lab (\$0, Recommended First)

```bash
# Planned for Phase 1 & Phase 2
kind create cluster --config kind/cluster-config.yaml
# Install Kueue & ArgoCD, apply k8s/ scheduling and workloads
# Verify isolation, quota borrowing, preemption, and TAS
kind delete cluster --name ephemeral-ai-k8s-lab
```

### 2. On-Demand GKE Zonal Lab

```bash
# Planned for Phase 3
cd terraform/environments/lab
terraform init
terraform plan
terraform apply

# ... Run the 4-act demo & capture evidence ...

terraform destroy
```

## FinOps Guardrails

- **Single Zonal Standard cluster** (e.g., `us-central1-a`) to stay within GCP's **\$74.40/month** cluster management fee free-tier credit (applies only to one Zonal Standard or Autopilot cluster, not regional).
- **Spot VMs + `30GB pd-standard` boot disks** on node pools to keep short-lived lab runs under ~\$1–2 total.
- **No always-on extras:** avoid Cloud SQL, Cloud Load Balancing, Cloud NAT, and lingering unattached external IPv4 addresses.
- **Budget alerts:** configure a \$5–\$10 monthly billing budget with 50% and 90% alert thresholds.
- **Local first:** debug taints, affinities, Kueue queues, and ArgoCD Sync Waves in Kind before provisioning GKE.

## Documentation

- [Architecture & Trade-offs](docs/architecture.md)
- [Troubleshooting & Fault Injection Log](docs/troubleshooting.md)
