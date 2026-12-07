# UD2 · Mensajería asíncrona con Amazon SNS y Amazon SQS

Proyecto M02 del módulo 5164 – Despliegue de servicios administrados en la nube · **RA2**
**Equipo 4:** Héctor Valdés Escobar · Daniel Ángel Deac · Óscar Sánchez Martín · Alejandra Varona Gaviria · Pau Valls Gómez

Arquitectura orientada a eventos para la plataforma de juego remoto CloudGaming. Los eventos de sesión
(`session.started`, `session.finished`, `session.failed`) se publican en un topic SNS, que los reparte
mediante Filter Policies a una cola SQS de facturación y a otra de incidencias. Cada cola tiene su DLQ,
y CloudWatch monitoriza el topic y las colas.

![Arquitectura](documentacion/arquitectura.png)

## Recursos

| Recurso | Nombre | Configuración |
|---|---|---|
| Topic SNS | `cloudgaming-sesiones` | Standard |
| Cola de facturación | `cloudgaming-facturacion` | Filtro `session.finished`, VisibilityTimeout 30 s, retención 4 días, long polling 20 s |
| Cola de incidencias | `cloudgaming-incidencias` | Filtro `session.failed`, misma configuración |
| DLQ | `cloudgaming-facturacion-dlq`, `cloudgaming-incidencias-dlq` | Retención 14 días, maxReceiveCount = 3 |
| Alarmas | `cloudgaming-facturacion-dlq-con-mensajes`, `cloudgaming-facturacion-acumulacion` | Mensajes en la DLQ y antigüedad > 180 s |

## Requisitos

- AWS Academy Learner Lab, región **us-east-1**.
- AWS CloudShell (incluye AWS CLI v2 y `jq`).
- No se crean usuarios, grupos ni roles IAM: se usa el rol del laboratorio.

## Estructura

```
UD2-Mensajeria/
├── configuracion/
│   ├── filtros/        Filter Policies de las suscripciones
│   └── politicas/      Atributos de cola (Redrive Policy) y políticas de acceso, con <ACCOUNT_ID>
├── mensajes/           Eventos de ejemplo y mensaje erróneo de la prueba DLQ
├── scripts/            01 a 08, en orden de ejecución
├── documentacion/      Diagrama de arquitectura y memoria en PDF
└── evidencias/         Capturas
```

## Despliegue

Desde CloudShell, en us-east-1:

```bash
cd ~ && git clone https://github.com/hvaldese/UD2-Mensajeria.git
R=~/UD2-Mensajeria

source $R/scripts/01-aprovisionamiento.sh   # topic, DLQ y colas con Redrive Policy; crea ~/ud2/variables.sh
source $R/scripts/02-permisos.sh            # política de acceso de cada cola (solo el topic puede escribir)
source $R/scripts/03-suscripciones.sh       # suscripciones con Filter Policy y Raw Message Delivery

cp -r $R/mensajes ~/ud2/
cp $R/scripts/05-consumidor.sh ~/ud2/consumidor.sh
cp $R/scripts/06-estado.sh ~/ud2/estado.sh
chmod +x ~/ud2/*.sh
```

El orden importa: las DLQ antes que las colas principales, y las políticas antes que las suscripciones.
Los scripts obtienen el número de cuenta del ARN del topic, así que funcionan en cualquier cuenta.

## Uso y verificación

```bash
source $R/scripts/04-publicar.sh      # publica un evento de cada tipo y muestra el recuento por cola
cd ~/ud2
./estado.sh                           # facturación 1, incidencias 1, DLQ 0
./consumidor.sh facturacion           # recibe, procesa y elimina
./consumidor.sh incidencias
./consumidor.sh facturacion --no-borrar   # simula un fallo: el mensaje reaparece a los 30 s
```

Resultado esperado: `session.finished` llega solo a facturación, `session.failed` solo a incidencias
y `session.started` a ninguna cola.

- Prueba de reintentos, DLQ y redrive: `bash $R/scripts/07-prueba-dlq.sh`
- Alarmas y métricas de CloudWatch: `bash $R/scripts/08-cloudwatch.sh`

Las métricas `ApproximateNumberOf*` de SQS tardan unos segundos en actualizarse.

## Actualizar

- Cambiar un filtro sin tocar productores ni colas:
  `aws sns set-subscription-attributes --subscription-arn $SUB_FACTURACION --attribute-name FilterPolicy --attribute-value '{"eventType":["session.finished","session.started"]}'`
- Cambiar parámetros de una cola: `aws sqs set-queue-attributes --queue-url $Q_FACT_URL --attributes VisibilityTimeout=60`

## Eliminar los recursos

```bash
source ~/ud2/variables.sh
for S in $SUB_FACTURACION $SUB_INCIDENCIAS; do aws sns unsubscribe --subscription-arn $S; done
aws sns delete-topic --topic-arn $TOPIC_ARN
for Q in facturacion incidencias facturacion-dlq incidencias-dlq; do
  aws sqs delete-queue --queue-url $(aws sqs get-queue-url --queue-name cloudgaming-$Q --query QueueUrl --output text)
done
aws cloudwatch delete-alarms --alarm-names cloudgaming-facturacion-dlq-con-mensajes cloudgaming-facturacion-acumulacion
aws sqs list-queues --queue-name-prefix cloudgaming   # no debe devolver nada
```

Antes de borrar, revisa que no queden mensajes pendientes de analizar en las DLQ: se eliminan con la cola.

## Seguridad

- Sin claves, tokens ni credenciales en el repositorio; el número de cuenta aparece como `<ACCOUNT_ID>`.
- Cada cola solo acepta `sqs:SendMessage` de `sns.amazonaws.com` y solo desde el topic `cloudgaming-sesiones` (condición `aws:SourceArn`).
- Cifrado en reposo SSE-SQS en todas las colas.

## Uso de IA

Se ha utilizado Claude (Anthropic) como apoyo para preparar los comandos, los scripts y la documentación.
El equipo ejecutó cada paso en Learner Lab y comprobó los resultados (publicación, filtrado, consumo, DLQ y métricas).
