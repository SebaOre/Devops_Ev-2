# Evidencias de la EP3

Esta carpeta conserva la evidencia de ejecucion de la evaluacion parcial 3.

## Ejecucion real del 30 de noviembre de 2026

Rama: `ep3/lab-deployment`. Region: `us-east-1`. Cluster: `devops-ep3`.
Imagenes publicadas con la etiqueta `7de8254b2d11284b3ed90fa38a31e13eb97d9023`.

| Comprobacion | Evidencia |
| --- | --- |
| Dos nodos Ready y aplicaciones con proxy en 2/2 | [Verificacion basica](verificacion-20261130-150736.json) |
| Interfaz, Swagger, salud, CRUD y estadisticas por la entrada publica; Kiali accesible | [Pruebas HTTP](2026-11-30/funcionamiento.json) |
| Grafo de Kiali, series Prometheus, CPU/memoria de nodos y pods y eventos de logs | [Observabilidad antes del fallo](2026-11-30/observabilidad-antes-del-fallo.json) |
| Nueva lectura despues de restaurar la ruta: seis nodos en el grafo y datos de CPU, memoria y logs | [Observabilidad posterior](2026-11-30/observabilidad.json) |
| Fallo temporal: 25 HTTP 500 de 160 solicitudes; ruta restaurada y 40 HTTP 200 posteriores | [Prueba controlada](2026-11-30/fallo-controlado.json) |
| 67 pruebas aprobadas; cobertura de los servicios 99,60% | [JUnit local](2026-11-30/pytest-local.xml) y [cobertura](2026-11-30/coverage-local.xml) |

Se reutilizo `LabRole` para los nodos despues de comprobar sus permisos. El
laboratorio rechazo adjuntar nuevas politicas al rol especifico de nodos.
El diagnostico `2026-11-30/diagnostico-verificador-sidecars-nativos.json`
corresponde a una version del verificador que no contaba los sidecars nativos
de Istio: ese defecto se corrigio y la verificacion posterior aprobo. No es una
evidencia de entrega aprobada.

**Cierre verificado:** el entorno de la EP3 fue retirado y se comprobaron los
recursos identificados en el inventario del proyecto. La evidencia original del
despliegue y las once capturas se conservan como registros historicos. SQLite
utilizo `emptyDir` durante la demostracion; no se presenta como persistencia en EKS.

## Generadas por los scripts

| Archivo | Origen |
| --- | --- |
| `verificacion-<fecha>.json` | `k8s/scripts/08-verificar-entrega.sh` |
| `limpieza-<fecha>.log` | `k8s/scripts/99-limpiar.sh` |

## Capturas de interfaz incorporadas

| Archivo | Indicador | Contenido comprobado |
| --- | --- | --- |
| [01-eks-cluster-activo.png](2026-11-30/capturas/01-eks-cluster-activo.png) | IE1 | Consola EKS: devops-ep3 Activo, Kubernetes 1.36, plataforma eks.19 y rol existente del Lab. |
| [02-eks-nodos-preparados.png](2026-11-30/capturas/02-eks-nodos-preparados.png) | IE1 | Dos nodos t3.medium preparados y grupo workers activo. |
| [03-pods-devops-ep3-ejecucion.png](2026-11-30/capturas/03-pods-devops-ep3-ejecucion.png) | IE2 | Cuatro pods del namespace devops-ep3 en ejecucion. |
| [04a-usuarios-contenedor-ejecucion.png](2026-11-30/capturas/04a-usuarios-contenedor-ejecucion.png) | IE2 | Aplicacion usuarios ejecutando la imagen de ECR, puerto 8000 y SQLite en /data. |
| [04b-usuarios-istio-proxy-ejecucion.png](2026-11-30/capturas/04b-usuarios-istio-proxy-ejecucion.png) | IE2 | istio-proxy 1.32.0 en ejecucion como sidecar nativo del pod. |
| [10-kiali-loadbalancer-puerto80.png](2026-11-30/capturas/10-kiali-loadbalancer-puerto80.png) | IE3 | Servicio Kiali de tipo LoadBalancer, puerto 80 y destino 20001. |
| [06-kiali-tasas-latencias-errores.png](2026-11-30/capturas/06-kiali-tasas-latencias-errores.png) | IE3 | Grafo de Kiali con tasas, tiempos de respuesta y errores en una ventana de cinco minutos. |
| [07-cloudwatch-dashboard-cpu-memoria-nodos.png](2026-11-30/capturas/07-cloudwatch-dashboard-cpu-memoria-nodos.png) | IE4 | CPU y memoria de los dos nodos y vista parcial de recursos de aplicaciones. |
| [09-cloudwatch-logs-reinicios-red.png](2026-11-30/capturas/09-cloudwatch-logs-reinicios-red.png) | IE4 | Reinicios, red de nodos y logs HTTP recibidos en CloudWatch. |

| [11-cloudformation-pilas-completas.png](2026-11-30/capturas/11-cloudformation-pilas-completas.png) | IE1 | Pilas del cluster y del grupo de nodos en CREATE_COMPLETE. |
| [08-cloudwatch-cpu-memoria-pods.png](2026-11-30/capturas/08-cloudwatch-cpu-memoria-pods.png) | IE4 | CPU y memoria de estadisticas, generador-trafico y usuarios con sus leyendas. |

Las once imagenes fueron proporcionadas por el integrante durante la recoleccion
manual y se conservan sin modificaciones. Sus hashes figuran en
[capturas/SHA256SUMS.txt](2026-11-30/capturas/SHA256SUMS.txt). La numeracion de los
archivos conserva el orden de recoleccion; los pies del README siguen el orden de lectura.

La tabla de pods de la consola muestra el estado de ejecucion, no la columna
`2/2`. Ese conteo se acredita mediante el JSON de verificacion y se complementa
con las capturas de la aplicacion y su proxy. Las ventanas de las capturas
manuales son distintas de las consultas de API y de la prueba de fallo; sus
porcentajes y tiempos no deben equipararse.

## Limpieza final verificada

Fecha de comprobacion: **30-11-2026 a las 17:43:59 (UTC-03:00)**. Region: `us-east-1`.
Cuenta: `431002671892`. VPC del proyecto: `vpc-0917111d046f97b7e`.

- [Inventario anterior](limpieza/20261130T202647Z/antes.json).
- [Inventario posterior](limpieza/20261130T202647Z/despues.json).
- [Resultado: passed, sin recursos pendientes dentro del alcance](limpieza/20261130T202647Z/resultado.json).
- [Registro de los comandos y sus resultados](limpieza/20261130T202647Z/ejecucion.log).
- [Procedimiento ejecutado](limpieza/20261130T202647Z/procedimiento-ejecutado.py).
- [Hashes SHA-256](limpieza/20261130T202647Z/SHA256SUMS.txt).

Se verificaron EKS, nodos, EBS, ambos tipos de balanceadores, VPC e interfaces,
pilas de CloudFormation, repositorios ECR, dashboard y logs de la EP3. Los roles
IAM compartidos del Lab se conservaron. No se afirma una limpieza de toda la
cuenta ni un costo final calculado.
El registro inicial conserva una incidencia de codificacion al imprimir la salida
de `eksctl`. La ejecucion se reanudo y el resultado final se verifico por API.

## Procedencia de las imagenes

El README utiliza exclusivamente las capturas de interfaz proporcionadas durante
la recoleccion manual. Se retiraron las cinco visualizaciones reconstruidas;
los JSON y logs originales permanecen disponibles como respaldo. Los conteos de
la prueba HTTP y de las pruebas locales remiten a sus registros originales.
