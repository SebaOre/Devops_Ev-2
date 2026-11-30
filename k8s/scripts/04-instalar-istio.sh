#!/usr/bin/env bash
# Instala Istio con el perfil demo, que incluye istiod y los gateways de
# entrada y salida. El namespace de trabajo ya trae istio-injection=enabled.
set -euo pipefail

source "$(dirname "$0")/comun.sh"

requerir_comando kubectl
requerir_comando istioctl

info "Version de Istio: $ISTIO_VERSION"
version_instalada="$(istioctl version --remote=false | sed -E 's/^client version:[[:space:]]*//;s/\r$//')"
[[ "$version_instalada" == "$ISTIO_VERSION" ]] \
  || fallar "istioctl $version_instalada no coincide con ISTIO_VERSION=$ISTIO_VERSION."
istioctl x precheck
istioctl install \
  --set profile=demo \
  --set meshConfig.accessLogFile=/dev/stdout \
  --set meshConfig.enableTracing=false \
  -y

info "Esperando a istiod..."
kubectl -n istio-system rollout status deployment/istiod --timeout=300s

info "Esperando al ingress gateway..."
kubectl -n istio-system rollout status deployment/istio-ingressgateway --timeout=300s

info "Componentes de Istio:"
kubectl -n istio-system get pods
