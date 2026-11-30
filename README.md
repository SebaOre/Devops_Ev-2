# EP2 y EP3 - Pipeline CI/CD y observabilidad de microservicios

**Asignatura:** DOY0101, Ingeniería DevOps.

**Integrantes:** [Sebastin Orellana](https://github.com/SebaOre) y [Moises Salinas](https://github.com/MoixesMasc).

**Documento principal para corregir la evaluación:** este README.

## EP3: observabilidad con Istio, Kiali y CloudWatch

La Evaluación Parcial N°3 utiliza la misma aplicación de dos microservicios y
agrega su despliegue en Kubernetes (EKS), una malla de servicios con Istio y la
observabilidad en dos niveles: malla con Kiali y Prometheus, e infraestructura
con AWS CloudWatch.

**Ejecucion verificada el 30 de noviembre de 2026:** EKS 1.36 activo con dos
nodos Ready; usuarios, dos replicas de estadisticas y el generador de trafico
con proxies en `2/2`; Kiali y Prometheus operativos; metricas y logs recibidos
en CloudWatch. Se comprobaron las rutas publicas y un fallo temporal con
restauracion posterior. Las [evidencias de esta ejecucion](docs/evidencias/EP3/LEEME.md)
describen su alcance y limitaciones. Las capturas, los textos del equipo y la
limpieza IE6 siguen pendientes; el entorno permanece activo en el laboratorio.

| Indicador | Qué se entrega | Dónde revisarlo |
| --- | --- | --- |
| IE1 (20%) | Clúster EKS reproducible con `eksctl` y los roles del Learner Lab. | `k8s/cluster/eksctl-cluster.yaml` |
| IE2 (20%) | Istio con inyección de sidecars y todos los pods en `2/2`. | `k8s/apps/` y `k8s/scripts/05-desplegar-aplicacion.sh` |
| IE3 (20%) | Kiali y Prometheus expuestos, con grafo y tráfico real. | `k8s/istio/` y `k8s/scripts/06-instalar-observabilidad.sh` |
| IE4 (15%) | CloudWatch Container Insights, logs y dashboard. | `k8s/observability/` |
| IE5 (15%) | Arquitectura de observabilidad documentada. | `docs/EP3_ARQUITECTURA_OBSERVABILIDAD.md` |
| IE6 (10%) | Limpieza completa y control de costos. | `k8s/scripts/99-limpiar.sh` |

Despliegue completo, en orden:

```bash
bash k8s/scripts/desplegar-todo.sh
```

La guía paso a paso, con la verificación y los problemas frecuentes, está en
[`docs/EP3_GUIA_DESPLIEGUE.md`](docs/EP3_GUIA_DESPLIEGUE.md). Las evidencias se
conservan en [`docs/evidencias/EP3/`](docs/evidencias/EP3/).

> Las secciones numeradas 1 a 8 documentan la EP2 y se conservan como historial
> del pipeline de integración y despliegue.

## Organización según la pauta

Los dos microservicios están reunidos en `services/`, cada uno con su código,
dependencias y Dockerfile. La interfaz está en `frontend/`, fuera de los servicios.
Usuarios sigue sirviendo esa interfaz para conservar las rutas `/` y `/static`.

```text
.github/                 Pipeline de Actions y Dependabot
services/
  usuarios/              API de usuarios, dependencias y Dockerfile
  estadisticas/          API de estadísticas, dependencias y Dockerfile
frontend/                Interfaz HTML/JavaScript
tests/                   Pruebas de ambos servicios y artefactos
devops/                  Automatización local, Nginx y SonarQube
docs/                    Manual, guías y evidencias históricas
k8s/                     Manifiestos y scripts de EP3
README.md                Informe principal
compose.yaml             Orquestación local
```

Los dos Dockerfile utilizan la raíz del repositorio como contexto de construcción;
usuarios necesita copiar también `frontend/`. Compose, los scripts locales y la
publicación de EP3 usan ese mismo contexto. Kubernetes consume las imágenes por
nombre y no depende de la ubicación del código fuente.

La configuración local del editor y los archivos temporales están excluidos de Git.
Las evidencias de `docs/evidencias/` conservan sus rutas y bytes originales: describen
ejecuciones anteriores y no certifican esta reorganización.

## Qué revisar primero

Estas son las tres comprobaciones principales. Cada enlace abre la evidencia
de ejecución; los reportes también están conservados en el repositorio.

| Requisito | Abrir esta evidencia | Resultado registrado |
| --- | --- | --- |
| Se ejecutaron las pruebas | [Job de pruebas y auditorías](https://github.com/SebaOre/Devops_Ev-1/actions/runs/40929310543/job/123643184129) | **57 pruebas aprobadas y cobertura 99,60%.** |
| Se analizó con SonarQube | [Job de SonarQube](https://github.com/SebaOre/Devops_Ev-1/actions/runs/40929310543/job/123643538609) | **Quality Gate OK, seguridad A y cero observaciones.** |
| Hay dos microservicios en Docker | [Construcción de imágenes](https://github.com/SebaOre/Devops_Ev-1/actions/runs/40929310543/job/123644623219) y [salida real de Docker local](docs/evidencias/docker-estado-2026-10-30.txt) | **Imágenes de usuarios y estadísticas; ambos servicios saludables.** |

[Ver el pipeline completo aprobado](https://github.com/SebaOre/Devops_Ev-1/actions/runs/40929310543).
Los resultados remotos anteriores corresponden al **29 de octubre de 2026**,
commit `0243f603d69c777e197463febb7ded705f8c59f7`. La comprobación local de Docker
corresponde al **30 de octubre**. Los cambios posteriores de documentación no
se presentan como nuevas ejecuciones del código.

<a id="docker"></a>

## 1. Los dos microservicios y sus contenedores

| Microservicio | Qué hace | Código y Dockerfile |
| --- | --- | --- |
| **Usuarios** | Crear, listar, consultar, actualizar y eliminar usuarios; sirve la interfaz web y guarda SQLite. | [Código](services/usuarios/app) · [Dockerfile](services/usuarios/Dockerfile) |
| **Estadísticas** | Consulta usuarios por HTTP y calcula totales y dominios de correo. Tiene su propia API y no accede directamente a SQLite. | [Código](services/estadisticas/app) · [Dockerfile](services/estadisticas/Dockerfile) |

Nginx es el proxy de entrada. Por eso Compose muestra **tres contenedores**:
dos microservicios y el proxy.

| Contenedor observado el 30 de octubre | Imagen local | Salud |
| --- | --- | --- |
| `devops-ep2-usuarios-1` | `ep2-usuarios:local` | `healthy` |
| `devops-ep2-estadisticas-1` | `ep2-estadisticas:local` | `healthy` |
| `devops-ep2-gateway-1` | Nginx oficial fijado por versión y digest | `healthy` |

**Cómo comprobarlo:** abrir la [salida real de `docker compose ps` y de las imágenes](docs/evidencias/docker-estado-2026-10-30.txt).
El [reporte local](docs/evidencias/comprobaciones-locales/arranque-2026-10-30.json)
registra también HTTP 200 en interfaz, salud y estadísticas, usuario 10001 y
dependencias compatibles en ambos servicios Python.

```mermaid
flowchart LR
    B[Navegador: localhost:18080] --> G[Nginx]
    G -->|Interfaz y API| U[Usuarios:8000]
    G -->|/stats| E[Estadísticas:8001]
    E -->|HTTP interno| U
    U --> D[(Volumen SQLite)]
```

La [configuración Compose](compose.yaml) define redes, volumen, salud,
dependencias, límites y ejecución sin privilegios. Solo Nginx publica el puerto
18080. Estadísticas se puede escalar a tres réplicas; la
[verificación de orquestación](docs/evidencias/comprobaciones-locales/compose-verificacion.json)
registró tráfico a tres IPs, persistencia y recuperación ante fallos.

<a id="pruebas"></a>

## 2. Evidencia de las pruebas automatizadas

| Medición | Resultado del reporte |
| --- | --- |
| Casos PyTest | **57 aprobados**, sin fallos ni errores. |
| Líneas Python cubiertas | 211 de 211, **100%**. |
| Ramas cubiertas | 35 de 36, **97,22%**. |
| Cobertura combinada de líneas y ramas | **99,60%**. |
| Umbral exigido por el proyecto | **90%**. |

**Dónde verlo:** en el [job de pruebas](https://github.com/SebaOre/Devops_Ev-1/actions/runs/40929310543/job/123643184129),
expandir **Ejecutar pruebas y verificar cobertura mínima**. El respaldo está
en el [JUnit original](docs/evidencias/run-40929310543/pytest.xml) y el
[XML de cobertura](docs/evidencias/run-40929310543/coverage.xml).

La [suite](tests) cubre CRUD, validación, duplicados, paginación, fallos HTTP,
resúmenes e integridad de artefactos. Utiliza SQLite en memoria y HTTP simulado.
El despliegue agrega comprobaciones reales sobre contenedores. La cobertura
anterior mide los servicios Python; no mide el frontend JavaScript.

<a id="sonarqube"></a>

## 3. Evidencia del análisis con SonarQube

| Medición | Resultado conservado |
| --- | --- |
| Quality Gate | **OK**. |
| Clasificación de seguridad | **A**, valor numérico 1. |
| Cobertura recibida por SonarQube | **99,6%**. |
| Observaciones abiertas | **0**. |
| Security hotspots | **0**. |
| Salida del escáner | **0**, análisis completado. |

**Dónde verlo:** abrir el [job de SonarQube](https://github.com/SebaOre/Devops_Ev-1/actions/runs/40929310543/job/123643538609)
y expandir **Analizar código y exigir aprobación del Quality Gate**. El resultado
también se puede leer en el [reporte del gate](docs/evidencias/run-40929310543/sonarqube-quality-gate.json),
las [observaciones](docs/evidencias/run-40929310543/sonarqube-issues.json) y los
[hotspots](docs/evidencias/run-40929310543/sonarqube-hotspots.json).

Se analizan los servicios Python, el frontend y los Dockerfile. El pipeline
crea una instancia temporal de SonarQube en el runner. Sus resultados quedan
en los logs y reportes aunque esa instancia se retire al finalizar.

Las auditorías de dependencias también terminaron sin avisos:
[usuarios, 23 paquetes](docs/evidencias/run-40929310543/pip-audit-usuarios.json),
[estadísticas, 14](docs/evidencias/run-40929310543/pip-audit-estadisticas.json) y
[entorno, 59](docs/evidencias/run-40929310543/pip-audit-entorno.json).
El [workflow](.github/workflows/CI.yml) bloquea las etapas siguientes cuando una
prueba, auditoría o gate falla. La
[ejecución inicial bloqueada](https://github.com/SebaOre/Devops_Ev-1/actions/runs/40920411784)
registra ese comportamiento ante una dependencia vulnerable, posteriormente corregida.

<a id="despliegue"></a>

## 4. Pipeline, despliegue y trazabilidad

| Orden | Job | Comprobación |
| --- | --- | --- |
| 1 | `validate` | Pruebas, cobertura y auditorías de dependencias. |
| 2 | `sonar` | Análisis y aprobación de SonarQube. |
| 3 | `build` | Construcción y verificación de ambas imágenes. |
| 4 | `deploy` | Carga del paquete en otro runner, Compose, pruebas y limpieza. |

**Dónde verlo:** el [job de despliegue](https://github.com/SebaOre/Devops_Ev-1/actions/runs/40929310543/job/123645208503)
verificó salud, CRUD, estadísticas y persistencia al recrear usuarios. El
[reporte de despliegue](docs/evidencias/run-40929310543/despliegue-simulado.json)
registra estado `passed`, etapa `completed` y limpieza completa, junto a los
[logs de los servicios](docs/evidencias/run-40929310543/despliegue-simulado.log).

Las imágenes llevan el SHA completo del commit y etiquetas OCI de revisión y
repositorio. El manifiesto registra sus identificadores, checksum y ejecución
de origen. El despliegue verifica esos datos y usa el paquete construido, sin
reconstruir los servicios. La URL del runner existe durante la simulación y
deja de estar disponible después de retirar el entorno.

<a id="evidencias"></a>

## 5. Correspondencia con la rúbrica

| Indicador | Implementación y evidencia principal |
| --- | --- |
| IE1: contenedores | Dos microservicios distintos y Dockerfile independientes; ver sección 1 y job `build`. |
| IE2: pruebas | 57 casos aprobados y cobertura 99,60%; ver sección 2. |
| IE3: seguridad y escalabilidad | SonarQube, auditorías, bloqueos, límites y tres réplicas comprobados. Dependabot está configurado y su activación sigue pendiente. |
| IE4: despliegue y trazabilidad | Paquete identificado por commit, verificado y desplegado en otro runner; ver sección 4. |
| IE5: orquestación | Compose con redes, volumen, salud, dependencias, proxy y recuperación; ver sección 1. |

Los [reportes originales](docs/evidencias/run-40929310543) se conservan en el
repositorio porque los artefactos de Actions tienen retención de siete días.
Sus [checksums](docs/evidencias/run-40929310543/SHA256SUMS.txt) permiten detectar
cambios en las copias. El paquete binario de imágenes no se almacena en Git.
El estado de Compose en `*.containers.json` conserva NDJSON, un objeto por línea.

## 6. Cómo ejecutar la aplicación

Con Docker Desktop en modo Linux, Compose y Python 3.11 o posterior, desde la raíz:

```powershell
python devops/iniciar_compose.py
docker compose ps
```

Abrir [localhost:18080](http://localhost:18080/) para la interfaz,
[/docs](http://localhost:18080/docs) para la API de usuarios y
[/stats](http://localhost:18080/stats) para estadísticas. Estas direcciones son
locales al equipo donde se inicia Docker.

Las instrucciones de pruebas, SonarQube, escalado, detención y resolución de
problemas están reunidas en un solo [manual técnico](docs/MANUAL_TECNICO.md).

<a id="uso-de-ia"></a>

## 7. Uso de inteligencia artificial

La asistencia incluyó revisión de requisitos, modificación de código, pruebas y
también incluyó interpretación de sus resultados.
Las firmas de Git identifican la cuenta utilizada y no distinguen por sí solas
trabajo manual y asistencia.

Para la EP3 la asistencia se aplicó a la estructura de los manifiestos, los
scripts de despliegue y la redacción técnica de la arquitectura. Las
justificaciones, conclusiones y reflexiones individuales fueron redactadas por
cada integrante sin asistencia, conforme a las indicaciones de la evaluación.

[Conclusión del trabajo](#conclusion).

Referencia de la herramienta: OpenAI
<a id="conclusion"></a>

## 8. Conclusión

En esta evaluación aprendimos a automatizar la integración y el despliegue de
dos microservicios mediante GitHub Actions. Utilizamos Docker y Docker Compose
para ejecutar y coordinar los servicios, incorporamos pruebas con PyTest y
revisamos la seguridad con SonarQube. Este trabajo nos permitió comprender la
importancia de validar los cambios, detectar errores a tiempo y mantener un
proceso de entrega trazable y reproducible.

