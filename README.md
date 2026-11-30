# Evaluación Parcial N.º 3 — Observabilidad de microservicios

**Asignatura:** DOY0101 · Ingeniería DevOps · Duoc UC

**Integrantes:** [Sebastián Orellana](https://github.com/SebaOre) y [Moisés Salinas](https://github.com/MoixesMasc)

**Entorno:** AWS Academy Learner Lab · `us-east-1`

**Fecha de ejecución y evidencias:** 30 de noviembre de 2026

## Resumen de la implementación

Se desplegaron dos microservicios propios, **usuarios** y **estadísticas**, en
Amazon EKS. Se incorporó Istio para integrar sus comunicaciones a una malla con
proxies Envoy y mTLS, Prometheus para consultar métricas HTTP, Kiali para observar
dependencias y errores, y CloudWatch Container Insights para registrar utilización
de recursos y logs de los contenedores.

La comprobación registró un clúster `ACTIVE`, dos nodos `Ready`, una réplica de
usuarios, dos de estadísticas y un generador de tráfico. Los cuatro pods de
aplicación quedaron en **`2/2 Running`**. Se verificaron la interfaz pública, el
CRUD de usuarios, las estadísticas y la restauración de las respuestas HTTP
después de un fallo temporal de enrutamiento.

| Indicador | Implementación y evidencia | Estado documentado |
| --- | --- | --- |
| [IE1 · EKS — 20%](#ie1) | Configuración reproducible, roles existentes, dos nodos y stacks completos. | Verificado mediante registros y captura de la consola EKS. |
| [IE2 · Istio — 20%](#ie2) | Inyección automática, proxies y aplicaciones `2/2`. | Verificado en los cuatro pods. |
| [IE3 · Malla — 20%](#ie3) | Kiali + Prometheus, tráfico, rutas, latencias y errores. | Registros de API y capturas de Kiali incorporados. |
| [IE4 · CloudWatch — 15%](#ie4) | CPU, memoria, agentes y logs. | Series, eventos y capturas del dashboard incorporados. |
| [IE5 · Arquitectura — 15%](#ie5) | Diagrama, funciones y análisis de decisiones. | Documentado en este informe. |
| [IE6 · Operación responsable — 10%](#ie6) | Inventario y procedimiento de retiro. | Limpieza final pendiente. |

Los porcentajes son las ponderaciones de la pauta, no una calificación asignada.

## Arquitectura implementada

```mermaid
flowchart TB
    CLIENTE[Cliente HTTP] --> LB[LoadBalancer de entrada]
    LB --> GW[Istio Ingress Gateway]
    GW --> VS[VirtualService]
    VS -->|/ y /users| U[usuarios: 1 réplica + Envoy]
    VS -->|/stats| E[estadisticas: 2 réplicas + Envoy]
    E -->|HTTP interno con mTLS| U
    U --> DB[(SQLite: emptyDir)]
    G[Generador de tráfico + Envoy] --> U
    G --> E
    U & E & G & GW -->|Métricas HTTP| P[Prometheus]
    P --> K[Kiali: segundo LoadBalancer]
    I[istiod] -->|Configuración de proxies| U & E & G & GW
    N[Nodos y contenedores EKS] --> A[CloudWatch Agent]
    N --> F[Fluent Bit]
    A --> C[Container Insights: CPU y memoria]
    F --> L[CloudWatch Logs]
    C & L --> D[Dashboard de CloudWatch]
```

Se conservaron los microservicios desarrollados anteriormente. Estadísticas
consulta usuarios por HTTP y no comparte su base de datos. Esta dependencia
permitió observar una comunicación real entre servicios, además del tráfico de
entrada. La interfaz permanece en `frontend/` y se incluye en la imagen de
usuarios, que la sirve en `/` y `/static`.

El alcance es una demostración de observabilidad. SQLite utiliza `emptyDir`
porque el clúster no tiene driver EBS CSI: **la base se pierde al recrear el pod**.
La prueba de persistencia en Docker se conserva por separado y no acredita
persistencia en EKS. No se implementaron trazas distribuidas; se observaron
métricas y logs.

<a id="ie1"></a>

## 1. Clúster EKS y límites del Learner Lab

Se creó el clúster con `eksctl`, el
[archivo de configuración versionado](k8s/cluster/eksctl-cluster.yaml) y el
[script de aprovisionamiento](k8s/scripts/02-crear-cluster.sh). La configuración
se renderizó con las variables del laboratorio y se comprobó previamente con
`eksctl create cluster --dry-run`.

| Parámetro | Configuración aplicada |
| --- | --- |
| Clúster / región | `devops-ep3` / `us-east-1` |
| Kubernetes / eksctl | EKS `1.36` / `eksctl 0.232.0` |
| Nodos | Dos `t3.medium`, Amazon Linux 2023, arquitectura `amd64` |
| Grupo `workers` | Mínimo / deseado / máximo: `2 / 2 / 2` |
| Discos | 20 GB `gp3` por nodo |
| Red | Nodos en subredes públicas; NAT Gateway desactivado |
| Plano de control | Rol `LabEksClusterRole` preexistente del Lab |
| Nodos y observabilidad | `LabRole` preexistente, con permisos comprobados |
| IAM | No se crearon roles nuevos ni se consiguió adjuntar políticas nuevas |

AWS rechazó `iam:AttachRolePolicy` sobre el rol específico de nodos. Se comprobó
que `LabRole` ya autorizaba las operaciones necesarias de red, ECR, métricas y
logs, y se utilizó ese rol existente. Así se respetaron las restricciones del Lab.

Los complementos `vpc-cni`, `kube-proxy`, `coredns` y `metrics-server` quedaron
`ACTIVE`. Los stacks `eksctl-devops-ep3-cluster` y
`eksctl-devops-ep3-nodegroup-workers` finalizaron en `CREATE_COMPLETE`.
El inventario registró dos balanceadores y ningún NAT Gateway en la VPC del proyecto.

![Consola AWS: clúster devops-ep3 activo y Kubernetes 1.36](docs/evidencias/EP3/2026-11-30/capturas/01-eks-cluster-activo.png)

**Captura 1.** Información del clúster en la consola de Amazon EKS: nombre
`devops-ep3`, estado **Activo**, Kubernetes **1.36**, plataforma `eks.19` y rol
preexistente `LabEksClusterRole`. La captura acredita el estado del plano de
control; la disponibilidad de los nodos se documenta por separado.

![Dos nodos t3.medium preparados y grupo workers activo](docs/evidencias/EP3/2026-11-30/capturas/02-eks-nodos-preparados.png)

**Captura 2.** Los dos nodos `t3.medium` figuran como **Preparado** y el grupo
`workers` aparece **Activo**, con tamaño deseado de dos nodos.

**Evidencias:** [estados de AWS e inventario](docs/evidencias/EP3/2026-11-30/infraestructura.json),
[aprovisionamiento final](docs/evidencias/EP3/2026-11-30/cluster-final-check.log)
y [lectura posterior de nodos y pods](docs/evidencias/EP3/2026-11-30/readme/estado-y-metricas.json).

<a id="ie2"></a>

## 2. Istio y microservicios integrados a la malla

Se instaló **Istio 1.32.0**, perfil `demo`, con access logs en salida estándar.
El namespace `devops-ep3` tiene `istio-injection=enabled`. Se desplegaron
[usuarios](k8s/apps/base/usuarios/deployment.yaml),
[estadísticas](k8s/apps/base/estadisticas/deployment.yaml) y el
[generador de tráfico](k8s/observability/loadgenerator.yaml).

| Pod registrado | Función | Resultado |
| --- | --- | --- |
| `usuarios-68b9677665-w4qt7` | API, interfaz y SQLite | `2/2 Running`, cero reinicios. |
| `estadisticas-5dd7bbb97f-jt6xh` | Consulta y agregación de usuarios | `2/2 Running`, cero reinicios. |
| `estadisticas-5dd7bbb97f-ttwzq` | Segunda réplica de estadísticas | `2/2 Running`, cero reinicios. |
| `generador-trafico-79bdddc44f-cmpsx` | Solicitudes periódicas | `2/2 Running`, cero reinicios. |

Istio utiliza sidecars nativos: `istio-proxy` aparece en `initContainers` con
`restartPolicy: Always`. La columna `2/2` considera la aplicación y ese proxy.
El verificador contempla tanto este formato como los sidecars tradicionales.

![Cuatro pods del namespace devops-ep3 en ejecución](docs/evidencias/EP3/2026-11-30/capturas/03-pods-devops-ep3-ejecucion.png)

**Captura 3.** La consola filtrada por `devops-ep3` muestra usuarios, dos réplicas
de estadísticas y el generador de tráfico en ejecución. Esta vista muestra el
estado de los pods; los conteos `2/2` de la tabla proceden del registro de verificación.

<details>
<summary>Capturas 4 y 5: aplicación usuarios y sidecar nativo de Istio</summary>

![Contenedor usuarios con imagen de ECR, puerto 8000 y estado en ejecución](docs/evidencias/EP3/2026-11-30/capturas/04a-usuarios-contenedor-ejecucion.png)

**Captura 4.** El contenedor `usuarios` ejecuta la imagen publicada en ECR,
expone `8000/TCP` y utiliza SQLite en `/data`.

![Sidecar istio-proxy 1.32.0 en ejecución dentro de los contenedores init](docs/evidencias/EP3/2026-11-30/capturas/04b-usuarios-istio-proxy-ejecucion.png)

**Captura 5.** `istio-proxy`, imagen `istio/proxyv2:1.32.0`, figura **En ejecución**
dentro de los contenedores init del mismo pod, conforme al formato de sidecar nativo.

</details>

La [PeerAuthentication](k8s/istio/peerauthentication.yaml) establece mTLS `STRICT`;
los [DestinationRule](k8s/istio/destinationrule.yaml) definen políticas de
comunicación. Se comprobaron los proxies con `istioctl proxy-status` y se
analizaron los manifiestos con `istioctl analyze`.

**Evidencias:** [instalación](docs/evidencias/EP3/2026-11-30/istio-install.log),
[despliegue](docs/evidencias/EP3/2026-11-30/application-deploy.log) y
[verificación aprobada](docs/evidencias/EP3/verificacion-20261130-150736.json).

### Imágenes y funcionamiento de la aplicación

Las imágenes se construyeron para `linux/amd64`, se publicaron en ECR y se
etiquetaron con el commit completo
`7de8254b2d11284b3ed90fa38a31e13eb97d9023`. Sus digests se conservan en el
[registro de ECR](docs/evidencias/EP3/2026-11-30/ecr-imagenes.json).

El [VirtualService](k8s/istio/virtualservice.yaml) dirige `/stats` a estadísticas
y las demás rutas a usuarios. Se obtuvieron HTTP 200 en `/`, `/static/index.html`,
`/docs`, `/health` y `/stats`. Se creó, consultó, actualizó y eliminó un usuario
de prueba; la creación respondió 201 y la eliminación 204. Estadísticas reflejó
su dominio antes de eliminarlo.

**Resultado:** [pruebas HTTP y estado de Kubernetes](docs/evidencias/EP3/2026-11-30/funcionamiento.json).

<a id="ie3"></a>

## 3. Kiali, Prometheus, rutas y comportamiento HTTP

Se instalaron Kiali y Prometheus desde los manifiestos de Istio 1.32.0. Kiali
se expuso por LoadBalancer, puerto público 80 y destino 20001. El generador
consulta ambas API e inserta un usuario cada veinte iteraciones.

<details>
<summary>Captura 6: exposición de Kiali mediante LoadBalancer</summary>

![Servicio kiali de tipo LoadBalancer en istio-system, puerto 80 hacia 20001](docs/evidencias/EP3/2026-11-30/capturas/10-kiali-loadbalancer-puerto80.png)

**Captura 6.** El servicio `kiali` pertenece a `istio-system`, es de tipo
`LoadBalancer` y publica HTTP en el puerto **80** hacia el puerto **20001**.
La consola muestra el nombre DNS asignado por AWS.

</details>

### Grafo y dependencias

![Interfaz de Kiali con tasas de tráfico, tiempos de respuesta y errores](docs/evidencias/EP3/2026-11-30/capturas/06-kiali-tasas-latencias-errores.png)

**Captura 7.** Grafo real de Kiali para `devops-ep3`, ventana de cinco minutos
del 30 de noviembre de 2026, de 16:21:43 a 16:26:43 en la interfaz. Se distinguen
el generador, estadísticas, usuarios y el ingress. Las conexiones muestran tasas,
tiempos de respuesta y errores; el resumen registra **2,75 solicitudes/s**,
**99,75% de éxito** y **0,25% de error**. La conexión naranja señala errores
en esa ventana; la imagen no identifica su código HTTP ni acredita por sí sola
su causa. Esta captura y la prueba controlada siguiente corresponden a ventanas distintas.

<details>
<summary>Figura 1: grafo reconstruido del registro de API de la prueba controlada</summary>

![Grafo elaborado con los nodos y tasas devueltos por Kiali](docs/evidencias/EP3/2026-11-30/figuras/01-malla-observada.png)

**Figura 1.** Representación del JSON devuelto por Kiali, no captura de su
interfaz. La ventana de 600 segundos contiene seis nodos y siete conexiones.
Los nodos `Service` y `Workload` se muestran por separado.

</details>

En el registro de API de esa prueba controlada se observa la dependencia
`estadisticas → usuarios`, el tráfico del generador
y las solicitudes del ingress. La entrada hacia estadísticas registró 5,0% de
5xx en esa ventana; el tráfico interno del generador hacia estadísticas conservó
respuestas 200. Las banderas de Envoy `FI` y `DI,FI` identifican la inyección
de fallo utilizada. El JSON informa mTLS en los enlaces internos observados.

La proporción de Kiali no equivale a la de la muestra del cliente: agrega
solicitudes durante 600 segundos, mientras la prueba contó solo sus 160 peticiones.
**Fuente:** [grafo completo](docs/evidencias/EP3/2026-11-30/observabilidad.json).

### Solicitudes y latencia en Prometheus

![Tasas HTTP y latencias de la malla obtenidas de Prometheus](docs/evidencias/EP3/2026-11-30/figuras/02-prometheus-trafico-latencia.png)

**Figura 2.** Tasas calculadas con `rate[2m]` y p95 del histograma de Envoy en
una ventana de cinco minutos. Son consultas y ventanas distintas de las de Kiali.

| Serie | Valor registrado |
| --- | ---: |
| Estadísticas → usuarios, HTTP 200 | 2,952 solicitudes/s |
| Generador → usuarios, HTTP 200 | 1,810 solicitudes/s |
| Generador → estadísticas, HTTP 200 | 0,905 solicitudes/s |
| Ingress → estadísticas, HTTP 200 | 1,667 solicitudes/s |
| p95 de usuarios, histograma de la malla | 7,34 ms |
| p95 de estadísticas, histograma de la malla | 21,93 ms |

Las consultas ejecutadas fueron:

```promql
sum(rate(istio_requests_total{
  reporter="destination", destination_service_namespace="devops-ep3"
}[2m])) by (destination_workload, source_workload, response_code)
```

```promql
histogram_quantile(0.95,
  sum(rate(istio_request_duration_milliseconds_bucket{
    reporter="destination", destination_service_namespace="devops-ep3"
  }[5m])) by (le, destination_workload)
)
```

El p95 de estadísticas fue superior al de usuarios. Es coherente con una
operación que incluye otra consulta HTTP, pero no demuestra que esa dependencia
explique toda la diferencia. El tiempo de Envoy tampoco equivale al del cliente
externo, que incluye red, balanceador y procesamiento de entrada.

### Fallo controlado y restauración

Se aplicó temporalmente el [manifiesto de fallo](k8s/istio/opcional-fallo.yaml)
sobre `/stats`: 15% de abortos HTTP 500 y 10% de demoras de 800 ms configurados.
Después se reaplicó la ruta normal y se comprobó su estado.

![Errores y latencias en las tres fases de la prueba](docs/evidencias/EP3/2026-11-30/figuras/03-fallo-y-recuperacion.png)

**Figura 3.** Respuestas y percentiles medidos por el cliente externo en las tres
fases. La latencia posterior elevada se conserva en la comparación.

| Fase | Solicitudes | HTTP 200 | HTTP 500 | Error observado | p50 externo | p95 externo |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Antes | 40 | 40 | 0 | 0% | 290,58 ms | 560,17 ms |
| Fallo | 160 | 135 | 25 | 15,625% | 299,82 ms | 1.302,54 ms |
| Después de restaurar | 40 | 40 | 0 | 0% | 302,19 ms | 3.308,33 ms |

Los errores se aproximaron al 15% configurado, sin exigir coincidencia exacta
por su selección probabilística. La restauración recuperó HTTP 200 en las
cuarenta solicitudes posteriores. **No se demuestra recuperación de latencia:**
el p95 posterior fue mayor que el inicial. La variación se conserva y requiere
una prueba más larga y condiciones comparables para atribuir su causa.

**Evidencias:** [muestras individuales](docs/evidencias/EP3/2026-11-30/fallo-controlado.json)
y [VirtualService restaurado](docs/evidencias/EP3/2026-11-30/ruta-restaurada.json).

<a id="ie4"></a>

## 4. CloudWatch Container Insights y logs

Se desplegaron CloudWatch Agent y Fluent Bit como DaemonSets en
`amazon-cloudwatch`, uno de cada tipo por nodo. Ambos terminaron disponibles y
publicaron mediante los permisos existentes del rol de los nodos.

El dashboard `DevOps-EP3-devops-ep3` incluye CPU y memoria, reinicios, red y
logs. Su [definición está versionada](k8s/observability/cloudwatch/dashboard.json).
Se registraron los grupos `/aws/containerinsights/devops-ep3/application`,
`/performance`, `/host` y `/dataplane`.

### Recursos de los nodos

![Dashboard real de CloudWatch con CPU y memoria de los dos nodos](docs/evidencias/EP3/2026-11-30/capturas/07-cloudwatch-dashboard-cpu-memoria-nodos.png)

**Captura 8.** Dashboard `DevOps-EP3-devops-ep3` en CloudWatch, intervalo de una
hora y zona horaria UTC. Los gráficos de CPU y memoria distinguen los dos nodos;
en la parte inferior se ven las curvas de las aplicaciones. Los datos de ambas
aplicaciones se presentan completos en la figura 5 y en sus registros enlazados.

<details>
<summary>Figura 4: series conservadas de recursos de nodos</summary>

![CPU y memoria de los dos nodos, separadas por NodeName](docs/evidencias/EP3/2026-11-30/figuras/04-cloudwatch-nodos.png)

**Figura 4.** Series de CloudWatch con `Average` y períodos de 60 segundos.
Se muestran los nodos por separado; no se suma el agregado del clúster.

</details>

Los siguientes rangos corresponden a esa consulta conservada, cuya ventana
es distinta de la captura manual:

| Nodo | CPU: mínimo–máximo | Memoria: mínimo–máximo |
| --- | ---: | ---: |
| `ip-192-168-7-140` | 6,12%–7,75% | 26,18%–29,54% |
| `ip-192-168-35-164` | 5,93%–6,57% | 19,26%–20,28% |

La ventana no muestra saturación global de CPU o memoria. Describe la carga
de demostración; no es una prueba de capacidad máxima ni descarta límites de
un contenedor particular.

### Recursos de las aplicaciones

![Series explícitas de CPU y memoria de usuarios y estadísticas](docs/evidencias/EP3/2026-11-30/figuras/05-cloudwatch-aplicaciones.png)

**Figura 5.** Lectura adicional con `ClusterName=devops-ep3`,
`Namespace=devops-ep3` y `PodName=usuarios/estadisticas`. Se consultaron
expresamente ambas aplicaciones, en lugar de las primeras métricas disponibles.

| Serie agrupada bajo PodName | CPU: mínimo–máximo | Memoria: mínimo–máximo |
| --- | ---: | ---: |
| `usuarios` | 0,80%–1,61% | 2,29%–2,44% |
| `estadisticas` | 0,30%–0,55% | 1,90%–2,02% |

Estas métricas `pod_*_utilization` no son el porcentaje del límite declarado
del pod; AWS define métricas diferentes con sufijo `_over_pod_limit` para ello.
[Referencia de cálculo de AWS](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Container-Insights-reference-performance-entries-EKS.html).

**Datos:** [lectura de aplicaciones y estado](docs/evidencias/EP3/2026-11-30/readme/estado-y-metricas.json),
[rangos y muestras](docs/evidencias/EP3/2026-11-30/readme/resumen-metricas.json)
y [lectura original de nodos](docs/evidencias/EP3/2026-11-30/observabilidad.json).
Se conserva además un [gráfico generado directamente por AWS](docs/evidencias/EP3/2026-11-30/cloudwatch-metricas.png).

### Logs correlacionados con las solicitudes

![CloudWatch con reinicios, red de los nodos y logs HTTP de la aplicación](docs/evidencias/EP3/2026-11-30/capturas/09-cloudwatch-logs-reinicios-red.png)

**Captura 9.** El dashboard muestra cero reinicios en las series visibles,
tráfico de red de ambos nodos y eventos recientes del namespace `devops-ep3`.
Los logs incluyen solicitudes a `/users/` y `/` con respuesta HTTP 200.
Esta lectura de interfaz complementa los eventos conservados por API que se
describen a continuación.

La lectura conservó treinta eventos de CloudWatch Logs. Entre ellos aparecen
registros de Envoy del pod de estadísticas con solicitudes hacia usuarios y
solicitudes entrantes a `/stats`.

| Campo observado | Ejemplo |
| --- | --- |
| Hora UTC | `2026-11-30T18:06:04Z` |
| Namespace / pod | `devops-ep3` / `estadisticas-5dd7bbb97f-jt6xh` |
| Contenedor | `istio-proxy` |
| Solicitudes | `GET /users/?skip=0&limit=100` y `GET /stats` |
| Respuesta | HTTP 200 en ambos ejemplos |

Los eventos incluyen timestamp, pod, contenedor y upstream. Acreditan recepción
de logs y permiten seguir la dependencia entre servicios; no se consideran
trazas distribuidas. Los originales están en `application_logs` del
[registro de observabilidad](docs/evidencias/EP3/2026-11-30/observabilidad.json).

<a id="ie5"></a>

## 5. Arquitectura y apoyo a las decisiones técnicas

| Herramienta | Información aportada | Decisión sustentada |
| --- | --- | --- |
| EKS / Kubernetes | Nodos, réplicas, reinicios y disponibilidad. | Distinguir fallos de despliegue de problemas de una ruta HTTP. |
| Istio / Envoy | Rutas, mTLS, timeouts, reintentos y telemetría. | Aplicar y verificar políticas de comunicación. |
| Prometheus | Solicitudes, códigos e histogramas de duración. | Medir cambios con consultas y ventanas explícitas. |
| Kiali | Dependencias, salud y rutas de la malla. | Localizar el enlace afectado y separar tráfico interno de entrada. |
| Container Insights | CPU y memoria de nodos y pods. | Evaluar presión de recursos antes de escalar. |
| CloudWatch Logs | Eventos de las aplicaciones y proxies. | Contrastar el error con la solicitud, el pod y el upstream. |

La prueba ilustra la complementariedad de ambas capas. Kiali registró el enlace
de entrada a estadísticas como degradado durante la ventana del fallo, mientras
las consultas internas continuaron funcionando. El aborto estaba en el
VirtualService; aumentar nodos no habría eliminado esa política. Primero
correspondía restaurar la ruta y comprobar respuestas y logs.

CloudWatch aportó contexto de infraestructura, sin utilizar sus rangos como
demostración causal de los errores. Tampoco se reemplazó el p95 externo por el
de Envoy: observan tramos y ventanas distintos. Conservar esa diferencia evita
conclusiones basadas en comparaciones no equivalentes.

La separación entre código, configuración y registros permite reproducir el
despliegue y revisar su resultado después de retirar la infraestructura:
`services/` contiene las aplicaciones, `k8s/` los manifiestos y automatizaciones,
y `docs/evidencias/EP3/` los datos e imágenes.

## 6. Trazabilidad, validaciones e incidencias resueltas

| Comprobación | Resultado registrado |
| --- | --- |
| Pruebas locales | **67 aprobadas**, sin fallos ni omisiones. |
| Cobertura de servicios Python | **99,60%** combinada de líneas y ramas; umbral: 90%. |
| Docker | Construcción, healthchecks, comunicación HTTP y persistencia con volumen local comprobados. |
| Auditorías | Sin vulnerabilidades conocidas en las tres auditorías del despliegue documentado. |
| CI y SonarQube | Quality Gate, construcción y despliegue simulado aprobados. |
| Manifiestos EP3 | Renderizado, overlays y validación aprobados; las CRD de Istio se comprobaron también al aplicarlas al clúster. |

**Reportes:** [JUnit](docs/evidencias/EP3/2026-11-30/pytest-local.xml),
[cobertura](docs/evidencias/EP3/2026-11-30/coverage-local.xml),
[Docker](docs/evidencias/EP3/2026-11-30/local-containers.log),
[CI del commit 95c0349](https://github.com/SebaOre/Devops_Ev-2/actions/runs/46482036384)
y [validación EP3 del mismo commit](https://github.com/SebaOre/Devops_Ev-2/actions/runs/46482036602).
Los resultados corresponden a esas ejecuciones; una modificación posterior
del informe no constituye por sí sola una nueva prueba.

Se resolvieron cuatro incidencias:

1. **IAM:** se reutilizó `LabRole` después del rechazo a adjuntar políticas.
2. **Complementos de EKS:** el script espera, con plazo definido, la
   reconciliación del estado transitorio `DEGRADED` y exige `ACTIVE` al terminar.
3. **Kiali:** se alineó HTTP 80 del LoadBalancer con el puerto 20001 del servicio.
4. **Sidecars nativos:** el verificador cuenta proxies reiniciables de
   `initContainerStatuses`. El diagnóstico previo se conserva como incidencia,
   sin presentarlo como una comprobación aprobada.

## 7. Secuencia ejecutada y archivos entregados

| Etapa | Automatización / configuración |
| --- | --- |
| Herramientas y variables | [Instalador](k8s/scripts/01-instalar-herramientas.sh) · [variables](k8s/ep3.env.example) |
| Clúster y nodos | [EKS](k8s/cluster/eksctl-cluster.yaml) · [aprovisionamiento](k8s/scripts/02-crear-cluster.sh) |
| Publicación de imágenes | [ECR](k8s/scripts/03-publicar-imagenes.sh) · [usuarios](services/usuarios/Dockerfile) · [estadísticas](services/estadisticas/Dockerfile) |
| Malla | [Instalación de Istio](k8s/scripts/04-instalar-istio.sh) |
| Aplicaciones y políticas | [Despliegue](k8s/scripts/05-desplegar-aplicacion.sh) · [manifiestos](k8s/apps/) · [rutas y mTLS](k8s/istio/) |
| Métricas y logs | [Observabilidad](k8s/scripts/06-instalar-observabilidad.sh) · [dashboard](k8s/observability/cloudwatch/dashboard.json) |
| Carga | [Tráfico](k8s/scripts/07-generar-trafico.sh) |
| Registro de estados | [Verificación](k8s/scripts/08-verificar-entrega.sh) |

La [guía operativa](docs/EP3_GUIA_DESPLIEGUE.md) conserva los comandos de
reproducción y el [documento de arquitectura](docs/EP3_ARQUITECTURA_OBSERVABILIDAD.md)
amplía los componentes. Los Dockerfile utilizan la raíz del repositorio como
contexto; usuarios incorpora también `frontend/`.

### Accesos del entorno observado

- [Aplicación y API](http://a37d954aa01944cab9c05633e52ad652-1340723458.us-east-1.elb.amazonaws.com/).
- [Kiali](http://a451a1086b9a84ce4a576a0a5fbeb440-177031177.us-east-1.elb.amazonaws.com/kiali/).
- [Dashboard de CloudWatch](https://us-east-1.console.aws.amazon.com/cloudwatch/home?region=us-east-1#dashboards:name=DevOps-EP3-devops-ep3), con sesión de AWS autorizada.

Los enlaces dejarán de estar disponibles cuando se elimine el entorno. Los
archivos conservan los resultados independientemente de la infraestructura.

<a id="ie6"></a>

## 8. Operación responsable y estado de la limpieza

Se fijó el grupo en dos nodos, se desactivó el NAT Gateway y se registró un
inventario de la VPC. Se utilizaron roles existentes del Lab y una versión de
EKS con soporte estándar. El inventario permite distinguir los recursos del
proyecto de los recursos compartidos.

| Recurso | Estado al cierre de la evidencia |
| --- | --- |
| Clúster `devops-ep3` | Activo |
| Nodos `t3.medium` | Dos activos, discos de 20 GB por nodo |
| Balanceadores de ingress y Kiali | Dos públicos |
| NAT Gateway | Ninguno |
| ECR y observabilidad | Conservados |

**La limpieza final no se ejecutó; IE6 permanece pendiente.** El entorno
consume saldo del Learner Lab. El [script de limpieza](k8s/scripts/99-limpiar.sh)
está disponible, pero su existencia no acredita eliminación.

El cierre requiere registrar la eliminación del clúster, nodos y balanceadores,
comprobar stacks y recursos asociados y conservar el resultado. No se dispone
de capturas del saldo inicial y final del Lab; no se cuantifica un ahorro ni
un costo total de ejecución.

## 9. Conclusiones técnicas y alcance de la entrega

La implementación integró microservicios propios a una malla de Istio en EKS
y conservó evidencia de su comunicación, rutas y recursos. Las pruebas HTTP
validaron las funciones de la aplicación; el fallo temporal permitió observar
una degradación y comprobar la restauración de respuestas.

Las dos capas de observabilidad aportaron información distinta: Kiali y
Prometheus describieron solicitudes y dependencias; CloudWatch registró recursos
y eventos de los contenedores. Se documentó el comportamiento sin equiparar
error HTTP con saturación de nodos ni confundir disponibilidad con latencia.

Los límites son explícitos: carga de demostración, muestras breves, SQLite
efímero y ausencia de trazas distribuidas. La limpieza IE6 sigue pendiente.
Las figuras de datos se complementan con nueve capturas reales de EKS, Kiali
y CloudWatch, vinculadas a cada resultado y conservadas sin modificaciones.
La evaluación no se presenta como completamente cerrada.

### Procedencia y herramientas utilizadas

Se utilizó ChatGPT/Codex como apoyo en la automatización, corrección de scripts,
organización del repositorio, elaboración de figuras y redacción del informe.
Los resultados proceden de consultas y pruebas ejecutadas y se conservan sus
archivos originales para revisión.

Las figuras 1 a 5 proceden de los JSON indicados en cada sección. El gráfico
adicional de CloudWatch fue generado por la API de AWS. Los registros originales
conservan sus bytes y [checksums](docs/evidencias/EP3/2026-11-30/SHA256SUMS.txt).

**Referencias técnicas:** [versiones de EKS](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html),
[compatibilidad de Istio](https://istio.io/latest/docs/releases/supported-releases/),
[métricas de Container Insights](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Container-Insights-metrics-EKS.html)
y [fórmulas de rendimiento](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Container-Insights-reference-performance-entries-EKS.html).
