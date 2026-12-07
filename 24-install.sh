#!/bin/bash

AMI_ID="ami-0055977a6e828a4f4"
ZONE_ID="Z07055573DB91V3XK9B7M"
DOMAIN_NAME="nazeer.shop"
R="\e[31m"
G="\e[32m"
Y="\e[33m"
N="\e[0m"

###VALIDATION###
if [ $# -lt 0 ]; then
    echo -e "ERROR::$R at least pass two parameters $N"
    echo "USAGE:: $0 <create/delete> <instance1 instance2>"
    exit 1
fi

ACTION=$1
shift #first argument will be removed

if [ "$ACTION" != create ] && [ "$ACTION" != delete ]; then
    echo -e "ERROR:: $R First argument must be create/delete"
    echo "USAGE::$0 <create/delete> <instance1 instance2>"
    exit 1
fi

get_instance_id(){
    name=$1
    aws ec2 describe-instances \
    --filters "Name=tag:Name,Values=roboshop-$name" "Name=instance-state-name,Values=pending,running" \
    --query "Reservations[0].Instances[0].InstanceId" \
    --output text
}

for instance in $@
do
    INSTANCE_ID=$(get_instance_id $instance)
        if [ "$ACTION" == create ]; then
            if [ "$INSTANCE_ID" == None ]; then
                echo "Launching Instance: roboshop-$instance"
                    INSTANCE_ID=$(aws ec2 run-instances \
                    --image-id $AMI_ID \
                    --instance-type t3.micro \
                    --count 1 \
                    --security-group-ids "roboshop-common" "roboshop-$instance" \
                    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=roboshop-$instance}]" \
                    --query 'Instances[0].InstanceId' \
                    --output text)
                echo "Launched instance: $INSTANCE_ID"
            else
                echo "roboshop-$instance already running"
            fi
###Updating R53_RECORD ####            
    if [ "$instance" == frontend ]; then      
        IP=$(aws ec2 describe-instances \
        --instance-ids $INSTANCE_ID \
        --query 'Reservations[*].Instances[*].PublicIpAddress' \
        --output text)

        ROUTE_53=$DOMAIN_NAME
    else
          IP=$(aws ec2 describe-instances \
        --instance-ids $INSTANCE_ID \
        --query 'Reservations[*].Instances[*].PrivateIpAddress' \
        --output text)
        ROUTE_53=$instance.$DOMAIN_NAME
    fi

    ### R53 RECORD_UPDATE ###
    aws route53 change-resource-record-sets \
        --hosted-zone-id $ZONE_ID \
        --change-batch ' 
                        {
                "Comment": "Update A record IP address",
                "Changes": [
                    {
                        "Action": "UPSERT",
                        "ResourceRecordSet": {
                            "Name": "'$ROUTE_53'",
                                "Type": "A",
                                "TTL": 1,
                            "ResourceRecords": [
                            {
                                "Value": "'$IP'"
                            }
                        ]
                    }
                }
            ]
        }
    '
        echo "Updated R53_RECORD: roboshop-$instance"
    else
        if [ "$INSTANCE_ID" == None ]; then
            echo "roboshop-$instance already deleted"
        else
            aws ec2 terminate-instances --instance-ids "$INSTANCE_ID"
            echo "roboshop-$instance Terminated"
        fi
    fi
done
    
