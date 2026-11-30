#!/usr/bin/env bash
# Ejecuta la secuencia completa de despliegue de la EP3.
# Requiere credenciales vigentes del Learner Lab y las herramientas instaladas.
set -euo pipefail

DIRECTORIO="$(cd "$(dirname "$0")" && pwd)"

"$DIRECTORIO/01-instalar-herramientas.sh"
"$DIRECTORIO/02-crear-cluster.sh"
"$DIRECTORIO/03-publicar-imagenes.sh"
"$DIRECTORIO/04-instalar-istio.sh"
"$DIRECTORIO/05-desplegar-aplicacion.sh"
"$DIRECTORIO/06-instalar-observabilidad.sh"
"$DIRECTORIO/07-generar-trafico.sh"
"$DIRECTORIO/08-verificar-entrega.sh"
