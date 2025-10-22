#!/bin/bash

echo "Installing k3s server..."

curl -sfL https://get.k3s.io | \
INSTALL_K3S_EXEC="--node-ip=192.168.56.110 --advertise-address=192.168.56.110 --tls-san=192.168.56.110" sh -

sleep 10

mkdir -p /vagrant/shared

cp /var/lib/rancher/k3s/server/node-token /vagrant/shared/node-token