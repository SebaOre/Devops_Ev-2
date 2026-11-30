#!/usr/bin/env bash
# Instala Kiali y Prometheus (addons de Istio), expone Kiali por LoadBalancer
# y habilita CloudWatch Container Insights con su dashboard.
set -euo pipefail

source "$(dirname "$0")/comun.sh"

requerir_comando kubectl
requerir_comando aws
preparar_variables

ADDONS="https://raw.githubusercontent.com/istio/istio/${ISTIO_VERSION}/samples/addons"

info "Instalando Prometheus..."
kubectl apply -f "${ADDONS}/prometheus.yaml"

info "Instalando Kiali..."
kubectl apply -f "${ADDONS}/kiali.yaml"

kubectl -n istio-system rollout status deployment/prometheus --timeout=300s
kubectl -n istio-system rollout status deployment/kiali --timeout=300s

info "Exponiendo Kiali con un Service LoadBalancer (IE3)..."
kubectl -n istio-system patch service kiali \
  --type merge \
  -p '{"spec":{"type":"LoadBalancer","ports":[{"name":"http","port":80,"protocol":"TCP","targetPort":20001}]}}'

info "Instalando CloudWatch Container Insights (IE4)..."
ClusterName="$CLUSTER_NAME"
Region="$AWS_REGION"
FluentBitHttpPort='2020'
FluentBitReadFromHead='Off'
[[ ${FluentBitReadFromHead} = 'On' ]] && FluentBitReadFromTail='Off' || FluentBitReadFromTail='On'
[[ -z ${FluentBitHttpPort} ]] && FluentBitHttpServer='Off' || FluentBitHttpServer='On'

curl -fsSL \
  https://raw.githubusercontent.com/aws-samples/amazon-cloudwatch-container-insights/latest/k8s-deployment-manifest-templates/deployment-mode/daemonset/container-insights-monitoring/quickstart/cwagent-fluent-bit-quickstart.yaml \
  | sed "s/{{cluster_name}}/${ClusterName}/;s/{{region_name}}/${Region}/;s/{{http_server_toggle}}/\"${FluentBitHttpServer}\"/;s/{{http_server_port}}/\"${FluentBitHttpPort}\"/;s/{{read_from_head}}/\"${FluentBitReadFromHead}\"/;s/{{read_from_tail}}/\"${FluentBitReadFromTail}\"/" \
  | kubectl apply -f -

kubectl -n amazon-cloudwatch rollout status daemonset/cloudwatch-agent --timeout=300s
kubectl -n amazon-cloudwatch rollout status daemonset/fluent-bit --timeout=300s

info "Creando dashboard de CloudWatch..."
renderizar "k8s/observability/cloudwatch" "tmp/ep3/cloudwatch"
aws cloudwatch put-dashboard \
  --region "$AWS_REGION" \
  --dashboard-name "DevOps-EP3-${CLUSTER_NAME}" \
  --dashboard-body "$(cat "$TMP_EP3/cloudwatch/dashboard.json")" >/dev/null
echo "  Dashboard: https://${AWS_REGION}.console.aws.amazon.com/cloudwatch/home?region=${AWS_REGION}#dashboards:name=DevOps-EP3-${CLUSTER_NAME}"

info "Esperando el hostname de Kiali..."
host="$(esperar_balanceador istio-system kiali 60 || true)"
if [[ -n "$host" ]]; then
  echo "  Kiali: http://$host/kiali/"
else
  aviso "Kiali aun no tiene hostname. Revisa: kubectl -n istio-system get svc kiali"
fi

cat <<'TEXTO'

Si Kiali pide iniciar sesion, genera un token temporal:
  kubectl -n istio-system create token kiali

TEXTO
