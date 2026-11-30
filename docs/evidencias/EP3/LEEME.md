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
| Grafico generado por la API de CloudWatch con metricas reales | [CPU y memoria](2026-11-30/cloudwatch-metricas-antes-del-fallo.png) |
| 67 pruebas aprobadas; cobertura de los servicios 99,60% | [JUnit local](2026-11-30/pytest-local.xml) y [cobertura](2026-11-30/coverage-local.xml) |

Se reutilizo `LabRole` para los nodos despues de comprobar sus permisos. El
laboratorio rechazo adjuntar nuevas politicas al rol especifico de nodos.
El diagnostico `2026-11-30/diagnostico-verificador-sidecars-nativos.json`
corresponde a una version del verificador que no contaba los sidecars nativos
de Istio: ese defecto se corrigio y la verificacion posterior aprobo. No es una
evidencia de entrega aprobada.

**Pendiente:** capturas de la interfaz de Kiali y de la consola, y la limpieza
verificable del indicador IE6. El analisis tecnico y las conclusiones se
encuentran en el README actualizado. Los recursos siguen
activos y consumen saldo del laboratorio. SQLite usa `emptyDir` en esta
demostracion; sus datos se pierden al recrear el pod de usuarios.
El grafico de CloudWatch se obtuvo por API; no se presenta como captura del navegador.

## Generadas por los scripts

| Archivo | Origen |
| --- | --- |
| `verificacion-<fecha>.json` | `k8s/scripts/08-verificar-entrega.sh` |
| `limpieza-<fecha>.log` | `k8s/scripts/99-limpiar.sh` |

## Capturas de interfaz incorporadas

| Archivo | Indicador | Contenido comprobado |
| --- | --- | --- |
| [01-eks-cluster-activo.png](2026-11-30/capturas/01-eks-cluster-activo.png) | IE1 | Consola EKS: devops-ep3 Activo, Kubernetes 1.36, plataforma eks.19 y rol existente del Lab. |

La imagen fue proporcionada por el integrante durante la recoleccion manual de
capturas y se conserva sin modificaciones. No muestra el estado de los nodos.

## Capturas de interfaz pendientes

| Archivo sugerido | Indicador | Contenido |
| --- | --- | --- |
| `eks-nodos.png` | IE1 | Nodos del cluster en estado Ready. |
| `pods-2-2.png` | IE2 | `kubectl get pods` con todos los pods en `2/2`. |
| `kiali-grafo.png` | IE3 | Grafo de la malla con trafico real. |
| `kiali-latencias.png` | IE3 | Latencia y tasa de error por ruta. |
| `cloudwatch-dashboard.png` | IE4 | CPU y memoria de nodos y pods. |
| `cloudwatch-logs.png` | IE4 | Logs de la aplicacion en CloudWatch Logs. |
| `limpieza-consola.png` | IE6 | Consola sin cluster, balanceadores ni volumenes. |

Las capturas deben corresponder a una ejecucion real del procedimiento descrito
en `docs/EP3_GUIA_DESPLIEGUE.md`.

## Figuras incorporadas al informe

El README contiene cinco figuras trazables a los registros de la ejecucion:

1. [Malla observada](2026-11-30/figuras/01-malla-observada.png), representada desde el JSON de Kiali.
2. [Solicitudes y latencia](2026-11-30/figuras/02-prometheus-trafico-latencia.png), desde Prometheus.
3. [Fallo y recuperacion](2026-11-30/figuras/03-fallo-y-recuperacion.png), desde las muestras HTTP.
4. [Recursos de nodos](2026-11-30/figuras/04-cloudwatch-nodos.png), desde CloudWatch.
5. [Recursos de aplicaciones](2026-11-30/figuras/05-cloudwatch-aplicaciones.png), desde consultas explicitas de ambas API.

La [lectura adicional](2026-11-30/readme/estado-y-metricas.json) conserva el estado
de nodos y pods y las series de CPU y memoria de usuarios y estadisticas. Las
figuras son graficos de datos y no capturas de las consolas.
