#!/bin/bash

set -euo pipefail

# ------------------------------------------------ #
#                     Constants
# ------------------------------------------------ #
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly CLUSTER_NAME="bonus"
readonly GITLAB_HELM_REPO="https://charts.gitlab.io/"
readonly ARGOCD_HELM_REPO="https://argoproj.github.io/argo-helm"
readonly GITLAB_VALUES="${SCRIPT_DIR}/../confs/values.yaml"
readonly TIMEOUT_GITLAB=3600
readonly TIMEOUT_ARGOCD=600
readonly ROOT_USER='root'
readonly GITLAB_EMAIL="admin@example.com"
readonly REPO_NAME='efarhat'
readonly GITLAB_DOMAIN="gitlab.k3d.local"
readonly GITLAB_PORT="8080"
readonly GITLAB_URL="http://${GITLAB_DOMAIN}"
readonly APP_PATH="/home/naima/mahdi/efarhat"
readonly APP_VALUES="${SCRIPT_DIR}/../confs/application.yaml"

# colors for output
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly NC='\033[0m'


GITLAB_TOKEN=""

# ------------------------------------------------ #
#                     Logging
# ------------------------------------------------ #
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# ------------------------------------------------ #
#                   Validation
# ------------------------------------------------ #
check_files() {
    local files=("$GITLAB_VALUES" "$APP_VALUES")
    for file in "${files[@]}"; do
        if [[ ! -f "$file" ]]; then
            log_error "Required file not found: $file"
            return 1
        fi
    done
}

# ------------------------------------------------ #
#             Installing Dependencies
# ------------------------------------------------ #
install_dependencies() {
  log_info "Installing dependencies..."
  # update apt
  sudo apt update
  # install curl
  if ! command -v curl &>/dev/null; then
    log_info "Installing curl..."
    sudo apt install curl -y
  fi
  # install docker
  if ! command -v docker &>/dev/null; then
    log_info "Installing docker..."
    curl -fsSL https://get.docker.com | sudo sh
  fi
  # install k3d
  if ! command -v k3d &>/dev/null; then
    echo "Installing k3d..."
    curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
  fi
  # install kubectl
  if ! command -v kubectl &>/dev/null; then
    echo "Installing kubectl..."
    curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
    sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
    rm -f kubectl
  fi
  # install helm
  if ! command -v helm &> /dev/null; then
    echo "Installing helm..."
    curl -fsSL -o get_helm.sh https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3
    chmod 700 get_helm.sh
    ./get_helm.sh
    sleep 3
    rm -f get_helm.sh
  fi
  log_info "All dependencies are installed."
}

# ------------------------------------------------ #
#            Setup Cluster & namespaces
# ------------------------------------------------ #
setup_cluster() {
  if k3d cluster list | grep -q "${CLUSTER_NAME}"; then
    log_error "Cluster ${CLUSTER_NAME} already exists. Skipping creation."
    return 1
  fi
  log_info "Creating k3d cluster: ${CLUSTER_NAME}..."
  k3d cluster create ${CLUSTER_NAME} \
    --agents 3 \
    --port "8888:8888@loadbalancer" \
    --port "80:80@loadbalancer" \
    --port "443:443@loadbalancer" \
    --wait
  log_info "Cluster ${CLUSTER_NAME} created successfully."

  local -a namespaces=("argocd" "gitlab" "dev")
  for namespace in "${namespaces[@]}"; do
    if kubectl get namespace "${namespace}" &>/dev/null; then
      log_info "Namespace ${namespace} already exists"
    else
      kubectl create namespace "${namespace}" \
        --dry-run=client -o yaml | kubectl apply -f -
      kubectl wait --for=jsonpath='{.status.phase}'=Active namespace/"${namespace}" --timeout=60s
    fi
  done
  log_info "All namespaces are created."
}

# ------------------------------------------------ #
#               ADDING HELM REPOS
# ------------------------------------------------ #
add_helm_repos() {
  log_info "Adding Helm repositories..."
  helm repo add gitlab "${GITLAB_HELM_REPO}" 2>/dev/null || true
  helm repo add argo "${ARGOCD_HELM_REPO}" 2>/dev/null || true
  helm repo update

  log_info "Helm repositories added and updated."
}


