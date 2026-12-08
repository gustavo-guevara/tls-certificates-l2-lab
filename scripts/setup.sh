#!/usr/bin/env bash
# nginx with HTTPS on :8443 for claims.internal, an internal CA, and a Java client service. Safe to run again.
#   bash scripts/setup.sh
set -euo pipefail
cd "$(dirname "$0")/.."
echo "==> Packages (nginx, openssl, JDK)"
command -v nginx >/dev/null || { sudo apt-get update -qq; sudo apt-get install -y -qq nginx; }
command -v keytool >/dev/null && command -v javac >/dev/null || sudo apt-get install -y -qq openjdk-21-jdk-headless

echo "==> Names: claims.internal and api.internal -> 127.0.0.1"
grep -q 'claims.internal' /etc/hosts || echo '127.0.0.1 claims.internal api.internal' | sudo tee -a /etc/hosts >/dev/null

echo "==> Internal PKI (root and issuing CAs, server certificates)"
sudo rm -rf /opt/claims-tls && sudo mkdir -p /opt/claims-tls
sudo bash pki/make_pki.sh /opt/claims-tls/pki >/dev/null
P=/opt/claims-tls/pki
# what the security team "delivered" for claims.internal (used in the fixes)
sudo mkdir -p /opt/claims-tls/delivery
sudo cp $P/good.crt /opt/claims-tls/delivery/claims.internal.crt
sudo cp $P/good.key /opt/claims-tls/delivery/claims.internal.key
sudo cp $P/int2024/ca.crt /opt/claims-tls/delivery/issuing-ca-2024.crt
sudo cp $P/root2024/ca.crt /opt/claims-tls/delivery/root-ca-2024.crt
sudo chmod 600 /opt/claims-tls/delivery/*.key $P/*.key

echo "==> The server trusts Claims Root CA 2024 (system store, used by curl and openssl)"
sudo cp $P/root2024/ca.crt /usr/local/share/ca-certificates/claims-root-ca-2024.crt
sudo rm -f /usr/local/share/ca-certificates/claims-root-ca-2026.crt
sudo update-ca-certificates --fresh >/dev/null 2>&1

echo "==> nginx site on :8443"
sudo mkdir -p /etc/nginx/claims-tls
sudo install -m 644 config/claims-tls.nginx /etc/nginx/sites-available/claims-tls
sudo ln -sf /etc/nginx/sites-available/claims-tls /etc/nginx/sites-enabled/claims-tls
bash incidents/reset.sh
