#!/bin/bash
# UD2 · Paso 2 · Aprovisionamiento del topic SNS, las DLQ y las colas SQS
# Ejecutar en AWS CloudShell, región us-east-1:  source 01-aprovisionamiento.sh
# Orden: primero las DLQ y después las colas principales, porque la Redrive Policy
# de cada cola principal necesita el ARN de su DLQ.

# 2.1 Preparar CloudShell
mkdir -p ~/ud2 && cd ~/ud2
export AWS_REGION=us-east-1
P=cloudgaming

# 2.2 Topic SNS (Standard por defecto)
TOPIC_ARN=$(aws sns create-topic --name ${P}-sesiones \
  --tags Key=Proyecto,Value=CloudGaming Key=Equipo,Value=Equipo4 Key=Unidad,Value=UD2 \
  --query TopicArn --output text)
echo $TOPIC_ARN

# 2.3 Las dos DLQ (retención 14 días)
for Q in facturacion incidencias; do
  aws sqs create-queue --queue-name ${P}-${Q}-dlq \
    --attributes MessageRetentionPeriod=1209600 \
    --tags Proyecto=CloudGaming,Equipo=Equipo4,Unidad=UD2
done

DLQ_FACT_ARN=$(aws sqs get-queue-attributes --queue-url $(aws sqs get-queue-url --queue-name ${P}-facturacion-dlq --query QueueUrl --output text) --attribute-names QueueArn --query Attributes.QueueArn --output text)
DLQ_INC_ARN=$(aws sqs get-queue-attributes --queue-url $(aws sqs get-queue-url --queue-name ${P}-incidencias-dlq --query QueueUrl --output text) --attribute-names QueueArn --query Attributes.QueueArn --output text)
echo $DLQ_FACT_ARN; echo $DLQ_INC_ARN

# 2.4 Las dos colas principales, con su Redrive Policy
for Q in facturacion incidencias; do
  [ "$Q" = facturacion ] && DLQ=$DLQ_FACT_ARN || DLQ=$DLQ_INC_ARN
  cat > attrs-${Q}.json <<EOF
{
  "VisibilityTimeout": "30",
  "MessageRetentionPeriod": "345600",
  "ReceiveMessageWaitTimeSeconds": "20",
  "RedrivePolicy": "{\"deadLetterTargetArn\":\"$DLQ\",\"maxReceiveCount\":\"3\"}"
}
EOF
  aws sqs create-queue --queue-name ${P}-${Q} \
    --attributes file://attrs-${Q}.json \
    --tags Proyecto=CloudGaming,Equipo=Equipo4,Unidad=UD2
done

# 2.5 Guardar las variables (si CloudShell se reinicia: source ~/ud2/variables.sh)
cat > ~/ud2/variables.sh <<EOF
export AWS_REGION=us-east-1
export P=cloudgaming
export TOPIC_ARN=$TOPIC_ARN
export Q_FACT_URL=$(aws sqs get-queue-url --queue-name ${P}-facturacion --query QueueUrl --output text)
export Q_INC_URL=$(aws sqs get-queue-url --queue-name ${P}-incidencias --query QueueUrl --output text)
export DLQ_FACT_ARN=$DLQ_FACT_ARN
export DLQ_INC_ARN=$DLQ_INC_ARN
EOF
source ~/ud2/variables.sh

# 2.6 Comprobación
aws sns list-topics --query "Topics[?contains(TopicArn,'cloudgaming')]" --output table
aws sqs list-queues --queue-name-prefix cloudgaming --output table
aws sqs get-queue-attributes --queue-url $Q_FACT_URL --attribute-names QueueArn VisibilityTimeout MessageRetentionPeriod ReceiveMessageWaitTimeSeconds RedrivePolicy
