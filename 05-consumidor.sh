#!/bin/bash
# UD2 · Pasos 6 y 7 · Consumidor idempotente de las colas SQS (versión final corregida)
# uso: ./consumidor.sh <facturacion|incidencias> [--no-borrar]
#   Recibe 1 mensaje, comprueba si su eventId ya se procesó (duplicado), lo procesa y lo elimina.
#   --no-borrar simula un consumidor que falla antes de eliminar el mensaje.
# En CloudShell se copia como ~/ud2/consumidor.sh

source ~/ud2/variables.sh
Q=$1; URL=$(aws sqs get-queue-url --queue-name ${P}-$Q --query QueueUrl --output text)
REG=~/ud2/procesados-$Q.txt; touch $REG
R=$(aws sqs receive-message --queue-url $URL --max-number-of-messages 1 --wait-time-seconds 5 \
     --message-attribute-names All --attribute-names ApproximateReceiveCount)
if [ -z "$R" ]; then echo "[$Q] No hay mensajes visibles"; exit 0; fi
BODY=$(echo "$R" | jq -r '.Messages[0].Body'); RH=$(echo "$R" | jq -r '.Messages[0].ReceiptHandle')
EID=$(echo "$BODY" | jq -r .eventId); N=$(echo "$R" | jq -r '.Messages[0].Attributes.ApproximateReceiveCount')
echo "[$Q] Recibido $EID (recepción nº $N): $BODY"
if [ "$2" = "--no-borrar" ]; then echo "[$Q] El consumidor NO elimina el mensaje (simulación de fallo)"; exit 0; fi
if grep -qx "$EID" $REG; then
  echo "[$Q] $EID ya estaba procesado -> duplicado, se elimina sin volver a procesarlo"
else
  if [ "$Q" = facturacion ]; then
    # Corrección tras la prueba de la DLQ: se aceptan valores con unidad ("3642s") quedándose con los dígitos
    DUR=$(echo "$BODY" | jq -r .duration | tr -dc '0-9')
    if ! [[ "$DUR" =~ ^[0-9]+$ ]]; then
      echo "[$Q] ERROR al procesar $EID: duration='$DUR' no es un número de segundos -> NO se elimina"; exit 1
    fi
    MIN=$(( (DUR+59)/60 ))
    echo "[$Q] Procesado: $MIN min x 0,10 €/min = $(awk "BEGIN{printf \"%.2f\", $MIN*0.10}") €"
  else
    echo "[$Q] Procesado: incidencia $(echo "$BODY" | jq -r .errorCode) registrada para $(echo "$BODY" | jq -r .sessionId)"
  fi
  echo "$EID" >> $REG
fi
aws sqs delete-message --queue-url $URL --receipt-handle "$RH" && echo "[$Q] Mensaje eliminado de la cola"
