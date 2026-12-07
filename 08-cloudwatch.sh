#!/bin/bash
# UD2 · Paso 8 · Monitorización con Amazon CloudWatch
# Requisitos: haber ejecutado los scripts 01 a 03 y tener estado.sh y consumidor.sh en ~/ud2
# Ejecutar en AWS CloudShell, región us-east-1

cd ~/ud2 && source variables.sh

publicar() {   # uso: publicar <fichero> <productor>
  TIPO=$(jq -r .eventType $1); ID=$(jq -r .eventId $1)
  MID=$(aws sns publish --topic-arn $TOPIC_ARN --message file://$1 \
    --message-attributes "{\"eventType\":{\"DataType\":\"String\",\"StringValue\":\"$TIPO\"},\"producer\":{\"DataType\":\"String\",\"StringValue\":\"$2\"}}" \
    --query MessageId --output text)
  echo "$(date -u +%FT%TZ) | $ID | $TIPO | $2 | SNS MessageId=$MID" | tee -a ~/ud2/registro-publicaciones.txt
}

# 8.1 Consumidor de facturación detenido: se publican 3 eventos y NO se consumen
for n in 2001 2002 2003; do
  jq -c ".eventId=\"evt-$n\" | .sessionId=\"SES-$n\"" mensajes/session-finished.json > /tmp/evento.json
  publicar /tmp/evento.json api-sesiones
done
sleep 5; ./estado.sh                       # facturacion visibles=3

# 8.2 Alarmas
aws cloudwatch put-metric-alarm --alarm-name cloudgaming-facturacion-dlq-con-mensajes \
  --alarm-description "Hay mensajes fallidos en la DLQ de facturacion" \
  --namespace AWS/SQS --metric-name ApproximateNumberOfMessagesVisible \
  --dimensions Name=QueueName,Value=cloudgaming-facturacion-dlq \
  --statistic Maximum --period 60 --evaluation-periods 1 --threshold 1 \
  --comparison-operator GreaterThanOrEqualToThreshold --treat-missing-data notBreaching

aws cloudwatch put-metric-alarm --alarm-name cloudgaming-facturacion-acumulacion \
  --alarm-description "El mensaje mas antiguo de facturacion supera 3 minutos sin procesar: consumidor detenido o lento" \
  --namespace AWS/SQS --metric-name ApproximateAgeOfOldestMessage \
  --dimensions Name=QueueName,Value=cloudgaming-facturacion \
  --statistic Maximum --period 60 --evaluation-periods 1 --threshold 180 \
  --comparison-operator GreaterThanThreshold --treat-missing-data notBreaching

# Mensaje de prueba en la DLQ para que salte su alarma
DLQ_FACT_URL=$(aws sqs get-queue-url --queue-name ${P}-facturacion-dlq --query QueueUrl --output text)
aws sqs send-message --queue-url $DLQ_FACT_URL --message-body '{"eventId":"evt-prueba-alarma","nota":"mensaje de prueba de la alarma"}'

# 8.3 Esperar unos 5 minutos y comprobar que las dos alarmas están en ALARM
sleep 300
aws cloudwatch describe-alarms --alarm-name-prefix cloudgaming \
  --query "MetricAlarms[].{Alarma:AlarmName,Estado:StateValue,Motivo:StateReason}" --output table

# 8.4 Recuperación: el consumidor vuelve y se descarta el mensaje de prueba de la DLQ
./consumidor.sh facturacion; ./consumidor.sh facturacion; ./consumidor.sh facturacion
aws sqs purge-queue --queue-url $DLQ_FACT_URL
sleep 5; ./estado.sh                       # todo a 0; las alarmas vuelven a OK en unos minutos

# 8.5 Resumen de métricas de las últimas 6 horas
FIN=$(date -u +%FT%TZ); INI=$(date -u -d '-6 hours' +%FT%TZ)
m() { aws cloudwatch get-metric-statistics --namespace $1 --metric-name $2 --dimensions Name=$3,Value=$4 \
      --start-time $INI --end-time $FIN --period 21600 --statistics $5 --query "Datapoints[0].$5" --output text; }
echo "SNS  Publicados ............... $(m AWS/SNS NumberOfMessagesPublished TopicName cloudgaming-sesiones Sum)"
echo "SNS  Entregados ............... $(m AWS/SNS NumberOfNotificationsDelivered TopicName cloudgaming-sesiones Sum)"
echo "SNS  Fallidos ................. $(m AWS/SNS NumberOfNotificationsFailed TopicName cloudgaming-sesiones Sum)"
echo "SNS  Descartados por filtro ... $(m AWS/SNS NumberOfNotificationsFilteredOut-MessageAttributes TopicName cloudgaming-sesiones Sum)"
for Q in facturacion incidencias; do
  echo "SQS  $Q enviados ........ $(m AWS/SQS NumberOfMessagesSent QueueName cloudgaming-$Q Sum)"
  echo "SQS  $Q eliminados ...... $(m AWS/SQS NumberOfMessagesDeleted QueueName cloudgaming-$Q Sum)"
done
echo "SQS  facturacion antigüedad máx (s) $(m AWS/SQS ApproximateAgeOfOldestMessage QueueName cloudgaming-facturacion Maximum)"
