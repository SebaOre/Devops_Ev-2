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

![Pilas de CloudFormation del clúster y del grupo de nodos en CREATE_COMPLETE](docs/evidencias/EP3/2026-11-30/capturas/11-cloudformation-pilas-completas.png)

**Captura 3.** Las pilas `eksctl-devops-ep3-cluster` y
`eksctl-devops-ep3-nodegroup-workers` muestran **CREATE_COMPLETE**.
La captura acredita la creación de la infraestructura del clúster y sus nodos.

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

**Captura 4.** La consola filtrada por `devops-ep3` muestra usuarios, dos réplicas
de estadísticas y el generador de tráfico en ejecución. Esta vista muestra el
estado de los pods; los conteos `2/2` de la tabla proceden del registro de verificación.

<details>
<summary>Capturas 5 y 6: aplicación usuarios y sidecar nativo de Istio</summary>

![Contenedor usuarios con imagen de ECR, puerto 8000 y estado en ejecución](docs/evidencias/EP3/2026-11-30/capturas/04a-usuarios-contenedor-ejecucion.png)

**Captura 5.** El contenedor `usuarios` ejecuta la imagen publicada en ECR,
expone `8000/TCP` y utiliza SQLite en `/data`.

![Sidecar istio-proxy 1.32.0 en ejecución dentro de los contenedores init](docs/evidencias/EP3/2026-11-30/capturas/04b-usuarios-istio-proxy-ejecucion.png)

**Captura 6.** `istio-proxy`, imagen `istio/proxyv2:1.32.0`, figura **En ejecución**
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
<summary>Captura 7: exposición de Kiali mediante LoadBalancer</summary>

![Servicio kiali de tipo LoadBalancer en istio-system, puerto 80 hacia 20001](docs/evidencias/EP3/2026-11-30/capturas/10-kiali-loadbalancer-puerto80.png)

**Captura 7.** El servicio `kiali` pertenece a `istio-system`, es de tipo
`LoadBalancer` y publica HTTP en el puerto **80** hacia el puerto **20001**.
La consola muestra el nombre DNS asignado por AWS.

</details>

### Grafo y dependencias

![Interfaz de Kiali con tasas de tráfico, tiempos de respuesta y errores](docs/evidencias/EP3/2026-11-30/capturas/06-kiali-tasas-latencias-errores.png)

**Captura 8.** Grafo real de Kiali para `devops-ep3`, ventana de cinco minutos
del 30 de noviembre de 2026, de 16:21:43 a 16:26:43 en la interfaz. Se distinguen
el generador, estadísticas, usuarios y el ingress. Las conexiones muestran tasas,
tiempos de respuesta y errores; el resumen registra **2,75 solicitudes/s**,
**99,75% de éxito** y **0,25% de error**. La conexión naranja señala errores
en esa ventana; la imagen no identifica su código HTTP ni acredita por sí sola
su causa. Esta captura y la prueba controlada siguiente corresponden a ventanas distintas.

Se observa la dependencia `estadisticas → usuarios` y el tráfico del generador
hacia ambos servicios. El [registro de API](docs/evidencias/EP3/2026-11-30/observabilidad.json)
se conserva como respaldo independiente de esta captura.

### Solicitudes y latencia en Prometheus

Prometheus recopiló las métricas HTTP de Envoy que utiliza Kiali. Se consultaron
la tasa de solicitudes por origen, destino y código de respuesta, y el histograma
de duración. Las respuestas originales están en el
[registro de observabilidad](docs/evidencias/EP3/2026-11-30/observabilidad.json).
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

El tiempo de Envoy corresponde al tramo observado por el proxy. El tiempo del
cliente externo incluye además la red, el balanceador y el procesamiento de entrada;
por ello no se comparan como si fueran la misma medida.

### Fallo controlado y restauración

Se aplicó temporalmente el [manifiesto de fallo](k8s/istio/opcional-fallo.yaml)
sobre `/stats`: 15% de abortos HTTP 500 y 10% de demoras de 800 ms configurados.
Después se reaplicó la ruta normal y se comprobó su estado.

El [registro de la prueba](docs/evidencias/EP3/2026-11-30/fallo-controlado.json)
conserva las solicitudes individuales. Sus conteos son:

| Fase | Solicitudes | HTTP 200 | HTTP 500 |
| --- | ---: | ---: | ---: |
| Antes | 40 | 40 | 0 |
| Fallo | 160 | 135 | 25 |
| Después de restaurar | 40 | 40 | 0 |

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

![Dashboard de CloudWatch con CPU y memoria de los dos nodos](docs/evidencias/EP3/2026-11-30/capturas/07-cloudwatch-dashboard-cpu-memoria-nodos.png)

**Captura 9.** Dashboard `DevOps-EP3-devops-ep3` en CloudWatch, intervalo de una
hora y zona horaria UTC. Los gráficos de CPU y memoria distinguen los dos nodos.
La ventana mostrada no presenta saturación global de esos recursos; corresponde
a la carga de demostración y no acredita la capacidad máxima del entorno.

### Recursos de las aplicaciones

![CPU y memoria por pod con las leyendas estadísticas, generador de tráfico y usuarios](docs/evidencias/EP3/2026-11-30/capturas/08-cloudwatch-cpu-memoria-pods.png)

**Captura 10.** CloudWatch muestra CPU y memoria del namespace `devops-ep3`
con las leyendas `estadisticas`, `generador-trafico` y `usuarios`. La serie de CPU
de usuarios aumenta durante la ventana; las series de memoria se mantienen
relativamente estables. La imagen no identifica por sí sola la causa de esa variación.

