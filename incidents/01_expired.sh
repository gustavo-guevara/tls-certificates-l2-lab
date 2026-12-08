#!/usr/bin/env bash
# INC-01: the renewal ticket was "in progress" for weeks. Tonight nginx is still serving the old certificate.
P=/opt/claims-tls/pki
sudo sh -c "cat $P/expired.crt $P/int2024/ca.crt > /etc/nginx/claims-tls/server.crt"
sudo install -m 600 $P/expired.key /etc/nginx/claims-tls/server.key
sudo nginx -t -q && sudo systemctl reload nginx; sleep 6
echo ">>> $(date +%T) Ticket (P1, monitoring): 'claims-client cannot reach the claims API since ~00:00. Nothing was deployed.'"
echo ">>> Follow RUNBOOK.md INC-01."
