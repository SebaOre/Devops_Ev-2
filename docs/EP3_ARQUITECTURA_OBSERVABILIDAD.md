# EP3 - Arquitectura de observabilidad

Este documento responde al indicador **IE5**: describe la arquitectura implementada,
que muestra cada herramienta y como se complementan la malla de servicios y la
observabilidad de infraestructura.

La guia operativa, con los comandos y la evidencia esperada, esta en
[EP3_GUIA_DESPLIEGUE.md](EP3_GUIA_DESPLIEGUE.md).

## 1. Vista general

```mermaid
flowchart LR
    U[Navegador o cliente] -->|HTTP :80| GW[Istio Ingress Gateway]
    GW --> VS[VirtualService devops-ep3]

    VS -->|/| U1[usuarios v1]
    VS -->|/stats| E1[estadisticas v1]

    subgraph Malla[Namespace devops-ep3 con mTLS estricto]
        U1 --- S1[Sidecar Envoy]
        E1 --- S2[Sidecar Envoy]
        E1 -->|HTTP interno| U1
        LG[Generador de trafico] --- S3[Sidecar Envoy]
        S3 --> U1
        S3 --> E1
    end

    S1 & S2 & S3 -->|metricas HTTP| PROM[Prometheus]
    PROM --> KIA[Kiali]
    ISTIOD[istiod] -->|configuracion xDS| S1
    ISTIOD --> KIA

    NODOS[Nodos EKS y pods] -->|metricas y logs| CW[CloudWatch Agent y Fluent Bit]
    CW --> CWI[CloudWatch Container Insights]
    CWI --> DASH[Dashboard DevOps-EP3]
```

La malla responde **que pasa entre servicios**. CloudWatch responde **que pasa en
la infraestructura que sostiene esos servicios**.

## 2. Componentes desplegados

| Componente | Version o imagen | Namespace | Funcion |
| --- | --- | --- | --- |
| Cluster EKS | Kubernetes 1.36 | - | Orquestacion de los microservicios y de la malla. |
| Nodos administrados | 2 instancias `t3.medium` | - | Capacidad de computo, en subredes publicas sin NAT Gateway. |
| istiod | Perfil `demo` de Istio 1.32.0 | `istio-system` | Plano de control: entrega configuracion a los sidecars. |
| Ingress gateway | `istio-ingressgateway` | `istio-system` | Punto de entrada publico con `Service` tipo LoadBalancer. |
| Sidecars Envoy | Inyectados por el namespace | `devops-ep3` | Proxy de cada pod: aplica rutas, mTLS, reintentos y genera metricas. |
| Prometheus | Addon de Istio | `istio-system` | Almacena las metricas de la malla. |
| Kiali | Addon de Istio, `Service` LoadBalancer | `istio-system` | Grafo de la malla, salud, latencias y errores. |
| CloudWatch Agent | DaemonSet de Container Insights | `amazon-cloudwatch` | Recolecta CPU, memoria y red de nodos y pods. |
| Fluent Bit | DaemonSet de Container Insights | `amazon-cloudwatch` | Envia los logs de contenedores a CloudWatch Logs. |

## 3. Malla frente a infraestructura

| Pregunta | Kiali + Prometheus | CloudWatch Container Insights |
| --- | --- | --- |
| Alcance | Trafico entre servicios y sidecars. | Nodos, pods y contenedores. |
| Metricas principales | Solicitudes por segundo, tasa de error HTTP, latencia p50/p95/p99, rutas y destinos. | CPU, memoria, red, reinicios y estado de los pods. |
| Unidad de analisis | Servicio, version y ruta HTTP. | Instancia, pod y contenedor. |
| Logs | No es su funcion principal. | Logs de aplicacion y del sistema en CloudWatch Logs. |
| Retencion | La del Prometheus del cluster. | La configurada en CloudWatch Logs. |
| Uso tipico | Detectar un endpoint lento, un 5xx o una ruta mal enrutada. | Detectar un nodo saturado, un pod reiniciando o falta de memoria. |

La diferencia clave: si el grafo de Kiali muestra latencia alta en `/stats`, hay
que mirar CloudWatch para saber si el pod de `estadisticas` esta limitado por CPU
o memoria. Si no hay presion global de recursos y Kiali registra errores 5xx,
corresponde revisar rutas, dependencias y logs antes de atribuir el fallo a
capacidad. La CPU por si sola no permite descartar todas las causas posibles.

## 4. Flujo de una peticion

1. El cliente llega al `Service` LoadBalancer del ingress gateway.
2. El gateway aplica el `Gateway` y consulta el `VirtualService` del namespace.
3. `/stats` se enruta a `estadisticas:8001`; el resto se enruta a `usuarios:8000`.
4. El sidecar de destino aplica mTLS estricto y las politicas del `DestinationRule`
   (pool de conexiones, eyeccion de instancias con errores).
