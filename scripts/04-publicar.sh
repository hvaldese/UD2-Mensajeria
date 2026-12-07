#!/bin/bash
# UD2 · Paso 5 · Publicación de eventos en el topic simulando los dos productores
# Requiere los mensajes de ejemplo en ~/ud2/mensajes
# Ejecutar en CloudShell:  source 04-publicar.sh   (deja definida la función publicar)

source ~/ud2/variables.sh

publicar() {   # uso: publicar <fichero> <productor>
  TIPO=$(jq -r .eventType $1); ID=$(jq -r .eventId $1)
  MID=$(aws sns publish --topic-arn $TOPIC_ARN --message file://$1 \
    --message-attributes "{\"eventType\":{\"DataType\":\"String\",\"StringValue\":\"$TIPO\"},\"producer\":{\"DataType\":\"String\",\"StringValue\":\"$2\"}}" \
    --query MessageId --output text)
  echo "$(date -u +%FT%TZ) | $ID | $TIPO | $2 | SNS MessageId=$MID" | tee -a ~/ud2/registro-publicaciones.txt
}

cd ~/ud2/mensajes
publicar session-started.json  api-sesiones
publicar session-finished.json api-sesiones
publicar session-failed.json   monitorizacion
cd ~/ud2

# Comprobación: cuántos mensajes hay en cada cola (sin leerlos)
sleep 5
for Q in facturacion incidencias facturacion-dlq incidencias-dlq; do
  U=$(aws sqs get-queue-url --queue-name ${P}-$Q --query QueueUrl --output text)
  echo "$Q: $(aws sqs get-queue-attributes --queue-url $U --attribute-names ApproximateNumberOfMessages --query Attributes.ApproximateNumberOfMessages --output text)"
done
