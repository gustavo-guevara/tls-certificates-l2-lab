# tls-certificates-l2-lab

**Level: Moderate.** Hands-on lab for **L2 production support of TLS/HTTPS**: an app suddenly can't connect
over HTTPS — find out why with `openssl`, `curl` and `keytool`.

An internal CA (root → issuing CA → server certificates), `nginx` serving `https://claims.internal:8443`,
and a Java client (`claims-client`, systemd) that calls it every 5 seconds with its own truststore.

| Incident | Symptom | Skills |
|---|---|---|
| INC-01 | The client fails since midnight, nothing was deployed | `openssl s_client`, `x509 -dates`, installing a renewed cert safely (key match, chain, `nginx -t`), `-checkend` monitoring |
| INC-02 | Fails again right after the renewal | Subject Alternative Name (SAN) vs the host name the client calls |
| INC-03 | `PKIX path building failed`, cert valid, name right | Incomplete chain: `-showcerts`, verify return code 21, leaf + intermediate |
| INC-04 | curl works, the Java app doesn't | OS trust store vs Java truststore, `keytool -list / -importcert` |

## Start (Ubuntu)

```bash
bash scripts/setup.sh                 # nginx, internal CA, /etc/hosts names, claims-client service
journalctl -u claims-client -f        # watch the client (Ctrl+C)
bash incidents/01_expired.sh          # read the ticket, investigate
bash incidents/reset.sh               # back to healthy
```
Solutions: `RUNBOOK.md`. Tested on a Multipass Ubuntu 24.04 VM on an Apple Silicon Mac (OpenSSL 3.0, Java 21).
If the VM reboots and `/etc/hosts` is regenerated, run `bash scripts/setup.sh` again.

## Layout

```
pki/make_pki.sh      builds the internal CA and every certificate with openssl (nothing real, nothing from the internet)
client/              ClaimsClient.java
config/              nginx site
systemd/             claims-client.service
scripts/setup.sh
incidents/           01..04 + reset
```
