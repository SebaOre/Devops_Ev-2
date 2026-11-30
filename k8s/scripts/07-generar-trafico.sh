#!/usr/bin/env bash
# Genera trafico sostenido para poblar el grafo de Kiali y las metricas.
# El generador corre dentro de la malla, por lo que el trafico es mTLS y
# aparece en Kiali como un nodo mas.
set -euo pipefail

source "$(dirname "$0")/comun.sh"

requerir_comando kubectl

info "Desplegando generador de trafico en el namespace $NAMESPACE..."
kubectl apply -f "$RAIZ/k8s/observability/loadgenerator.yaml"

kubectl -n "$NAMESPACE" rollout status deployment/generador-trafico --timeout=180s

info "Trafico activo. Verifica el grafo en Kiali y las metricas en CloudWatch."
info "Para retirarlo: kubectl -n $NAMESPACE delete deployment/generador-trafico"
