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
