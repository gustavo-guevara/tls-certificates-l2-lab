#!/usr/bin/env bash
# INC-02: the security team delivered the renewed certificate. Ops installed it.
P=/opt/claims-tls/pki
sudo sh -c "cat $P/wrongname.crt $P/int2024/ca.crt > /etc/nginx/claims-tls/server.crt"
sudo install -m 600 $P/wrongname.key /etc/nginx/claims-tls/server.key
sudo nginx -t -q && sudo systemctl reload nginx; sleep 6
echo ">>> $(date +%T) Ticket (P1, app team): 'Right after the certificate renewal, the client fails again. The certificate is brand new and valid!'"
echo ">>> Follow RUNBOOK.md INC-02."
