#!/usr/bin/env bash
# Elimina todos los recursos de la EP3 y deja registro de la limpieza (IE6).
# Uso: k8s/scripts/99-limpiar.sh --si
set -euo pipefail

source "$(dirname "$0")/comun.sh"

if [[ "${1:-}" != "--si" ]]; then
  cat <<'TEXTO'
Este script elimina:
  - el namespace devops-ep3 (aplicacion y generador de trafico)
  - Istio, Kiali, Prometheus y el namespace istio-system
  - CloudWatch Container Insights y el dashboard
  - el cluster EKS y sus nodos
  - opcionalmente los repositorios ECR (--borrar-ecr)

Ejecuta: k8s/scripts/99-limpiar.sh --si
TEXTO
  exit 1
fi

mkdir -p "$RAIZ/docs/evidencias/EP3"
REGISTRO="$RAIZ/docs/evidencias/EP3/limpieza-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$REGISTRO") 2>&1

info "Registro de limpieza: $REGISTRO"

info "Retirando generador de trafico y aplicacion..."
kubectl -n "$NAMESPACE" delete deployment generador-trafico --ignore-not-found
kubectl delete namespace "$NAMESPACE" --ignore-not-found --wait=true --timeout=300s

info "Retirando CloudWatch Container Insights..."
kubectl delete namespace amazon-cloudwatch --ignore-not-found --wait=true --timeout=300s

info "Desinstalando Istio, Kiali y Prometheus..."
istioctl uninstall --purge -y || true
kubectl delete namespace istio-system --ignore-not-found --wait=true --timeout=300s

info "Eliminando dashboard de CloudWatch..."
aws cloudwatch delete-dashboards \
  --region "$AWS_REGION" \
  --dashboard-names "DevOps-EP3-${CLUSTER_NAME}" || true

if [[ "${2:-}" == "--borrar-ecr" || "${1:-}" == "--borrar-ecr" ]]; then
  info "Eliminando repositorios ECR..."
  for servicio in usuarios estadisticas; do
    aws ecr delete-repository \
      --region "$AWS_REGION" \
      --repository-name "devops-ep3/$servicio" \
      --force >/dev/null || true
  done
fi

info "Eliminando cluster EKS (puede tardar varios minutos)..."
if eksctl get cluster --name "$CLUSTER_NAME" --region "$AWS_REGION" >/dev/null 2>&1; then
  eksctl delete cluster --name "$CLUSTER_NAME" --region "$AWS_REGION" --wait
else
  aviso "El cluster $CLUSTER_NAME ya no existe."
fi

info "Verificando que no queden balanceadores activos..."
aws elbv2 describe-load-balancers --region "$AWS_REGION" \
  --query 'LoadBalancers[?contains(LoadBalancerName, `'"$CLUSTER_NAME"'`)].LoadBalancerName' \
  --output table || true

info "Verificando que no queden volumenes EBS disponibles..."
aws ec2 describe-volumes --region "$AWS_REGION" \
  --filters Name=status,Values=available \
  --query 'Volumes[].[VolumeId,Size,CreateTime]' \
  --output table || true

info "Verificando que no queden clusters EKS..."
aws eks list-clusters --region "$AWS_REGION" --query 'clusters' --output table

info "Limpieza finalizada. Revisa la consola de CloudWatch y EC2 para confirmar."
