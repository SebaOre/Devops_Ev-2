"""Recolecta evidencia verificable de la EP3 en un archivo JSON y texto.

Uso:
    python k8s/scripts/verificar_entrega.py

Devuelve codigo 1 si faltan aplicaciones, nodos Ready, pods 2/2, hosts publicos
o recursos de CloudWatch. Guarda tambien los estados incompletos como diagnostico.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
SALIDA = RAIZ / "docs" / "evidencias" / "EP3"


def ejecutar(*comando: str) -> str | None:
    try:
        resultado = subprocess.run(
            comando,
            capture_output=True,
            text=True,
            timeout=120,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    if resultado.returncode != 0:
        return None
    return resultado.stdout.strip()


def ejecutar_json(*comando: str) -> dict | list | None:
    salida = ejecutar(*comando)
    if not salida:
        return None
    try:
        return json.loads(salida)
    except json.JSONDecodeError:
        return None


def pods_por_estado(namespace: str) -> tuple[list[dict], bool]:
    datos = ejecutar_json("kubectl", "-n", namespace, "get", "pods", "-o", "json")
    if not isinstance(datos, dict):
        return [], False

    pods = []
    items = datos.get("items", [])
    aplicaciones = {item.get("metadata", {}).get("labels", {}).get("app") for item in items}
    completos = {"usuarios", "estadisticas"}.issubset(aplicaciones)
    for item in items:
        nombre = item.get("metadata", {}).get("name", "?")
        estado = item.get("status", {}).get("phase", "?")
        contenedores = list(item.get("status", {}).get("containerStatuses") or [])
        # Los sidecars nativos de Kubernetes aparecen como initContainers con
        # restartPolicy Always, y tambien cuentan en la columna READY de kubectl.
        sidecars_nativos = {
            c.get("name") for c in item.get("spec", {}).get("initContainers", [])
            if c.get("restartPolicy") == "Always"
        }
        contenedores.extend(
            c for c in item.get("status", {}).get("initContainerStatuses", [])
            if c.get("name") in sidecars_nativos
        )
        listos = sum(1 for c in contenedores if c.get("ready"))
        total = len(contenedores)
        reinicios = sum(int(c.get("restartCount", 0)) for c in contenedores)
        sidecar = any(c.get("name") == "istio-proxy" for c in contenedores)
        eliminandose = item.get("metadata", {}).get("deletionTimestamp")
        if listos != total or total != 2 or estado != "Running" or not sidecar or eliminandose:
            completos = False
        pods.append(
            {
                "pod": nombre,
                "estado": estado,
                "listos": f"{listos}/{total}",
                "reinicios": reinicios,
            }
        )
    return pods, completos


def main() -> int:
    region = os.environ.get("AWS_REGION", "us-east-1")
    cluster = os.environ.get("CLUSTER_NAME", "devops-ep3")
    namespace = os.environ.get("NAMESPACE", "devops-ep3")

    pods, pods_completos = pods_por_estado(namespace)
    nodos = ejecutar_json("kubectl", "get", "nodes", "-o", "json")
    version = ejecutar("kubectl", "version", "-o", "json")
    kiali = ejecutar(
        "kubectl", "-n", "istio-system", "get", "svc", "kiali",
        "-o", "jsonpath={.status.loadBalancer.ingress[0].hostname}",
    )
    ingress = ejecutar(
        "kubectl", "-n", "istio-system", "get", "svc", "istio-ingressgateway",
        "-o", "jsonpath={.status.loadBalancer.ingress[0].hostname}",
    )
    grupos = ejecutar_json(
        "aws", "logs", "describe-log-groups",
        "--log-group-name-prefix", f"/aws/containerinsights/{cluster}",
        "--query", "logGroups[].logGroupName",
        "--output", "json",
        "--region", region,
    )
    paneles = ejecutar_json(
        "aws", "cloudwatch", "list-dashboards",
        "--dashboard-name-prefix", "DevOps-EP3",
        "--query", "DashboardEntries[].DashboardName",
        "--output", "json",
        "--region", region,
    )
    cuenta = ejecutar("aws", "sts", "get-caller-identity", "--query", "Account", "--output", "text")

    resumen_nodos = []
    if isinstance(nodos, dict):
        for item in nodos.get("items", []):
            condiciones = {
                c.get("type"): c.get("status")
                for c in item.get("status", {}).get("conditions", [])
            }
            resumen_nodos.append(
                {
                    "nodo": item.get("metadata", {}).get("name", "?"),
                    "estado": condiciones.get("Ready", "?"),
                    "version": item.get("status", {}).get("nodeInfo", {}).get("kubeletVersion", "?"),
                }
            )

    nodos_completos = len(resumen_nodos) >= 2 and all(n["estado"] == "True" for n in resumen_nodos)
    grupos_requeridos = {
        f"/aws/containerinsights/{cluster}/application",
        f"/aws/containerinsights/{cluster}/performance",
    }
    cloudwatch_presente = grupos_requeridos.issubset(grupos or []) and (
        f"DevOps-EP3-{cluster}" in (paneles or [])
    )
    entrega_completa = bool(
        pods_completos and nodos_completos and version and kiali and ingress and cloudwatch_presente
    )
    evidencia = {
        "fecha": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "cuenta_aws": cuenta,
        "region": region,
        "cluster": cluster,
        "namespace": namespace,
        "kubectl": version,
        "nodos": resumen_nodos,
        "pods": pods,
        "pods_completos_2_2": pods_completos,
        "nodos_completos": nodos_completos,
        "cloudwatch_recursos_presentes": cloudwatch_presente,
        "verificacion_basica_completa": entrega_completa,
        "alcance": "Estado de recursos; las pruebas HTTP, grafo, metricas y logs reales requieren evidencia adicional.",
        "kiali_url": f"http://{kiali}/kiali/" if kiali else None,
        "aplicacion_url": f"http://{ingress}/" if ingress else None,
        "log_groups_cloudwatch": grupos or [],
        "dashboards_cloudwatch": paneles or [],
    }

    SALIDA.mkdir(parents=True, exist_ok=True)
    marca = datetime.now().strftime("%Y%m%d-%H%M%S")
    destino = SALIDA / f"verificacion-{marca}.json"
    destino.write_text(json.dumps(evidencia, indent=2, ensure_ascii=False), encoding="utf-8")

    print(f"Evidencia guardada en: {destino}")
    print(f"  Nodos Ready:      {sum(1 for n in resumen_nodos if n['estado'] == 'True')}/{len(resumen_nodos)}")
    print(f"  Pods 2/2:         {'si' if pods_completos else 'NO'}")
    print(f"  Kiali:            {evidencia['kiali_url'] or 'sin hostname'}")
    print(f"  Aplicacion:       {evidencia['aplicacion_url'] or 'sin hostname'}")
    print(f"  Log groups:       {len(evidencia['log_groups_cloudwatch'])}")
    print(f"  Dashboards:       {len(evidencia['dashboards_cloudwatch'])}")

    return 0 if entrega_completa else 1


if __name__ == "__main__":
    sys.exit(main())
