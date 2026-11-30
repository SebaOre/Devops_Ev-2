#!/usr/bin/env bash
# Despliega la aplicacion en el namespace con inyeccion de sidecars y aplica
# el enrutamiento de Istio.
set -euo pipefail

source "$(dirname "$0")/comun.sh"

requerir_comando kubectl
preparar_variables

renderizar "k8s/apps" "tmp/ep3/apps"

# El volumen EBS necesita el driver CSI. Si no esta, se usa almacenamiento
# efimero para que el pod no quede en Pending.
if kubectl get csidriver ebs.csi.aws.com >/dev/null 2>&1; then
  overlay="ebs"
  info "Driver EBS CSI detectado: se usa volumen persistente gp2."
else
  overlay="efimero"
  aviso "No hay driver EBS CSI: se usa emptyDir. Los datos se pierden al recrear el pod."
fi

info "Aplicando manifiestos (overlay: $overlay)..."
kubectl apply -k "$TMP_EP3/apps/overlays/$overlay"

info "Aplicando gateway, rutas y mTLS de Istio..."
kubectl apply -f "$RAIZ/k8s/istio/gateway.yaml"
kubectl apply -f "$RAIZ/k8s/istio/virtualservice.yaml"
kubectl apply -f "$RAIZ/k8s/istio/destinationrule.yaml"
kubectl apply -f "$RAIZ/k8s/istio/peerauthentication.yaml"

info "Esperando el despliegue..."
kubectl -n "$NAMESPACE" rollout status deployment/usuarios --timeout=300s
kubectl -n "$NAMESPACE" rollout status deployment/estadisticas --timeout=300s

info "Pods (cada uno debe mostrar 2/2 READY por el sidecar):"
kubectl -n "$NAMESPACE" get pods -o wide

info "Host publico de la aplicacion:"
host="$(esperar_balanceador istio-system istio-ingressgateway 60 || true)"
if [[ -n "$host" ]]; then
  echo "  http://$host/"
  echo "  http://$host/stats"
else
  aviso "El balanceador del ingress aun no tiene hostname. Revisa: kubectl -n istio-system get svc istio-ingressgateway"
fi
