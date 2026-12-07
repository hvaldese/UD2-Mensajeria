source ~/ud2/variables.sh
publicar() {   # uso: publicar <fichero> <productor>
  TIPO=$(jq -r .eventType $1); ID=$(jq -r .eventId $1)
  MID=$(aws sns publish --topic-arn $TOPIC_ARN --message file://$1 \
    --message-attributes "{\"eventType\":{\"DataType\":\"String\",\"StringValue\":\"$TIPO\"},\"producer\":{\"DataType\":\"String\",\"StringValue\":\"$2\"}}" \
    --query MessageId --output text)
  echo "$(date -u +%FT%TZ) | $ID | $TIPO | $2 | SNS MessageId=$MID" | tee -a ~/ud2/registro-publicaciones.txt
}
publicar session-started.json  api-sesiones
publicar session-finished.json api-sesiones
publicar session-failed.json   monitorizacion