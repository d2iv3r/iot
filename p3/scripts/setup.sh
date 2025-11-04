#!/bin/bash

# update and install dependencies
# echo "Updating..."
# sudo apt update
# sudo apt install curl -y

# # install docker
# if command -v docker &> /dev/null
# then
#     echo "Docker is installed: $(docker --version)"
# else
#     echo "installing docker..."
#   curl -fsSL https://get.docker.com | sudo sh
# fi


# # install k3d
# if command -v k3d &> /dev/null
# then
#   echo "k3d is already installed: $(k3d --version)"
# else
#   echo "installing k3d"
#   curl -s https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash
# fi

# #  install kubectl
# if command -v kubectl &> /dev/null
# then
#   echo "kubectl is already installed."
# else
#   echo "Installing kubectl..."
#   curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
#   sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
# fi

# create a cluster
echo "creating cluster p3..."
k3d cluster create p3 --port "9000:8888@loadbalancer"

# create two namespaces
echo "creating namespaces..."
kubectl create namespace argocd
kubectl create namespace dev

# apply argocd in namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# wait for argocd server
echo "waiting for argocd server..."
kubectl wait --for=condition=available --timeout=240s -n argocd deploy/argocd-server

kubectl apply -f confs/application.yaml -n argocd
# kubectl apply -f confs/argocd-cm.yaml
kubectl rollout restart deployment argocd-repo-server -n argocd

kubectl port-forward svc/argocd-server 8080:80 -n argocd > /dev/null 2>&1 &
# get code
SECRET_KEY=$(kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath="{.data.password}" | base64 -d && echo)

echo "secret key = $SECRET_KEY"
