#!/bin/bash
# UD2 · Paso 3 · Política de acceso de cada cola principal
# Permite que SOLO el topic cloudgaming-sesiones envíe mensajes (sqs:SendMessage) a la cola.
# Ejecutar en CloudShell:  source 02-permisos.sh

cd ~/ud2 && source variables.sh
ACCOUNT=$(echo $TOPIC_ARN | cut -d: -f5)

for Q in facturacion incidencias; do
  cat > politica-cola-${Q}.json <<EOF
{
  "Version": "2012-10-17",
  "Id": "${P}-${Q}-policy",
  "Statement": [
    {
      "Sid": "PermitirSoloTopicSesiones",
      "Effect": "Allow",
      "Principal": { "Service": "sns.amazonaws.com" },
      "Action": "sqs:SendMessage",
      "Resource": "arn:aws:sqs:${AWS_REGION}:${ACCOUNT}:${P}-${Q}",
      "Condition": { "ArnEquals": { "aws:SourceArn": "${TOPIC_ARN}" } }
    }
  ]
}
EOF
  # SQS espera la política como texto dentro del atributo Policy
  jq -n --arg p "$(cat politica-cola-${Q}.json)" '{Policy: $p}' > attrs-politica-${Q}.json
  URL=$(aws sqs get-queue-url --queue-name ${P}-${Q} --query QueueUrl --output text)
  aws sqs set-queue-attributes --queue-url $URL --attributes file://attrs-politica-${Q}.json
  echo "Política aplicada a ${P}-${Q}"
done

# Comprobación
aws sqs get-queue-attributes --queue-url $Q_FACT_URL --attribute-names Policy --query Attributes.Policy --output text | jq .
aws sqs get-queue-attributes --queue-url $Q_INC_URL --attribute-names Policy --query Attributes.Policy --output text | jq .
aws sns get-topic-attributes --topic-arn $TOPIC_ARN --query Attributes.Policy --output text | jq .
