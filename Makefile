.PHONY: help tf-bootstrap tf-up argocd-bootstrap demo-borrow demo-reclaim demo-status tf-down check-leftovers

PROJECT_ID ?= $(error Set PROJECT_ID=<your-gcp-project-id>)
ZONE       ?= us-central1-a
CLUSTER    ?= ephemeral-ai-k8s-lab

help: ## Show available targets
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-18s %s\n", $$1, $$2}'

tf-bootstrap: ## One-time setup: create persistent GCS tfstate bucket
	cd terraform/bootstrap && terraform init && terraform apply

tf-up: ## Provision ephemeral GKE Zonal cluster and configure kubectl
	cd terraform/environments/lab && terraform init -backend-config=backend.hcl && terraform apply
	gcloud container clusters get-credentials $(CLUSTER) --zone $(ZONE) --project $(PROJECT_ID)

argocd-bootstrap: ## Install ArgoCD and register App-of-Apps root application
	kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
	kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
	kubectl rollout status deployment/argocd-server -n argocd --timeout=180s
	kubectl apply -f k8s/argocd/root-app.yaml

demo-borrow: ## Submit Team B job that borrows idle quota from Team A
	kubectl create -f k8s/scheduling/demo-jobs/team-b-borrow-job.yaml

demo-reclaim: ## Submit Team A job to trigger quota reclamation / preemption
	kubectl create -f k8s/scheduling/demo-jobs/team-a-reclaim-job.yaml

demo-status: ## Inspect heterogeneous nodes, pods, Kueue queues, and workloads
	kubectl get nodes -L workload,pool,lab.kueue.x-k8s.io/topology-rack
	@echo "--- Pods ---"
	kubectl get pods -A -o wide | grep -E "NAMESPACE|web-lab|ai-lab|team-a|team-b"
	@echo "--- Kueue Workloads ---"
	kubectl get workloads -A
	@echo "--- ClusterQueues ---"
	kubectl get clusterqueues

tf-down: ## Destroy ephemeral GKE cluster and stop compute billing
	cd terraform/environments/lab && terraform destroy

check-leftovers: ## Verify no lingering GKE clusters, Compute disks, or static IPs
	@echo "=== GKE Clusters ==="
	gcloud container clusters list --project $(PROJECT_ID)
	@echo "=== Compute Disks ==="
	gcloud compute disks list --project $(PROJECT_ID)
	@echo "=== External IP Addresses ==="
	gcloud compute addresses list --project $(PROJECT_ID)