# ------------------------------------------------ #
#               GITLAB INSTALLATION
# ------------------------------------------------ #
install_gitlab() {
  log_info "Installing gitlab..."
  if ! helm install gitlab gitlab/gitlab \
    --namespace gitlab \
    --values "${GITLAB_VALUES}" \
    --timeout "${TIMEOUT_GITLAB}s" \
    --wait \
    --wait-for-jobs; then
    log_error "GitLab installation failed."
    return 1
  fi
  log_info "GitLab installation initiated."

  log_info "Waiting for GitLab webservice pod to be ready..."
  if ! kubectl wait \
    -n gitlab \
    -l app=webservice \
    --for=condition=Ready \
    pod \
    --timeout="${TIMEOUT_GITLAB}s"; then
    log_error "GitLab webservice pod did not become ready in time."
    return 1
  fi

  log_info "Waiting for GitLab health endpoint to become available..."
  local retries=0
  local max_retries=60
  while [[ $retries -lt $max_retries ]]; do
    if kubectl exec -n gitlab \
      deploy/gitlab-toolbox -- \
      gitlab-rails runner "puts 'GitLab is up'" &>/dev/null; then
      log_info "GitLab web interface is accessible."
      return 0
    fi
    sleep 5
    ((retries++))
  done

  log_error "GitLab did not become healthy in time."
  return 1
}

# ------------------------------------------------ #
#               ARGOCD INSTALLATION
# ------------------------------------------------ #
install_argocd() {
  log_info "Installing ArgoCD..."
  if ! helm install argocd argo/argo-cd \
    --namespace argocd \
    --timeout "${TIMEOUT_ARGOCD}s" \
    --wait \
    --wait-for-jobs; then
    log_error "ArgoCD installation failed."
    return 1
  fi
  log_info "ArgoCD installation completed."

  log_info "Waiting for argocd to be ready..."
  if ! kubectl wait deployment \
    -n argocd \
    -l app.kubernetes.io/instance=argocd \
    --for=condition=Available \
    --timeout="${TIMEOUT_ARGOCD}s" 2>&1; then
      log_error "ArgoCD deployments did not become available within the timeout period ${TIMEOUT_ARGOCD}s"
      return 1
  fi

  local retries=0
  local max_retries=30

  while [[ ${retries} -lt ${max_retries} ]]; do
    if kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server \
    -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null | grep -q "True"; then
      log_info "ArgoCD server pod is ready."
      if kubectl get endpoints -n argocd argocd-server \
        -o jsonpath='{.subsets[*].addresses[*].ip}' 2>/dev/null | grep -q "."; then
        log_info "ArgoCD API is responsive."
        return 0
      fi
    fi
    sleep 5
    ((retries++))
  done
  log_error "ArgoCD API health check failed after ${max_retries} retries"
  return 1
}

# ------------------------------------------------ #
#           SETUP GITLAB REPOSITORY
# ------------------------------------------------ #
get_gitlab_token() {
  local gitlab_token=$(kubectl exec -n gitlab deploy/gitlab-toolbox -- \
    gitlab-rails runner \
    "token = PersonalAccessToken.create!(
      user: User.find_by_username('$ROOT_USER'),
      name: 'automation-token',
      scopes: [:api, :read_repository, :write_repository],
      expires_at: 30.days.from_now);
      puts token.token" 2>/dev/null | tr -d '\r\n')
  if [[ -z "${gitlab_token}" ]]; then
    log_error "Unable to retrieve GitLab token."
    return 1
  fi
  GITLAB_TOKEN="${gitlab_token}"
  echo "${gitlab_token}"
}

check_repo_exists() {
  local -r token="$1"

  local response=$(curl --silent --write-out "\n%{http_code}" \
    --header "PRIVATE-TOKEN: ${token}" \
    "${GITLAB_URL}/api/v4/projects/${ROOT_USER}%2F${REPO_NAME}" 2>/dev/null)

  local http_code=$(echo "${response}" | tail -n1)
  if [[ "${http_code}" == "200" ]]; then
    return 0
  else
    return 1
  fi
}

setup_gitlab_repo() {
  log_info "Setting up GitLab repository..."
  local gitlab_token=$(get_gitlab_token)
  if check_repo_exists "${gitlab_token}"; then
    log_info "Repository '${REPO_NAME}' already exists."
    return 1
  fi

  local response=$(curl --silent --write-out "\n%{http_code}" \
    --request POST \
    --header "PRIVATE-TOKEN: ${gitlab_token}" \
    --data "name=${REPO_NAME}" \
    --data "visibility=public" \
    "${GITLAB_URL}/api/v4/projects")

  local http_code=$(echo "${response}" | tail -n1)
  if [[ "${http_code}" =~ ^(200|201)$ ]]; then
    log_info "Repository '${REPO_NAME}' created successfully."
  else
    log_error "Failed to create repository. HTTP code: ${http_code}"
    echo "${response}" | head -n-1 >&2
    return 1
  fi

  local remote_url="http://${ROOT_USER}:${gitlab_token}@${GITLAB_DOMAIN}/${ROOT_USER}/${REPO_NAME}.git"

  if [[ ! -d "${APP_PATH}" ]]; then
    log_error "Application path '${APP_PATH}' does not exist."
    return 1
  fi

  cd "${APP_PATH}" || return 1
  [[ -d .git ]] || git init --initial-branch=main
  git config user.name "${ROOT_USER}"
  git config user.email "${GITLAB_EMAIL}"
  git add .

  git commit -m "Initial commit"
  git remote add origin "${remote_url}"
  git push -u origin main --force
  log_info "Application pushed to GitLab repository successfully."
}

