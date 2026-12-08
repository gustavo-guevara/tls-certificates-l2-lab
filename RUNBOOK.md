# RUNBOOK — TLS certificates on claims.internal

`nginx` serves `https://claims.internal:8443` with a certificate from the lab's internal CA.
`claims-client` (Java, systemd) calls it every 5 s and logs `OK` or `ERROR`.
Reset: `bash incidents/reset.sh`.

## The toolbox

```bash
journalctl -u claims-client -n 5 --no-pager -o cat                 # what the app sees
curl -v https://claims.internal:8443/health                        # what curl sees (system trust store)

# the certificate the server is presenting right now
echo | openssl s_client -connect claims.internal:8443 -servername claims.internal 2>/dev/null \
  | openssl x509 -noout -subject -issuer -dates -ext subjectAltName

# the whole chain the server sends + the verification result
echo | openssl s_client -connect claims.internal:8443 -servername claims.internal -showcerts 2>/dev/null \
  | grep -E '^ [0-9] s:|   i:|Verify return code'
```
`echo |` closes the connection right after the handshake. `-servername` sends SNI (the name you asked for),
as every real client does.

## Installing a certificate (used in INC-01 and INC-02)

The security team delivers files to `/opt/claims-tls/delivery/`. Check before installing:
```bash
D=/opt/claims-tls/delivery
openssl x509 -in $D/claims.internal.crt -noout -subject -issuer -dates -ext subjectAltName   # right name? valid dates? issuer?
openssl x509 -noout -modulus -in $D/claims.internal.crt | md5sum                              # these two hashes must match:
sudo openssl rsa -noout -modulus -in $D/claims.internal.key | md5sum                          # the key belongs to the certificate
```
Back up, install leaf + intermediate (in that order), test the config, reload (no downtime):
```bash
sudo cp /etc/nginx/claims-tls/server.crt /etc/nginx/claims-tls/server.crt.bak
sudo cp /etc/nginx/claims-tls/server.key /etc/nginx/claims-tls/server.key.bak
sudo sh -c "cat $D/claims.internal.crt $D/issuing-ca-2024.crt > /etc/nginx/claims-tls/server.crt"
sudo install -m 600 $D/claims.internal.key /etc/nginx/claims-tls/server.key
sudo nginx -t && sudo systemctl reload nginx
```

---

## INC-01 · Expired certificate

```bash
journalctl -u claims-client -n 3 --no-pager -o cat
#  ERROR ... (certificate_expired) PKIX path validation failed: ... validity check failed
curl https://claims.internal:8443/health          # SSL certificate problem: certificate has expired
echo | openssl s_client -connect claims.internal:8443 -servername claims.internal 2>/dev/null | openssl x509 -noout -dates
#  notAfter=Dec  2 23:14:07 2026 GMT              <- in the past
```
Nothing was deployed: the date passed. **Fix:** install the renewed certificate (procedure above).
**Prevention:** monitor expiry, e.g. alert 30 days before:
```bash
echo | openssl s_client -connect claims.internal:8443 -servername claims.internal 2>/dev/null \
  | openssl x509 -noout -checkend $((30*24*3600)) && echo "OK for 30+ days" || echo "EXPIRES IN LESS THAN 30 DAYS"
```

---

## INC-02 · Name mismatch

```bash
journalctl -u claims-client -n 3 --no-pager -o cat
#  ERROR ... No subject alternative DNS name matching claims.internal found.
curl https://claims.internal:8443/health          # no alternative certificate subject name matches target host name
echo | openssl s_client -connect claims.internal:8443 -servername claims.internal 2>/dev/null \
  | openssl x509 -noout -subject -ext subjectAltName
#  DNS:api.internal                               <- issued for the wrong name
```
Valid dates and a trusted issuer are not enough: the name the client calls must be in the certificate's
**Subject Alternative Name** (SAN). Modern clients ignore the CN. **Fix:** the certificate must be reissued for
`claims.internal` (the delivery folder has it): install it with the procedure above, and check the SAN *before*
installing next time.

