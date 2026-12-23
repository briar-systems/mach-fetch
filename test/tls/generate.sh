#!/bin/sh
# writes the identity the tls tests serve: root.der, an ed25519 root, and
# leaf.der with leaf.key for peer.test, which it signs. the keys guard nothing.
set -eu
cd "$(dirname "$0")"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

openssl genpkey -algorithm ed25519 -out "$work/root.pem"
openssl req -x509 -new -key "$work/root.pem" -subj "/CN=mach-fetch test root" \
    -days 36500 -addext "basicConstraints=critical,CA:TRUE" \
    -addext "keyUsage=critical,keyCertSign" -outform DER -out root.der

openssl genpkey -algorithm ed25519 -out "$work/leaf.pem"
openssl pkey -in "$work/leaf.pem" -outform DER -out leaf.key
cat >"$work/leaf.ext" <<EOF
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature
extendedKeyUsage=serverAuth
subjectAltName=DNS:peer.test
EOF
openssl req -new -key "$work/leaf.pem" -subj "/CN=peer.test" -out "$work/leaf.csr"
openssl x509 -req -in "$work/leaf.csr" -CA root.der -CAform DER -CAkey "$work/root.pem" \
    -days 36500 -extfile "$work/leaf.ext" -outform DER -out leaf.der
