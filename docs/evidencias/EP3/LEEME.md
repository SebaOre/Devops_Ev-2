# Evidencias de la EP3

Esta carpeta conserva la evidencia de ejecucion de la evaluacion parcial 3.

## Generadas por los scripts

| Archivo | Origen |
| --- | --- |
| `verificacion-<fecha>.json` | `k8s/scripts/08-verificar-entrega.sh` |
| `limpieza-<fecha>.log` | `k8s/scripts/99-limpiar.sh` |

## Capturas que debe agregar el equipo

| Archivo sugerido | Indicador | Contenido |
| --- | --- | --- |
| `eks-cluster.png` | IE1 | Salida de `eksctl get cluster` y nodos `Ready`. |
| `pods-2-2.png` | IE2 | `kubectl get pods` con todos los pods en `2/2`. |
| `kiali-grafo.png` | IE3 | Grafo de la malla con trafico real. |
| `kiali-latencias.png` | IE3 | Latencia y tasa de error por ruta. |
| `cloudwatch-dashboard.png` | IE4 | CPU y memoria de nodos y pods. |
| `cloudwatch-logs.png` | IE4 | Logs de la aplicacion en CloudWatch Logs. |
| `limpieza-consola.png` | IE6 | Consola sin cluster, balanceadores ni volumenes. |

Las capturas deben corresponder a una ejecucion real del procedimiento descrito
en `docs/EP3_GUIA_DESPLIEGUE.md`.
