#!/usr/bin/env bash
# Instala eksctl e istioctl en ~/.local/bin y comprueba kubectl, aws y docker.
# Funciona en Linux, macOS y Git Bash de Windows.
set -euo pipefail

source "$(dirname "$0")/comun.sh"

BIN="${EP3_BIN_DIR:-$HOME/.local/bin}"
EKSCTL_VERSION="${EKSCTL_VERSION:-0.232.0}"
mkdir -p "$BIN"

sistema="$(uname -s)"
arquitectura="$(uname -m)"
case "$arquitectura" in
  x86_64|amd64) arq="amd64" ;;
  arm64|aarch64) arq="arm64" ;;
  *) echo "Arquitectura no soportada: $arquitectura" >&2; exit 1 ;;
esac

descomprimir() {
  local archivo="$1"
  local destino="$2"
  local python_bin=python3
  if ! python3 -c "import sys" >/dev/null 2>&1; then
    python_bin=python
  fi
  "$python_bin" - "$archivo" "$destino" <<'PY'
import sys
import zipfile
with zipfile.ZipFile(sys.argv[1]) as paquete:
    paquete.extractall(sys.argv[2])
PY
}

instalar_eksctl() {
  if command -v eksctl >/dev/null 2>&1; then
    echo "eksctl ya instalado: $(eksctl version)"
    return
  fi
  echo "Descargando eksctl..."
  case "$sistema" in
    MINGW*|MSYS*|CYGWIN*)
      url="https://github.com/eksctl-io/eksctl/releases/download/v${EKSCTL_VERSION}/eksctl_Windows_${arq}.zip"
      archivo="$(mktemp --suffix=.zip)"
      curl -fsSL "$url" -o "$archivo"
      descomprimir "$archivo" "$BIN"
      ;;
    Darwin)
      url="https://github.com/eksctl-io/eksctl/releases/download/v${EKSCTL_VERSION}/eksctl_Darwin_${arq}.tar.gz"
      curl -fsSL "$url" | tar -xz -C "$BIN" eksctl
      ;;
    *)
      url="https://github.com/eksctl-io/eksctl/releases/download/v${EKSCTL_VERSION}/eksctl_Linux_${arq}.tar.gz"
      curl -fsSL "$url" | tar -xz -C "$BIN" eksctl
      ;;
  esac
  chmod +x "$BIN/eksctl" 2>/dev/null || true
}

instalar_istioctl() {
  local version="${ISTIO_VERSION:-1.32.0}"
  if command -v istioctl >/dev/null 2>&1; then
    echo "istioctl ya instalado: $(istioctl version --remote=false 2>/dev/null | head -n 1)"
    return
  fi
  echo "Descargando istioctl ${version}..."
  local base="https://github.com/istio/istio/releases/download/${version}"
  case "$sistema" in
    MINGW*|MSYS*|CYGWIN*)
      curl -fsSL "${base}/istioctl-${version}-win.zip" -o "$BIN/istioctl.zip"
      descomprimir "$BIN/istioctl.zip" "$BIN"
      rm -f "$BIN/istioctl.zip"
      ;;
    Darwin)
      curl -fsSL "${base}/istioctl-${version}-osx.tar.gz" | tar -xz -C "$BIN"
      ;;
    *)
      curl -fsSL "${base}/istioctl-${version}-linux-${arq}.tar.gz" | tar -xz -C "$BIN"
      ;;
  esac
  chmod +x "$BIN/istioctl" 2>/dev/null || true
}

instalar_eksctl
instalar_istioctl

echo
echo "Comprobacion de herramientas:"
for comando in aws kubectl docker eksctl istioctl; do
  if command -v "$comando" >/dev/null 2>&1; then
    printf '  OK   %-10s %s\n' "$comando" "$(command -v "$comando")"
  else
    printf '  FALTA %-10s\n' "$comando"
  fi
done

echo
echo "Si un comando aparece como FALTA y se instalo en $BIN, agrega esa ruta al PATH:"
echo "  export PATH=\"$BIN:\$PATH\""
