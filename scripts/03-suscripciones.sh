#!/bin/bash
# UD2 · Paso 4 · Suscripciones SNS -> SQS con Filter Policy y Raw Message Delivery
# Requiere haber aplicado antes las políticas de 02-permisos.sh
# Ejecutar en CloudShell:  source 03-suscripciones.sh

cd ~/ud2 && source variables.sh
ACCOUNT=$(echo $TOPIC_ARN | cut -d: -f5)

echo '{"eventType":["session.finished"]}' > filtro-facturacion.json
echo '{"eventType":["session.failed"]}'   > filtro-incidencias.json

for Q in facturacion incidencias; do
  jq -n --arg f "$(cat filtro-${Q}.json)" \
    '{RawMessageDelivery:"true", FilterPolicyScope:"MessageAttributes", FilterPolicy:$f}' > attrs-sub-${Q}.json
  SUB=$(aws sns subscribe --topic-arn $TOPIC_ARN --protocol sqs \
    --notification-endpoint arn:aws:sqs:${AWS_REGION}:${ACCOUNT}:${P}-${Q} \
    --attributes file://attrs-sub-${Q}.json \
    --return-subscription-arn --query SubscriptionArn --output text)
  echo "export SUB_$(echo $Q | tr a-z A-Z)=$SUB" >> variables.sh
  echo "$Q -> $SUB"
done

# Comprobación: PendingConfirmation=false, Raw=true y el filtro de cada cola
source variables.sh
aws sns list-subscriptions-by-topic --topic-arn $TOPIC_ARN --output table
for S in $SUB_FACTURACION $SUB_INCIDENCIAS; do
  aws sns get-subscription-attributes --subscription-arn $S \
    --query "Attributes.{Cola:Endpoint,Pendiente:PendingConfirmation,Raw:RawMessageDelivery,Ambito:FilterPolicyScope,Filtro:FilterPolicy}" --output table
done
