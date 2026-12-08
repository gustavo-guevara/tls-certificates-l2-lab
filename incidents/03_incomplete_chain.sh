#!/usr/bin/env bash
# INC-03: someone reinstalled the certificate copying only the .crt they received. "It works in my browser."
P=/opt/claims-tls/pki
sudo cp $P/good.crt /etc/nginx/claims-tls/server.crt
sudo install -m 600 $P/good.key /etc/nginx/claims-tls/server.key
sudo nginx -t -q && sudo systemctl reload nginx; sleep 6
echo ">>> $(date +%T) Ticket (P2, app team): 'Client fails with PKIX path building failed. The cert is valid, the name is right.'"
echo ">>> Follow RUNBOOK.md INC-03."
