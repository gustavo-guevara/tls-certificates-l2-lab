#!/usr/bin/env bash
# Build the lab's internal PKI with openssl (no internet, no real CA):
#   Claims Root CA 2024 -> Claims Issuing CA 2024 -> server certs (good, expired, wrong name)
#   Claims Root CA 2026 -> Claims Issuing CA 2026 -> new server cert (for INC-04)
#   make_pki.sh <output dir>
set -euo pipefail
OUT=$1; rm -rf "$OUT"; mkdir -p "$OUT"; cd "$OUT"
ts() { date -u -d "$1" +%y%m%d%H%M%SZ; }

ca_conf() {  # dir
  mkdir -p "$1/newcerts"; : > "$1/index.txt"; echo 1000 > "$1/serial"
  cat > "$1/ca.cnf" <<CNF
[ ca ]
default_ca = lab
[ lab ]
dir = $PWD/$1
database = \$dir/index.txt
new_certs_dir = \$dir/newcerts
serial = \$dir/serial
certificate = \$dir/ca.crt
private_key = \$dir/ca.key
default_md = sha256
policy = any
unique_subject = no
copy_extensions = copy
[ any ]
commonName = supplied
organizationName = optional
[ v3_intermediate ]
basicConstraints = critical, CA:true, pathlen:0
keyUsage = critical, keyCertSign, cRLSign
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always
[ v3_server ]
basicConstraints = CA:false
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid
CNF
}

root() {  # dir CN
  ca_conf "$1"
  openssl req -x509 -newkey rsa:2048 -nodes -keyout "$1/ca.key" -out "$1/ca.crt" -days 3650 -sha256 \
    -subj "/O=Claims Lab/CN=$2" -addext "basicConstraints=critical,CA:true" -addext "keyUsage=critical,keyCertSign,cRLSign" 2>/dev/null
}

intermediate() {  # rootdir dir CN
  ca_conf "$2"
  openssl req -new -newkey rsa:2048 -nodes -keyout "$2/ca.key" -out "$2/ca.csr" -subj "/O=Claims Lab/CN=$3" 2>/dev/null
  openssl ca -batch -config "$1/ca.cnf" -extensions v3_intermediate -days 1825 -in "$2/ca.csr" -out "$2/ca.crt" -notext 2>/dev/null
}

server() {  # cadir name san start end
  openssl req -new -newkey rsa:2048 -nodes -keyout "$2.key" -out "$2.csr" -subj "/O=Claims Lab/CN=${3%%,*}" \
    -addext "subjectAltName=$(echo "$3" | sed 's/[^,]*/DNS:&/g')" 2>/dev/null
  openssl ca -batch -config "$1/ca.cnf" -extensions v3_server -startdate "$4" -enddate "$5" -in "$2.csr" -out "$2.crt" -notext 2>/dev/null
  rm -f "$2.csr"
}

root root2024 "Claims Root CA 2024"
intermediate root2024 int2024 "Claims Issuing CA 2024"
root root2026 "Claims Root CA 2026"
intermediate root2026 int2026 "Claims Issuing CA 2026"

server int2024 good      "claims.internal"  "$(ts '30 days ago')"  "$(ts '335 days')"
server int2024 expired   "claims.internal"  "$(ts '400 days ago')" "$(ts '6 days ago')"
server int2024 wrongname "api.internal"     "$(ts '1 day ago')"    "$(ts '364 days')"
server int2026 new2026   "claims.internal"  "$(ts '1 day ago')"    "$(ts '364 days')"
echo "PKI ready in $OUT"
