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