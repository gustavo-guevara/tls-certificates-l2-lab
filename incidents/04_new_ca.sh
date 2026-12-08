#!/usr/bin/env bash
# INC-04: security moved to the new internal CA (Root CA 2026). They updated the servers' trust store, and nginx.
P=/opt/claims-tls/pki
sudo cp $P/root2026/ca.crt /usr/local/share/ca-certificates/claims-root-ca-2026.crt
sudo update-ca-certificates >/dev/null 2>&1
sudo cp $P/root2026/ca.crt /opt/claims-tls/delivery/root-ca-2026.crt
sudo sh -c "cat $P/new2026.crt $P/int2026/ca.crt > /etc/nginx/claims-tls/server.crt"
sudo install -m 600 $P/new2026.key /etc/nginx/claims-tls/server.key
sudo nginx -t -q && sudo systemctl reload nginx; sleep 6
echo ">>> $(date +%T) Ticket (P1, app team): 'Since the CA migration, claims-client fails with PKIX path building failed.'"
echo ">>> 'Security says it is fine: curl from the same server works.'  Follow RUNBOOK.md INC-04."