Estas métricas de utilización no representan el porcentaje del límite configurado
del pod. Los [registros de consultas](docs/evidencias/EP3/2026-11-30/readme/estado-y-metricas.json)
se conservan como respaldo y corresponden a una ventana distinta de la captura.

### Logs y reinicios

![CloudWatch con reinicios, red de los nodos y logs HTTP de la aplicación](docs/evidencias/EP3/2026-11-30/capturas/09-cloudwatch-logs-reinicios-red.png)

**Captura 11.** El dashboard muestra cero reinicios en las series visibles,
tráfico de red de ambos nodos y eventos del namespace `devops-ep3`.
Los logs incluyen solicitudes a `/users/` y `/` con respuesta HTTP 200.

Los eventos permiten relacionar la solicitud con su timestamp, namespace y pod.
Los registros de las aplicaciones y de Envoy se conservaron en CloudWatch Logs;
son logs y no trazas distribuidas. El [registro de observabilidad](docs/evidencias/EP3/2026-11-30/observabilidad.json)
incluye también los eventos obtenidos por API durante la comprobación.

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

Estos accesos corresponden al entorno utilizado durante la evaluación. Tras la
limpieza, la aplicación, Kiali y el dashboard fueron retirados. Las capturas y los
registros versionados conservan la evidencia sin depender de recursos activos.

<a id="ie6"></a>

## 8. Operación responsable y limpieza verificada

Durante la ejecución se limitó el grupo a dos nodos, se desactivó el NAT Gateway
y se utilizaron roles IAM existentes del Learner Lab. Al finalizar, se guardó un
inventario de los recursos del proyecto y se ejecutó su retiro en `us-east-1`.

Se detuvo el generador y se eliminaron las aplicaciones y los agentes de
observabilidad. Los servicios de Kiali y del ingress se eliminaron desde Kubernetes
para liberar sus balanceadores antes de retirar EKS. Se retiraron el dashboard y
los repositorios ECR de ambas aplicaciones; luego se eliminaron el clúster y sus
nodos mediante `eksctl` y, finalmente, los grupos de logs del proyecto.

La comprobación final se realizó el **30-11-2026 a las 17:43:59 (UTC-03:00)**, mediante consultas
a las API de AWS. Se verificaron los identificadores de la VPC, instancias y
volúmenes del inventario inicial; se consultaron tanto Classic ELB como ELBv2.

| Recurso del proyecto | Antes de la limpieza | Resultado verificado |
| --- | --- | --- |
| Clúster `devops-ep3` | Activo | No existe |
| Instancias de los nodos | 2 | Ninguna activa |
| Volúmenes EBS identificados | 2 | Ninguno restante |
| Balanceadores Classic ELB | 2 | Ninguno restante |
| Balanceadores ELBv2 | 0 | Ninguno restante |
| VPC `vpc-0917111d046f97b7e` e interfaces de red | VPC presente | VPC eliminada; ninguna interfaz restante |
| Pilas de CloudFormation | 2 | `DELETE_COMPLETE` |
| Repositorios ECR de usuarios y estadísticas | 2 | Eliminados |
| Dashboard `DevOps-EP3-devops-ep3` | Presente | Eliminado |
| Grupos de logs de la EP3 | 5 | Eliminados |
| NAT Gateway | Ninguno | Ninguno activo |

**La limpieza del entorno de la EP3 quedó verificada.** Se conservaron los roles
IAM preexistentes del laboratorio, el repositorio y las evidencias locales.
La comprobación se limita a los recursos identificados del proyecto; no representa
una auditoría de toda la cuenta ni un cálculo del gasto final del Learner Lab.

**Evidencias del cierre:** [inventario anterior](docs/evidencias/EP3/limpieza/20261130T202647Z/antes.json),
[inventario posterior](docs/evidencias/EP3/limpieza/20261130T202647Z/despues.json),
[resultado de la verificación](docs/evidencias/EP3/limpieza/20261130T202647Z/resultado.json),
[registro de ejecución](docs/evidencias/EP3/limpieza/20261130T202647Z/ejecucion.log) y
[procedimiento ejecutado](docs/evidencias/EP3/limpieza/20261130T202647Z/procedimiento-ejecutado.py).
Los archivos incluyen fecha e identificadores; sus
[hashes SHA-256](docs/evidencias/EP3/limpieza/20261130T202647Z/SHA256SUMS.txt) permiten comprobar su integridad.
La evidencia del cierre corresponde a registros de ejecución y respuestas de AWS.
El registro conserva una incidencia de codificación al imprimir la salida de
`eksctl`; se corrigió y se reanudó el cierre. El resultado final se basa en la
verificación posterior, no en la ausencia de mensajes de error.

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
efímero y ausencia de trazas distribuidas. El entorno se retiró y su limpieza
se comprobó mediante las API de AWS.
La evidencia visual está formada por once capturas reales de EKS, CloudFormation,
Kiali y CloudWatch proporcionadas durante la ejecución y conservadas sin modificaciones.
La entrega conserva el despliegue documentado, sus comprobaciones y la evidencia
del retiro de los recursos utilizados.

### Ayuda de IA

Se utilizó IA para realizar ajustes, organizar el repositorio y corregir el informe.

**Referencias técnicas:** [versiones de EKS](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html),
[compatibilidad de Istio](https://istio.io/latest/docs/releases/supported-releases/),
[métricas de Container Insights](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Container-Insights-metrics-EKS.html)
y [fórmulas de rendimiento](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/Container-Insights-reference-performance-entries-EKS.html).