# ------------------------------------------------ #
#                ARGOCD CONFIGURATION
# ------------------------------------------------ #
configure_argocd() {
  log_info "Creating secret for GitLab repository access..."
  kubectl create secret generic gitlab-repo \
    -n argocd \
    --from-literal="url=${GITLAB_URL}/${ROOT_USER}/${REPO_NAME}.git" \
    --from-literal="username=${ROOT_USER}" \
    --from-literal="password=${GITLAB_TOKEN}" \
    --dry-run=client -o yaml | kubectl apply -f -

  kubectl label secret gitlab-repo \
    -n argocd \
    argocd.argoproj.io/secret-type=repository \
    --overwrite

  log_info "Applying ArgoCD application configuration..."
  if ! kubectl apply --dry-run=client -f "${APP_VALUES}" &>/dev/null; then
    log_error "Failed to apply ArgoCD application configuration."
    return 1
  fi
  kubectl apply -f "${APP_VALUES}" -n argocd
  log_info "ArgoCD application deployed"
}

main() {
  install_dependencies
  setup_cluster
  add_helm_repos
  check_files
  install_gitlab
  install_argocd
  setup_gitlab_repo
  configure_argocd

  pkill -f "kubectl port-forward.*argocd-server" || true
  sleep 2
  kubectl port-forward svc/argocd-server 8080:443 -n argocd --address 0.0.0.0 > /dev/null 2>&1 &
  local port_forward_pid=$!
  sleep 5
  if ! kill -0 "${port_forward_pid}" 2>/dev/null; then
    log_error "Port forwarding failed to start"
    return 1
  fi
  if ! curl -s http://localhost:8080 >/dev/null; then
    log_error "Failed to access ArgoCD UI via port forwarding"
    kill "${port_forward_pid}"
    return 1
  fi
  if ! curl -s http://${GITLAB_DOMAIN} >/dev/null; then
    log_error "Failed to access GitLab UI at ${GITLAB_URL}"
    kill "${port_forward_pid}"
    return 1
  fi

  pkill -f "kubectl port-forward.*gitlab-webservice-default" || true
  sleep 2
  kubectl port-forward svc/gitlab-webservice-default 8081:8181 -n gitlab --address 0.0.0.0 > /dev/null 2>&1 &
  local port_forward_pid2=$!
  sleep 5
  if ! kill -0 "${port_forward_pid2}" 2>/dev/null; then
    log_error "Gitlab Port forwarding failed to start"
    return 1
  fi
  if ! curl -s http://${GITLAB_DOMAIN} >/dev/null; then
    log_error "Failed to access GitLab UI at ${GITLAB_URL}"
    kill "${port_forward_pid2}"
    return 1
  fi

  local argocd_password=$(kubectl get secret argocd-initial-admin-secret \
    -n argocd \
    -o jsonpath="{.data.password}" 2>/dev/null | base64 --decode)
  local gitlab_password=$(kubectl get secret gitlab-gitlab-initial-root-password \
    -n gitlab \
    -o jsonpath="{.data.password}" 2>/dev/null | base64 --decode)
  local VM_IP=$(hostname -I | awk '{print $1}')
  echo ""
  log_info "ArgoCD setup is complete!"
  echo "----------------------------------------"
  echo -e "${GREEN}Access ArgoCD UI:${NC}    http://${VM_IP}:8080"
  echo -e "${GREEN}Username:${NC}            admin"
  echo -e "${GREEN}Password:${NC}            ${argocd_password}"
  echo ""
  echo -e "${YELLOW}to access gitlab add to /etc/hosts file:${NC}  ${VM_IP} gitlab.k3d.local"
  echo -e "${GREEN}Access GitLab UI:${NC}  http://${VM_IP}:8081"
  echo -e "${GREEN}Username:${NC}          ${ROOT_USER}"
  echo -e "${GREEN}Password:${NC}          ${gitlab_password}"
  echo ""
  echo -e "${GREEN}Access Application:${NC}  http://${VM_IP}:8888"
  echo "----------------------------------------"
  echo ""
}

main "$@"
