# EP3 - Guia de despliegue y evidencia

Procedimiento completo para desplegar la aplicacion de dos microservicios en
EKS con Istio, Kiali, Prometheus y CloudWatch, y para dejar la evidencia que
exige la pauta.

La explicacion de la arquitectura esta en
[EP3_ARQUITECTURA_OBSERVABILIDAD.md](EP3_ARQUITECTURA_OBSERVABILIDAD.md).

## 0. Requisitos

| Requisito | Detalle |
| --- | --- |
| AWS Academy Learner Lab | Sesion iniciada y credenciales vigentes (caducan cada pocas horas). |
| Region | `us-east-1` por defecto; se puede cambiar en `k8s/ep3.env`. |
| Herramientas | `aws`, `kubectl`, `eksctl`, `istioctl`, `docker` y Python 3.11 o posterior. |
| Shell | Git Bash en Windows, o Bash en Linux y macOS. |
| Cuota | Dos nodos `t3.medium` (4 vCPU en total) mas los pods de la malla. |

Las credenciales del Learner Lab se copian desde **AWS Details** a
`~/.aws/credentials`, incluyendo `aws_session_token`. La region se define con:

```bash
aws configure set region us-east-1
aws sts get-caller-identity
```

La segunda orden debe devolver la cuenta del laboratorio. Si falla, la sesion
del laboratorio esta vencida y hay que renovarla.

## 1. Configuracion local

```bash
cp k8s/ep3.env.example k8s/ep3.env
```

`k8s/ep3.env` no se versiona. Solo es necesario ajustar la region o los roles si
el laboratorio usa nombres distintos.

Instalar o comprobar las herramientas:

```bash
bash k8s/scripts/01-instalar-herramientas.sh
```

El script instala `eksctl` e `istioctl` en `~/.local/bin` si faltan y muestra el
estado de `aws`, `kubectl` y `docker`.