5. `estadisticas` consulta `usuarios` por HTTP interno, tambien a traves de la malla.
6. Envoy reporta metricas a Prometheus; Kiali las presenta como grafo y tablas.
7. En paralelo, CloudWatch Agent y Fluent Bit envian metricas y logs del nodo y de
   los contenedores a CloudWatch.

## 5. Configuracion aplicada

| Archivo | Recurso | Efecto |
| --- | --- | --- |
| `k8s/cluster/eksctl-cluster.yaml` | ClusterConfig | Cluster EKS reproducible con roles existentes del Learner Lab. |
| `k8s/apps/base/namespace.yaml` | Namespace | Activa `istio-injection=enabled`. |
| `k8s/apps/base/usuarios/deployment.yaml` | Deployment | Microservicio de usuarios con sidecar, probes y limites. |
| `k8s/apps/base/estadisticas/deployment.yaml` | Deployment | Dos replicas del servicio de estadisticas. |
| `k8s/apps/base/*/service.yaml` | Service | Descubrimiento interno por nombre de servicio. |
| `k8s/apps/overlays/ebs` | Kustomize | Volumen EBS gp2 para SQLite. |
| `k8s/apps/overlays/efimero` | Kustomize | Alternativa con `emptyDir` si no hay driver EBS CSI. |
| `k8s/istio/gateway.yaml` | Gateway | Entrada HTTP por el ingress gateway. |
| `k8s/istio/virtualservice.yaml` | VirtualService | Rutas `/` y `/stats` con timeouts y reintentos. |
| `k8s/istio/destinationrule.yaml` | DestinationRule | Pool de conexiones y eyeccion por errores 5xx. |
| `k8s/istio/peerauthentication.yaml` | PeerAuthentication | mTLS estricto en el namespace. |
| `k8s/istio/opcional-fallo.yaml` | VirtualService | Demostracion opcional de errores y latencia controlados. |
| `k8s/observability/loadgenerator.yaml` | Deployment | Trafico sostenido dentro de la malla. |
| `k8s/observability/cloudwatch/dashboard.json` | Dashboard | CPU, memoria, reinicios y logs en CloudWatch. |

Las razones de diseno de cada decision deben redactarse en la seccion de
justificacion del equipo (ver seccion 8).

## 6. Evidencia por indicador

| Indicador | Evidencia en el repositorio | Evidencia en ejecucion |
| --- | --- | --- |
| IE1 | `k8s/cluster/eksctl-cluster.yaml` y `k8s/scripts/02-crear-cluster.sh` | `eksctl get cluster`, `kubectl get nodes` |
| IE2 | `k8s/apps/` con `istio-injection=enabled` | `kubectl get pods` con `2/2` en todos los pods |
| IE3 | `k8s/istio/` y `k8s/scripts/06-instalar-observabilidad.sh` | Grafo de Kiali con trafico, latencias y errores |
| IE4 | `k8s/observability/` y el dashboard | Capturas de Container Insights y de CloudWatch Logs |
| IE5 | Este documento | Diagrama y tablas de la seccion 3 |
| IE6 | Retiro de los recursos del proyecto | Inventarios, registro y resultado en `docs/evidencias/EP3/limpieza/20261130T202647Z/` |

## 7. Operacion y costos

Los recursos que generan costo en este montaje son el cluster EKS, los nodos
`t3.medium`, los volumenes EBS y los balanceadores de Kiali y del ingress
gateway. El orden de limpieza es: aplicacion, observabilidad, cluster y, si
corresponde, repositorios ECR.

La limpieza final se ejecuto y verifico el 30-11-2026 a las 17:43:59 (UTC-03:00).
Se comprobaron la eliminacion del cluster, nodos, volumenes, balanceadores y VPC,
y el retiro de los repositorios ECR, dashboard y grupos de logs de la EP3.
Los roles IAM preexistentes del Lab se conservaron. Los inventarios y el registro
estan en `docs/evidencias/EP3/limpieza/20261130T202647Z/`; el informe principal
enlaza los resultados y precisa el alcance de la comprobacion.

## 8. Resultados y conclusiones tecnicas

El [informe principal](../README.md) contiene los resultados de solicitudes,
latencias, errores, CPU, memoria y logs, sus capturas y el analisis de la prueba
de fallo. Las conclusiones diferencian recuperacion de disponibilidad de
recuperacion de latencia y explicitan el alcance de la demostracion.

Los datos originales se conservan en `docs/evidencias/EP3/2026-11-30/`.
El informe utiliza once capturas reales de EKS, CloudFormation, Kiali y CloudWatch,
proporcionadas durante la recoleccion manual y conservadas sin modificaciones en
`docs/evidencias/EP3/2026-11-30/capturas/`.
Los pies distinguen las ventanas de las capturas de las consultas de API.
