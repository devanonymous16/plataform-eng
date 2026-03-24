#!/usr/bin/env bash
# =============================================================================
# PlatformOne — Script de Setup Local
# Stack: OrbStack K8s | Jenkins | ArgoCD | Kyverno | Prometheus + Grafana
# Pré-requisitos: OrbStack com Kubernetes habilitado, Helm, kubectl
# =============================================================================
set -euo pipefail

# ── Cores para output ─────────────────────────────────────────────────────────
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
info()    { echo -e "${GREEN}[INFO]${NC} $1"; }
warning() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }
step()    { echo -e "\n${GREEN}══════════════════════════════════════════${NC}"; \
            echo -e "${GREEN} $1${NC}"; \
            echo -e "${GREEN}══════════════════════════════════════════${NC}"; }

# ── Verificar dependências ────────────────────────────────────────────────────
step "0/7 — Verificando dependências"

for cmd in kubectl helm docker; do
  command -v "$cmd" &>/dev/null || error "$cmd não encontrado. Instale antes de continuar."
  info "$cmd ✓"
done

kubectl cluster-info &>/dev/null || error "Kubernetes não está acessível. Verifique o OrbStack."
info "Cluster Kubernetes acessível ✓"

# ── 1. Namespaces ─────────────────────────────────────────────────────────────
step "1/7 — Criando namespaces"

for ns in argocd jenkins apps monitoring registry security; do
  kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f -
  info "Namespace '$ns' ✓"
done

# ── 2. Registry local ─────────────────────────────────────────────────────────
step "2/7 — Instalando Docker Registry local"

kubectl apply -f kubernetes/registry/registry.yaml
kubectl rollout status deployment/docker-registry -n registry --timeout=60s
info "Registry disponível em localhost:32001 ✓"

# Configura o Docker daemon para aceitar registry inseguro (necessário para localhost)
warning "Adicione ao Docker daemon.json se ainda não tiver: { \"insecure-registries\": [\"localhost:32001\"] }"

# ── 3. ArgoCD ─────────────────────────────────────────────────────────────────
step "3/7 — Instalando ArgoCD"

helm repo add argo https://argoproj.github.io/argo-helm 2>/dev/null || true
helm repo update

helm upgrade --install argocd argo/argo-cd \
  --namespace argocd \
  --set server.service.type=NodePort \
  --set server.service.nodePortHttp=32080 \
  --set server.insecure=true \
  --wait --timeout 5m

info "ArgoCD instalado ✓"
ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath="{.data.password}" | base64 -d)
info "ArgoCD UI : http://localhost:32080"
info "Login     : admin / $ARGOCD_PASSWORD"

# ── 4. Kyverno ────────────────────────────────────────────────────────────────
step "4/7 — Instalando Kyverno (Policy as Code)"

helm repo add kyverno https://kyverno.github.io/kyverno 2>/dev/null || true
helm repo update

helm upgrade --install kyverno kyverno/kyverno \
  --namespace security \
  --set admissionController.replicas=1 \
  --wait --timeout 5m

# Aplica as policies do projeto
kubectl apply -f kubernetes/security/kyverno/
info "Kyverno + policies instalados ✓"

# ── 5. Jenkins ────────────────────────────────────────────────────────────────
step "5/7 — Instalando Jenkins"

helm repo add jenkins https://charts.jenkins.io 2>/dev/null || true
helm repo update

helm upgrade --install jenkins jenkins/jenkins \
  --namespace jenkins \
  --values jenkins/helm/values.yaml \
  --wait --timeout 10m

info "Jenkins instalado ✓"
info "Jenkins UI : http://localhost:32000"
info "Login      : admin / platformone@2026"

# ── 6. Prometheus + Grafana ───────────────────────────────────────────────────
step "6/7 — Instalando Prometheus + Grafana"

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts 2>/dev/null || true
helm repo update

helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --values observability/prometheus-stack-values.yaml \
  --wait --timeout 10m

info "Prometheus + Grafana instalados ✓"
info "Grafana UI : http://localhost:32200"
info "Login      : admin / platformone@2026"

# ── 7. ArgoCD Application ─────────────────────────────────────────────────────
step "7/7 — Registrando Application no ArgoCD"

warning "Antes de continuar, edite o arquivo kubernetes/argocd/apps/sample-api.yaml"
warning "e substitua 'SEU_USUARIO' pelo seu usuário do GitHub."
read -r -p "Pressione ENTER após atualizar o repoURL no arquivo... "

kubectl apply -f kubernetes/argocd/apps/sample-api.yaml
info "Application 'sample-api' registrada no ArgoCD ✓"

# ── Resumo ────────────────────────────────────────────────────────────────────
step "Setup concluído!"

echo ""
echo -e "${GREEN}Serviços disponíveis:${NC}"
echo -e "  ArgoCD   → http://localhost:32080  (admin / senha acima)"
echo -e "  Jenkins  → http://localhost:32000  (admin / platformone@2026)"
echo -e "  Grafana  → http://localhost:32200  (admin / platformone@2026)"
echo -e "  API      → http://localhost:32100  (após primeiro deploy)"
echo ""
echo -e "${YELLOW}Próximos passos:${NC}"
echo -e "  1. Crie um repositório no GitHub e faça git push"
echo -e "  2. Configure o pipeline no Jenkins apontando para o seu repo"
echo -e "  3. Faça um push na sample-api e observe o fluxo completo"
echo ""
