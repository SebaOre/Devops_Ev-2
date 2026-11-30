#!/usr/bin/env bash
# Construye y publica las dos imagenes en Amazon ECR.
# Las imagenes se compilan para linux/amd64 porque los nodos EKS no son ARM.
set -euo pipefail

source "$(dirname "$0")/comun.sh"

requerir_comando docker
preparar_variables

for servicio in usuarios estadisticas; do
  aws ecr describe-repositories --repository-names "devops-ep3/$servicio" --region "$AWS_REGION" >/dev/null 2>&1 \
    || aws ecr create-repository \
        --repository-name "devops-ep3/$servicio" \
        --region "$AWS_REGION" \
        --image-scanning-configuration scanOnPush=true \
        --image-tag-mutability MUTABLE >/dev/null
  info "Repositorio ECR listo: devops-ep3/$servicio"
done

info "Autenticando Docker contra ECR..."
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$ECR_REGISTRY"

for servicio in usuarios estadisticas; do
  origen="$RAIZ/backend"
  [[ "$servicio" == "estadisticas" ]] && origen="$RAIZ/estadisticas"
  imagen="$ECR_REGISTRY/devops-ep3/$servicio:$IMAGE_TAG"
  info "Construyendo $imagen"
  docker build \
    --platform linux/amd64 \
    --build-arg VCS_REF="$(git -C "$RAIZ" rev-parse HEAD 2>/dev/null || echo local)" \
    --build-arg SOURCE_URL="https://github.com/SebaOre/Devops_Ev-2" \
    -t "$imagen" \
    -f "$origen/Dockerfile" \
    "$RAIZ"
  docker push "$imagen"
done

info "Imagenes publicadas con la etiqueta $IMAGE_TAG"
