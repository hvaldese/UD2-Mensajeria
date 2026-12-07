#!/bin/bash
# UD2 · Estado de las colas: mensajes visibles y en procesamiento (métricas aproximadas)
# En CloudShell se copia como ~/ud2/estado.sh

source ~/ud2/variables.sh
for Q in facturacion incidencias facturacion-dlq incidencias-dlq; do
  U=$(aws sqs get-queue-url --queue-name ${P}-$Q --query QueueUrl --output text)
  aws sqs get-queue-attributes --queue-url $U --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible \
    --query "[Attributes.ApproximateNumberOfMessages, Attributes.ApproximateNumberOfMessagesNotVisible]" --output text \
    | awk -v q=$Q '{printf "%-16s visibles=%s  en procesamiento=%s\n", q, $1, $2}'
done
