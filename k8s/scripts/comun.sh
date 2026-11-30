#!/usr/bin/env bash
# Funciones y variables compartidas por los scripts de la EP3.
# Se carga con: source "$(dirname "$0")/comun.sh"

set -euo pipefail

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export RAIZ

if [[ -f "$RAIZ/k8s/ep3.env" ]]; then
  # shellcheck disable=SC1091
  source "$RAIZ/k8s/ep3.env"
fi

export AWS_REGION="${AWS_REGION:-us-east-1}"
export CLUSTER_NAME="${CLUSTER_NAME:-devops-ep3}"
export NAMESPACE="${NAMESPACE:-devops-ep3}"
export EKS_VERSION="${EKS_VERSION:-1.36}"
export ISTIO_VERSION="${ISTIO_VERSION:-1.32.0}"
export EKSCTL_VERSION="${EKSCTL_VERSION:-0.232.0}"
export IMAGE_TAG="${IMAGE_TAG:-$(git -C "$RAIZ" rev-parse --short HEAD 2>/dev/null || echo latest)}"
export TMP_EP3="$RAIZ/tmp/ep3"

if command -v python3 >/dev/null 2>&1 && python3 -c "import sys" >/dev/null 2>&1; then
  export PYTHON=python3
else
  export PYTHON=python
fi

info() { printf '\n[EP3] %s\n' "$*"; }
aviso() { printf '\n[EP3][AVISO] %s\n' "$*" >&2; }
fallar() { printf '\n[EP3][ERROR] %s\n' "$*" >&2; exit 1; }

requerir_comando() {
  local comando="$1"
  command -v "$comando" >/dev/null 2>&1 \
    || fallar "Falta el comando '$comando'. Ejecuta k8s/scripts/01-instalar-herramientas.sh o instalalo manualmente."
}

cuenta_aws() {
  aws sts get-caller-identity --query Account --output text 2>/dev/null \
    || fallar "Las credenciales de AWS no son validas. Inicia el Learner Lab y actualiza las credenciales."
}

detectar_rol() {
  local patron="$1"
  local arn
  # Intento exacto primero (roles preexistentes con nombre fijo).
  arn="$(aws iam get-role --role-name "$patron" --query 'Role.Arn' --output text 2>/dev/null || true)"
  if [[ -n "$arn" && "$arn" != "None" ]]; then
    printf '%s' "$arn"
    return 0
  fi
  # Busqueda por coincidencia parcial: el Learner Lab crea roles con prefijos
  # y sufijos variables (por ejemplo ...-LabEksClusterRole-...).
  arn="$(aws iam list-roles \
    --query "Roles[?contains(RoleName, '${patron}')].Arn" \
    --output text 2>/dev/null | tr '\t' '\n' | head -n 1)"
  if [[ -n "$arn" && "$arn" != "None" ]]; then
    printf '%s' "$arn"
    return 0
  fi
  return 1
}

preparar_variables() {
  requerir_comando aws
  export AWS_ACCOUNT_ID="${AWS_ACCOUNT_ID:-$(cuenta_aws)}"
  export ECR_REGISTRY="${ECR_REGISTRY:-${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com}"
  export LAB_CLUSTER_ROLE_ARN="${LAB_CLUSTER_ROLE_ARN:-$(detectar_rol LabEksClusterRole)}"
  if [[ -z "$LAB_CLUSTER_ROLE_ARN" ]]; then
    export LAB_CLUSTER_ROLE_ARN="${LAB_CLUSTER_ROLE_ARN:-$(detectar_rol LabRole)}"
  fi
  export LAB_NODE_ROLE_ARN="${LAB_NODE_ROLE_ARN:-$(detectar_rol LabEksNodeRole)}"
  if [[ -z "$LAB_NODE_ROLE_ARN" ]]; then
    export LAB_NODE_ROLE_ARN="${LAB_NODE_ROLE_ARN:-$(detectar_rol LabRole)}"
  fi

  [[ -n "$LAB_CLUSTER_ROLE_ARN" ]] \
    || fallar "No se encontro un rol de cluster del Learner Lab."
  [[ -n "$LAB_NODE_ROLE_ARN" ]] \
    || fallar "No se encontro un rol de nodos del Learner Lab."
}

renderizar() {
  local origen="$1"
  local destino="$2"
  "$PYTHON" "$RAIZ/k8s/scripts/render.py" "$RAIZ/$origen" "$RAIZ/$destino"
}

host_balanceador() {
  local namespace="$1"
  local servicio="$2"
  kubectl -n "$namespace" get service "$servicio" \
    -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || true
}

esperar_balanceador() {
  local namespace="$1"
  local servicio="$2"
  local intentos="${3:-60}"
  local host=""
  local i
  for ((i = 1; i <= intentos; i++)); do
    host="$(host_balanceador "$namespace" "$servicio")"
    if [[ -n "$host" ]]; then
      printf '%s' "$host"
      return 0
    fi
    sleep 10
  done
  return 1
}
