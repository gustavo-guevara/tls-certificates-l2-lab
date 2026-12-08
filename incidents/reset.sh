#!/usr/bin/env bash
# Healthy state: good certificate + intermediate on nginx, the app's truststore with Root CA 2024 only.
cd "$(dirname "$0")/.."; P=/opt/claims-tls/pki
id claimsapp >/dev/null 2>&1 || sudo useradd --system --no-create-home --shell /usr/sbin/nologin claimsapp
# nginx: leaf + intermediate (the full chain)
sudo sh -c "cat $P/good.crt $P/int2024/ca.crt > /etc/nginx/claims-tls/server.crt"
sudo install -m 600 $P/good.key /etc/nginx/claims-tls/server.key
# system store: only the 2024 root
sudo rm -f /usr/local/share/ca-certificates/claims-root-ca-2026.crt
sudo update-ca-certificates --fresh >/dev/null 2>&1
# the Java app: its own truststore with Root CA 2024
sudo mkdir -p /opt/claims-client
sudo javac -d /opt/claims-client client/ClaimsClient.java
sudo rm -f /opt/claims-client/truststore.p12
sudo keytool -importcert -noprompt -alias claims-root-ca-2024 -file $P/root2024/ca.crt \
  -keystore /opt/claims-client/truststore.p12 -storetype PKCS12 -storepass changeit >/dev/null 2>&1
sudo chown -R claimsapp:claimsapp /opt/claims-client
sudo install -m 644 systemd/claims-client.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo nginx -t -q && sudo systemctl reload-or-restart nginx
sudo systemctl enable -q --now claims-client; sudo systemctl restart claims-client
sleep 7
echo "curl:   $(curl -s -m 5 https://claims.internal:8443/health || echo FAILED)"
echo "client: $(journalctl -u claims-client -n 1 --no-pager -o cat)"
