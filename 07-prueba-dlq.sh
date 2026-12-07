#!/bin/bash
# UD2 · Paso 7 · Prueba controlada de reintentos, DLQ y reprocesamiento (redrive)
# Requiere consumidor.sh y estado.sh en ~/ud2. Para repetir el fallo, usar la versión del
# consumidor SIN la corrección "tr -dc '0-9'" (la corrección se aplica en 7.5).

cd ~/ud2 && source variables.sh

publicar() {   # uso: publicar <fichero> <productor>
  TIPO=$(jq -r .eventType $1); ID=$(jq -r .eventId $1)
  MID=$(aws sns publish --topic-arn $TOPIC_ARN --message file://$1 \
    --message-attributes "{\"eventType\":{\"DataType\":\"String\",\"StringValue\":\"$TIPO\"},\"producer\":{\"DataType\":\"String\",\"StringValue\":\"$2\"}}" \
    --query MessageId --output text)
  echo "$(date -u +%FT%TZ) | $ID | $TIPO | $2 | SNS MessageId=$MID" | tee -a ~/ud2/registro-publicaciones.txt
}

# 7.2 Publicar un evento con duration no numérico ("3642s")
cat > mensajes/session-finished-erroneo.json <<'EOF'
{"eventId":"evt-9001","eventType":"session.finished","sessionId":"SES-1990","userId":"USR-777","duration":"3642s","region":"us-east-1","timestamp":"2026-12-07T16:00:00Z"}
EOF
cd mensajes && publicar session-finished-erroneo.json api-sesiones && cd ..

# 7.3 Reintentos hasta la DLQ (maxReceiveCount = 3, Visibility Timeout = 30 s)
for i in 1 2 3; do
  ./consumidor.sh facturacion
  echo "--- esperando a que expire el Visibility Timeout (30 s)"; sleep 31
done
./consumidor.sh facturacion        # 4.º intento: ya no lo recibe, está en la DLQ
sleep 5; ./estado.sh               # facturacion-dlq visibles=1

# 7.4 Analizar el mensaje en la DLQ sin ocultarlo
DLQ_FACT_URL=$(aws sqs get-queue-url --queue-name ${P}-facturacion-dlq --query QueueUrl --output text)
aws sqs receive-message --queue-url $DLQ_FACT_URL --visibility-timeout 0 \
  --attribute-names All --message-attribute-names All \
  --query "Messages[0].{Cuerpo:Body,Recepciones:Attributes.ApproximateReceiveCount,eventType:MessageAttributes.eventType.StringValue,producer:MessageAttributes.producer.StringValue}"

# 7.5 Corregir el consumidor y devolver el mensaje a su cola de origen (redrive)
sed -i "s/jq -r .duration)/jq -r .duration | tr -dc '0-9')/" consumidor.sh
grep -n "duration" consumidor.sh                   # debe aparecer el tr -dc '0-9'

aws sqs start-message-move-task --source-arn $DLQ_FACT_ARN
sleep 10
aws sqs list-message-move-tasks --source-arn $DLQ_FACT_ARN \
  --query "Results[0].{Estado:Status,Movidos:ApproximateNumberOfMessagesMoved}"
./estado.sh                                         # el mensaje vuelve a facturacion
./consumidor.sh facturacion                         # 61 min = 6,10 € y se elimina
./estado.sh                                         # todo a 0