---

## INC-03 · Incomplete chain

```bash
journalctl -u claims-client -n 3 --no-pager -o cat
#  ERROR ... PKIX path building failed: ... unable to find valid certification path to requested target
curl https://claims.internal:8443/health          # unable to get local issuer certificate
echo | openssl s_client -connect claims.internal:8443 -servername claims.internal -showcerts 2>/dev/null \
  | grep -E '^ [0-9] s:|   i:|Verify return code'
#   0 s:CN = claims.internal ...   i:CN = Claims Issuing CA 2024     <- only one certificate (depth 0)
#  Verify return code: 21 (unable to verify the first certificate)
```
Clients trust the **root**; the server must send its certificate **and the intermediate** so they can build the
path leaf → intermediate → root. Here nginx sends only the leaf. Browsers often "work" anyway (they cache
intermediates or download them), which is why someone says "it works in my browser".

**Fix:** rebuild the file with the chain, leaf first:
```bash
D=/opt/claims-tls/delivery
grep -c 'BEGIN CERTIFICATE' /etc/nginx/claims-tls/server.crt      # 1 -> missing the intermediate
sudo sh -c "cat $D/claims.internal.crt $D/issuing-ca-2024.crt > /etc/nginx/claims-tls/server.crt"
sudo nginx -t && sudo systemctl reload nginx                         # then s_client shows depth 0 and 1, return code 0
```

---

## INC-04 · curl works, Java fails (truststore)

```bash
curl https://claims.internal:8443/health                 # OK claims-api
journalctl -u claims-client -n 3 --no-pager -o cat       # PKIX path building failed
echo | openssl s_client -connect claims.internal:8443 -servername claims.internal -showcerts 2>/dev/null | grep -E '   i:'
#  i:CN = Claims Issuing CA 2026 / i:... CN = Claims Root CA 2026     <- the new CA
```
The chain is complete this time. Same error as INC-03, different cause: **who trusts what**.
- `curl` and `openssl` use the operating system store (`/etc/ssl/certs`). Security added Root CA 2026 there.
- The Java app uses **its own truststore** (see `-Djavax.net.ssl.trustStore=` in the unit file), which only has 2024:
```bash
systemctl cat claims-client | grep trustStore
sudo keytool -list -v -keystore /opt/claims-client/truststore.p12 -storepass changeit | grep -E 'Alias|Owner'
#  Alias name: claims-root-ca-2024   Owner: CN=Claims Root CA 2024
```
**Fix:** import the new root and restart the app (Java reads the truststore at startup):
```bash
sudo keytool -importcert -noprompt -alias claims-root-ca-2026 -file /opt/claims-tls/delivery/root-ca-2026.crt \
  -keystore /opt/claims-client/truststore.p12 -storepass changeit
sudo systemctl restart claims-client
journalctl -u claims-client -n 3 --no-pager -o cat       # OK 200
```
Keep the 2024 root too until nothing uses the old CA. **Prevention:** a CA migration must list every truststore
(OS, each JVM, containers), not only the OS one.

---

## Cheat sheet

| Error | Look at | Cause | Fix |
|---|---|---|---|
| `certificate has expired` / `validity check failed` | `openssl x509 -dates` | Expired | Install the renewed cert; monitor with `-checkend` |
| `no alternative ... name matches` / `No subject alternative DNS name` | `-ext subjectAltName` | Wrong name in SAN | Reissue for the right name |
| `unable to get local issuer` / `PKIX path building failed`, 1 cert sent | `s_client -showcerts`, return code 21 | Missing intermediate | `cat leaf intermediate > server.crt` |
| `PKIX path building failed`, curl OK | `keytool -list`, `trustStore=` | App truststore lacks the CA | `keytool -importcert`, restart |
