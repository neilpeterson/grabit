#!/bin/bash
# Create the self-signed certificate that gives every Grabit build the same identity.
source "$(dirname "$0")/common.sh"

if [[ -n $(signing_identity) ]]; then
    echo "'$identity_name' is already in your keychain."
    exit 0
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
chmod 700 "$work"
cat > "$work/config" <<CONFIG
[req]
distinguished_name = name
x509_extensions = extensions
prompt = no
[name]
CN = $identity_name
[extensions]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CONFIG
password=$(/usr/bin/openssl rand -hex 16)
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$work/config" \
    -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" -out "$work/identity.p12" \
    -name "$identity_name" -passout "pass:$password"
security import "$work/identity.p12" -k "${keychain:-$(security login-keychain | tr -d ' "')}" \
    -P "$password" -T /usr/bin/codesign >/dev/null
[[ -n $(signing_identity) ]] || fail "the certificate was not added."
echo "Created '$identity_name'. If macOS asks whether codesign may use its key, choose Always Allow."