La configuracion usa Kubernetes 1.36, Istio 1.32.0 y eksctl 0.232.0.
Las variables `EKS_VERSION`, `ISTIO_VERSION` y `EKSCTL_VERSION` permiten fijarlas
en `k8s/ep3.env`. Se verifico la compatibilidad el 30 de noviembre de 2026
contra las [versiones de EKS](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html)
y la [matriz de soporte de Istio](https://istio.io/latest/docs/releases/supported-releases/).
El instalador admite `EP3_BIN_DIR` para guardar las herramientas en otra carpeta.

Antes de instalar observabilidad, comprobar que el rol de nodos tenga
`CloudWatchAgentServerPolicy` o permisos equivalentes para metricas y logs.
Los roles especificos de EKS del Learner Lab pueden incluir solamente EKS y ECR.
Si el laboratorio impide adjuntar politicas y `LabRole` ya tiene esos permisos,
se puede indicar su ARN en `LAB_NODE_ROLE_ARN`. Validar previamente sus permisos
de EKS, red, ECR y CloudWatch; no crear un rol nuevo ni ampliar sus politicas.

## 2. Crear el cluster EKS (IE1)

```bash
bash k8s/scripts/02-crear-cluster.sh
```

El script detecta la cuenta, busca los roles existentes del Learner Lab
(`LabEksClusterRole` y `LabEksNodeRole`, con `LabRole` como respaldo), renderiza
`k8s/cluster/eksctl-cluster.yaml` en `tmp/ep3/cluster/` y crea el cluster.

No se crean roles IAM nuevos. Si el laboratorio solo expone `LabRole`, se usa
ese mismo rol para el plano de control y para los nodos.

El grupo tiene dos nodos `t3.medium` como minimo y maximo. Usa subredes publicas
y desactiva el NAT Gateway, que no se necesita para esos nodos.
El paso 2 tambien puede reanudarse si ya existe el plano de control y falta
el grupo `workers`; espera a que ambos esten activos antes de consultar nodos.

Verificacion:

```bash
eksctl get cluster --region us-east-1
kubectl get nodes -o wide
```

Los dos nodos deben aparecer con estado `Ready`. La creacion tarda entre 10 y
20 minutos.

## 3. Publicar las imagenes en ECR

```bash
bash k8s/scripts/03-publicar-imagenes.sh
```

El script crea los repositorios `devops-ep3/usuarios` y `devops-ep3/estadisticas`,
compila para `linux/amd64`, autentica Docker contra ECR y publica las imagenes
con la etiqueta del commit (`IMAGE_TAG`).

Los Dockerfile están en `services/usuarios/Dockerfile` y
`services/estadisticas/Dockerfile`. Ambas imágenes se construyen con la raíz
del repositorio como contexto; la de usuarios incluye también `frontend/`.
Los nombres de las imágenes y de los servicios Kubernetes se mantienen.

## 4. Instalar Istio (IE2)

```bash
bash k8s/scripts/04-instalar-istio.sh
```

Instala el perfil `demo` de Istio con los access logs en stdout. El namespace
`devops-ep3` ya declara `istio-injection: enabled`, por lo que cada pod recibe su
sidecar al desplegarse.

## 5. Desplegar la aplicacion

```bash
bash k8s/scripts/05-desplegar-aplicacion.sh
```

El script renderiza los manifiestos con el registro ECR real, elige el overlay
`ebs` si el driver EBS CSI esta disponible o `efimero` si no lo esta, aplica la
aplicacion y el enrutamiento de Istio, y espera el despliegue.

Comprobacion obligatoria del indicador IE2:

```bash
kubectl -n devops-ep3 get pods
```

Todos los pods deben mostrar `2/2` en la columna `READY` (contenedor + sidecar).

```bash
kubectl -n devops-ep3 get gateway,virtualservice,destinationrule,peerauthentication
kubectl -n istio-system get svc istio-ingressgateway
```

La direccion `http://<host-del-ingress>/` abre la interfaz y
`http://<host-del-ingress>/stats` devuelve las estadisticas.

## 6. Instalar la observabilidad (IE3 e IE4)

```bash
bash k8s/scripts/06-instalar-observabilidad.sh
```

El script:

1. instala Prometheus y Kiali desde los addons de Istio;
2. cambia el `Service` de Kiali a `LoadBalancer`;
3. instala CloudWatch Container Insights con el agente y Fluent Bit;
4. crea el dashboard `DevOps-EP3-devops-ep3` en CloudWatch.

Al finalizar imprime la URL de Kiali y la del dashboard. Si Kiali solicita
credenciales, se genera un token temporal con:

```bash
kubectl -n istio-system create token kiali
```

## 7. Generar trafico y observar (IE3 e IE4)

```bash
bash k8s/scripts/07-generar-trafico.sh
```

El generador corre dentro de la malla, por lo que el trafico es mTLS y aparece
como un nodo adicional en Kiali.

En Kiali revisar:

- **Graph**: nodos `usuarios`, `estadisticas` y `generador-trafico`, con trafico
  entrante y saliente.
- **Traffic**: solicitudes por segundo, porcentaje de error y latencia p95.
- **Workloads**: salud de cada deployment y version desplegada.

Para demostrar la deteccion de anomalias se puede aplicar el manifiesto
opcional, observar el aumento de errores y luego retirarlo:

```bash
kubectl apply -f k8s/istio/opcional-fallo.yaml
# observar 5 minutos en Kiali
kubectl apply -f k8s/istio/virtualservice.yaml
```

En CloudWatch revisar el dashboard `DevOps-EP3-devops-ep3`:

- CPU y memoria por nodo y por pod.
- Reinicios de contenedores.
- Red de los nodos.
- Widget de logs con los ultimos registros de la aplicacion.

Los grupos de logs son `/aws/containerinsights/devops-ep3/performance` y
`/aws/containerinsights/devops-ep3/application`.

## 8. Registrar la evidencia

```bash
bash k8s/scripts/08-verificar-entrega.sh
```

Genera `docs/evidencias/EP3/verificacion-<fecha>.json` con el estado de nodos,
pods, URLs, grupos de logs y dashboards. El script termina con codigo 1 si algun
pod no esta `2/2`, de modo que la evidencia no se registra en un estado
incompleto.

Capturas que conviene agregar en `docs/evidencias/EP3/`:

| Archivo sugerido | Contenido |
| --- | --- |
| `kiali-grafo.png` | Grafo de la malla con trafico y latencias. |
| `kiali-workloads.png` | Workloads con estado y version. |
| `cloudwatch-dashboard.png` | Dashboard con CPU y memoria. |
| `cloudwatch-logs.png` | Consulta de logs de la aplicacion. |
| `pods-2-2.png` | Salida de `kubectl get pods` con todos los pods `2/2`. |

## 9. Limpieza y control de costos (IE6)

```bash
bash k8s/scripts/99-limpiar.sh --si
```

El script elimina la aplicacion, Istio, Kiali, Prometheus, Container Insights y
el cluster, y deja un registro en `docs/evidencias/EP3/limpieza-<fecha>.log`.
Al final consulta los balanceadores, volumenes y clusters que quedan en la
cuenta.

Para eliminar tambien los repositorios ECR:

```bash
bash k8s/scripts/99-limpiar.sh --si --borrar-ecr
```

El registro de limpieza es la evidencia del indicador IE6.

## 10. Problemas frecuentes

| Sintoma | Causa probable | Solucion |
| --- | --- | --- |
| `InvalidClientTokenId` | Credenciales del laboratorio vencidas. | Renovar las credenciales desde AWS Details. |
| `eksctl` falla al crear roles | El laboratorio no permite crear IAM. | Verificar que `k8s/ep3.env` apunte a los roles existentes. |
| Nodos en `NotReady` | Falta de cuota o subredes sin salida. | Revisar `kubectl describe node` y la cuota de vCPU. |
| `ImagePullBackOff` | Imagen mal etiquetada o ECR sin permisos. | Revisar `IMAGE_TAG` y repetir el paso 3. |
| PVC en `Pending` | No hay driver EBS CSI. | Usar el overlay `efimero` (el script lo elige solo). |
| Pods en `1/2` | El sidecar no se inyecto. | Confirmar la etiqueta `istio-injection=enabled` y recrear el pod. |
| Kiali pide token | El addon no quedo con autenticacion anonima. | `kubectl -n istio-system create token kiali`. |
| El balanceador no obtiene hostname | Subredes publicas o cuota de ELB. | Revisar `kubectl -n istio-system describe svc`. |
| CloudWatch sin datos | El rol de nodo no permite CloudWatch. | Revisar los logs del DaemonSet en `amazon-cloudwatch`. |
| Pods `Pending` por memoria | Nodos pequenos para toda la malla. | Aumentar `maxSize` del nodegroup a 3 y escalar. |
