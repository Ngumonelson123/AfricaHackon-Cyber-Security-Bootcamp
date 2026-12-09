#!/bin/bash
# AfricaHackon exam lab helper.
# Kali:    up | ssh | tunnel | status | ready | stop | start
# Windows: win-rdp | win-status | win-stop | win-start | win-pass
# Both:    stop-all | start-all | destroy
set -e
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
cd "$(dirname "$0")/terraform"
ip()    { terraform output -raw public_ip; }
iid()   { terraform output -raw instance_id; }
winip() { terraform output -raw windows_public_ip; }
winid() { aws ec2 describe-instances --filters Name=tag:Name,Values=windows-exam-lab Name=instance-state-name,Values=running,stopped,stopping,pending --query 'Reservations[0].Instances[0].InstanceId' --output text; }
KEY=../kali-lab.pem
SSHOPT="-i $KEY -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30"
case "$1" in
  # Update the firewall to your CURRENT public IP, via AWS CLI only.
  # Does NOT run terraform apply, so it can never replace/rebuild a VM.
  up|fw)
    MYIP="$(curl -s https://checkip.amazonaws.com)/32"
    KSG=$(aws ec2 describe-instances --instance-ids "$(iid)" --query 'Reservations[0].Instances[0].SecurityGroups[0].GroupId' --output text)
    KR=$(aws ec2 describe-security-group-rules --filters Name=group-id,Values=$KSG --query "SecurityGroupRules[?FromPort==\`22\` && IsEgress==\`false\`].SecurityGroupRuleId" --output text)
    aws ec2 modify-security-group-rules --group-id $KSG --security-group-rules "SecurityGroupRuleId=$KR,SecurityGroupRule={IpProtocol=tcp,FromPort=22,ToPort=22,CidrIpv4=$MYIP,Description=operator}" >/dev/null && echo "Kali SSH now allowed from $MYIP"
    WID=$(winid 2>/dev/null)
    if [ -n "$WID" ] && [ "$WID" != "None" ]; then
      WSG=$(aws ec2 describe-instances --instance-ids "$WID" --query 'Reservations[0].Instances[0].SecurityGroups[0].GroupId' --output text)
      WR=$(aws ec2 describe-security-group-rules --filters Name=group-id,Values=$WSG --query "SecurityGroupRules[?FromPort==\`3389\` && IsEgress==\`false\`].SecurityGroupRuleId" --output text)
      [ -n "$WR" ] && aws ec2 modify-security-group-rules --group-id $WSG --security-group-rules "SecurityGroupRuleId=$WR,SecurityGroupRule={IpProtocol=tcp,FromPort=3389,ToPort=3389,CidrIpv4=$MYIP,Description=operator}" >/dev/null && echo "Windows RDP now allowed from $MYIP"
    fi ;;
  ssh)     ssh $SSHOPT kali@"$(ip)" ;;
  tunnel)  echo "DVWA       http://localhost:8081   (admin / password)"
           echo "JuiceShop  http://localhost:3000"
           echo "VAmPI API  http://localhost:5000"
           echo "WordPress  http://localhost:8082"
           echo "Kali desk  RDP localhost:3389   (kali / kali)"
           echo "Ctrl+C to close the tunnel."
           ssh $SSHOPT -N -L 8081:127.0.0.1:8081 -L 3000:127.0.0.1:3000 \
               -L 5000:127.0.0.1:5000 -L 8082:127.0.0.1:8082 -L 3389:127.0.0.1:3389 kali@"$(ip)" ;;
  ready)   ssh $SSHOPT kali@"$(ip)" 'test -f ~/LAB_READY && echo READY || (echo "still bootstrapping..."; sudo tail -5 /var/log/lab-bootstrap.log)' ;;
  status)  aws ec2 describe-instances --instance-ids "$(iid)" --query 'Reservations[0].Instances[0].[State.Name,PublicIpAddress]' --output text ;;
  stop)    aws ec2 stop-instances --instance-ids "$(iid)" >/dev/null && echo "Kali stopping (disk kept)";;
  start)   aws ec2 start-instances --instance-ids "$(iid)" >/dev/null
           aws ec2 wait instance-running --instance-ids "$(iid)"
           terraform apply -refresh-only -auto-approve >/dev/null; echo "Kali running at $(ip)";;

  # ---- Windows ----
  win-pass)   terraform output -raw windows_password; echo ;;
  win-status) aws ec2 describe-instances --instance-ids "$(winid)" --query 'Reservations[0].Instances[0].[State.Name,PublicIpAddress]' --output text ;;
  win-stop)   aws ec2 stop-instances --instance-ids "$(winid)" >/dev/null && echo "Windows stopping (disk kept)";;
  win-start)  aws ec2 start-instances --instance-ids "$(winid)" >/dev/null
              aws ec2 wait instance-running --instance-ids "$(winid)"
              terraform apply -refresh-only -auto-approve >/dev/null; echo "Windows running at $(winip)";;
  win-rdp)    echo "Opening RDP tunnel to Windows via Kali."
              echo "Then RDP to  localhost:3390   user: Administrator   pass: $(terraform output -raw windows_password)"
              WPRIV=$(terraform output -raw windows_private_ip)
              echo "Ctrl+C to close."
              ssh $SSHOPT -N -L 3390:"$WPRIV":3389 kali@"$(ip)" ;;

  # ---- both ----
  stop-all)  "$SELF" stop; "$SELF" win-stop ;;
  start-all) "$SELF" start; "$SELF" win-start ;;
  destroy)   terraform destroy -auto-approve ;;
  *) echo "Usage: $0 {up|ssh|tunnel|status|ready|stop|start | win-rdp|win-status|win-stop|win-start|win-pass | stop-all|start-all|destroy}"; exit 1;;
esac
