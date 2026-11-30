#!/usr/bin/env bash
# Genera la evidencia de la entrega (IE1 a IE4) en docs/evidencias/EP3.
set -euo pipefail

source "$(dirname "$0")/comun.sh"

requerir_comando kubectl
[[ -n "$PYTHON" ]] || fallar "Falta Python 3.11 o posterior."

info "Recolectando evidencia del cluster $CLUSTER_NAME..."
"$PYTHON" "$RAIZ/k8s/scripts/verificar_entrega.py"
