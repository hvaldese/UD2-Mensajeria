

ud2 $ for i in 1 2 3; do
>   ./consumidor.sh facturacion
>   echo "--- esperando a que expire el Visibility Timeout (30 s)"; sleep 31
> done

[facturacion] Recibido evt-9001 (recepción nº 1): {"eventId":"evt-9001","eventType":"session.finished","sessionId":"SES-1990","userId":"USR-777","duration":"3642s","region":"us-east-1","timestamp":"2026-12-07T16:00:00Z"}
[facturacion] ERROR al procesar evt-9001: duration='3642s' no es un número de segundos -> NO se elimina
--- esperando a que expire el Visibility Timeout (30 s)
[facturacion] Recibido evt-9001 (recepción nº 2): {"eventId":"evt-9001","eventType":"session.finished","sessionId":"SES-1990","userId":"USR-777","duration":"3642s","region":"us-east-1","timestamp":"2026-12-07T16:00:00Z"}
[facturacion] ERROR al procesar evt-9001: duration='3642s' no es un número de segundos -> NO se elimina
--- esperando a que expire el Visibility Timeout (30 s)
[facturacion] Recibido evt-9001 (recepción nº 3): {"eventId":"evt-9001","eventType":"session.finished","sessionId":"SES-1990","userId":"USR-777","duration":"3642s","region":"us-east-1","timestamp":"2026-12-07T16:00:00Z"}
[facturacion] ERROR al procesar evt-9001: duration='3642s' no es un número de segundos -> NO se elimina
--- esperando a que expire el Visibility Timeout (30 s)
ud2 $ ./consumidor.sh facturacion        # 4.º intento: ya no lo recibe
[facturacion] No hay mensajes visibles
ud2 $ sleep 5; ./estado.sh
facturacion      visibles=1  en procesamiento=0
incidencias      visibles=0  en procesamiento=0
facturacion-dlq  visibles=1  en procesamiento=0
incidencias-dlq  visibles=0  en procesamiento=0

#----------------------------------------------------------------------

ud2 $ DLQ_FACT_URL=$(aws sqs get-queue-url --queue-name ${P}-facturacion-dlq --query QueueUrl --output text)
ud2 $ aws sqs receive-message --queue-url $DLQ_FACT_URL --visibility-timeout 0 \
>   --attribute-names All --message-attribute-names All \
>   --query "Messages[0].{Cuerpo:Body,Recepciones:Attributes.ApproximateReceiveCount,eventType:MessageAttributes.eventType.StringValue,producer:MessageAttributes.producer.StringValue}"
{
    "Cuerpo": "{\"eventId\":\"evt-9001\",\"eventType\":\"session.finished\",\"sessionId\":\"SES-1990\",\"userId\":\"USR-777\",\"duration\":\"3642s\",\"region\":\"us-east-1\",\"timestamp\":\"2026-12-07T16:00:00Z\"}\n",
    "Recepciones": "4",
    "eventType": "session.finished",
    "producer": "api-sesiones"
}

#----------------------------------------------------------------------

ud2 $ sed -i "s/jq -r .duration)/jq -r .duration | tr -dc '0-9')/" consumidor.sh
ud2 $ grep -n "duration" consumidor.sh                   # debe aparecer el tr -dc '0-9'
17:    DUR=$(echo "$BODY" | jq -r .duration | tr -dc '0-9')
19:      echo "[$Q] ERROR al procesar $EID: duration='$DUR' no es un número de segundos -> NO se elimina"; exit 1
ud2 $ 
ud2 $ aws sqs start-message-move-task --source-arn $DLQ_FACT_ARN
{
    "TaskHandle": "eyJ0YXNrSWQiOiIyMmRhYmZiMC04MmI1LTRiNTMtYjM3OC1jN2Q3N2VjYzRiNjQiLCJzb3VyY2VBcm4iOiJhcm46YXdzOnNxczp1cy1lYXN0LTE6MjA4OTY2MjY1MTc5OmNsb3VkZ2FtaW5nLWZhY3R1cmFjaW9uLWRscSJ9"
}
ud2 $ sleep 10
ud2 $ aws sqs list-message-move-tasks --source-arn $DLQ_FACT_ARN \
>   --query "Results[0].{Estado:Status,Movidos:ApproximateNumberOfMessagesMoved}"
{
    "Estado": "COMPLETED",
    "Movidos": 1
}
ud2 $ ./estado.sh                                         # el mensaje vuelve a facturacion
facturacion      visibles=0  en procesamiento=0
incidencias      visibles=0  en procesamiento=0
facturacion-dlq  visibles=0  en procesamiento=0
incidencias-dlq  visibles=0  en procesamiento=0
ud2 $ ./consumidor.sh facturacion                          # ahora sí: 61 min = 6,10 € y se elimina
[facturacion] Recibido evt-9001 (recepción nº 1): {"eventId":"evt-9001","eventType":"session.finished","sessionId":"SES-1990","userId":"USR-777","duration":"3642s","region":"us-east-1","timestamp":"2026-12-07T16:00:00Z"}
[facturacion] Procesado: 61 min x 0,10 €/min = 6.10 €
[facturacion] Mensaje eliminado de la cola
ud2 $ ./estado.sh                                         # todo a 0
facturacion      visibles=0  en procesamiento=0
incidencias      visibles=0  en procesamiento=0
facturacion-dlq  visibles=1  en procesamiento=0
incidencias-dlq  visibles=0  en procesamiento=0
