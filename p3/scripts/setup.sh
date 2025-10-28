#!/bin/bash

# intstall docker

# install k3d

# create a cluster

k3d cluster create p3 --port "8080:80@loadbalancer"

# create two namespaces
kubectl create namespace argocd
kubectl create namespace dev

# apply argocd in namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

# wait for argocd server
kubectl wait --for=condition=available --timeout=180s -n argocd deploy/argocd-server

kubectl port-forward svc/argocd-server 8080:80 -n argocd > ../port-forward.log 2>&1 &

# get code
kubectl -n argocd get secret argocd-initial-admin-secret \
  -o jsonpath="{.data.password}" | base64 -d && echo

kubectl apply -f confs/applications.yaml -n argocd
