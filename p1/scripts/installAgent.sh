#!/bin/bash

echo "Installing k3s agent..."

while [ ! -f /vagrant/shared/node-token ]; do
    echo "Waiting for server token..."
    sleep 3
done

K3S_URL="https://192.168.56.110:6443"
K3S_TOKEN=$(cat /vagrant/shared/node-token)

curl -sfL https://get.k3s.io | K3S_URL=$K3S_URL K3S_TOKEN=$K3S_TOKEN sh -
