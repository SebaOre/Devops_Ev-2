#!/usr/bin/env bash
# Crea el cluster EKS con el rol existente del Learner Lab y configura kubectl.
set -euo pipefail

source "$(dirname "$0")/comun.sh"

requerir_comando eksctl
requerir_comando kubectl
preparar_variables

info "Cuenta AWS: $AWS_ACCOUNT_ID"
info "Rol de cluster: $LAB_CLUSTER_ROLE_ARN"
info "Rol de nodos:   $LAB_NODE_ROLE_ARN"

if eksctl get cluster --name "$CLUSTER_NAME" --region "$AWS_REGION" >/dev/null 2>&1; then
  aviso "El cluster $CLUSTER_NAME ya existe. Se omite la creacion."
else
  renderizar "k8s/cluster" "tmp/ep3/cluster"
  info "Creando cluster $CLUSTER_NAME en $AWS_REGION (10-20 minutos)..."
  eksctl create cluster -f "$TMP_EP3/cluster/eksctl-cluster.yaml"
fi

info "Actualizando kubeconfig..."
aws eks update-kubeconfig --name "$CLUSTER_NAME" --region "$AWS_REGION"

info "Nodos del cluster:"
kubectl get nodes -o wide
