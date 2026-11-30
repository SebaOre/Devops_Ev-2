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

info "Esperando a que el plano de control este ACTIVE..."
aws eks wait cluster-active --name "$CLUSTER_NAME" --region "$AWS_REGION"

info "Actualizando kubeconfig..."
aws eks update-kubeconfig --name "$CLUSTER_NAME" --region "$AWS_REGION"

for addon in vpc-cni kube-proxy coredns metrics-server; do
  if ! aws eks describe-addon --cluster-name "$CLUSTER_NAME" \
    --addon-name "$addon" --region "$AWS_REGION" >/dev/null 2>&1; then
    info "Instalando addon administrado: $addon"
    aws eks create-addon --cluster-name "$CLUSTER_NAME" --addon-name "$addon" \
      --resolve-conflicts OVERWRITE --region "$AWS_REGION" >/dev/null
  fi
done

if ! aws eks describe-nodegroup --cluster-name "$CLUSTER_NAME" \
  --nodegroup-name workers --region "$AWS_REGION" >/dev/null 2>&1; then
  renderizar "k8s/cluster" "tmp/ep3/cluster"
  info "Creando grupo workers en el cluster existente..."
  eksctl create nodegroup -f "$TMP_EP3/cluster/eksctl-cluster.yaml"
fi
aws eks wait nodegroup-active --cluster-name "$CLUSTER_NAME" \
  --nodegroup-name workers --region "$AWS_REGION"
for addon in vpc-cni kube-proxy coredns metrics-server; do
  # EKS puede conservar DEGRADED unos minutos despues de arrancar los nodos.
  # El waiter de AWS lo considera terminal; aqui se espera la reconciliacion.
  estado=""
  for ((intento = 1; intento <= 40; intento++)); do
    estado="$(aws eks describe-addon --cluster-name "$CLUSTER_NAME" \
      --addon-name "$addon" --region "$AWS_REGION" --query addon.status --output text)"
    [[ "$estado" == "ACTIVE" ]] && break
    case "$estado" in
      CREATING|UPDATING|DEGRADED) info "Addon $addon: $estado; esperando..." ;;
      *) fallar "Addon $addon en estado inesperado: $estado" ;;
    esac
    sleep 15
  done
  [[ "$estado" == "ACTIVE" ]] || fallar "El addon $addon no alcanzo ACTIVE en el plazo esperado."
done

info "Nodos del cluster:"
kubectl get nodes -o wide
