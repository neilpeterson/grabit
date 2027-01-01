#!/bin/bash
# Create the self-signed certificate that gives every Grabit build the same identity.
source "$(dirname "$0")/common.sh"

# Let Apple's signing tools use the key. Without this, macOS shows a password prompt
# during builds, which gets stuck if a build is interrupted while it is open.
target=${keychain:-$(security login-keychain | sed 's/^ *"//; s/"$//')}
approve_key() {
    if [[ ! -t 0 ]]; then
        echo "One step left. Run scripts/setup-signing.sh in Terminal to approve the key."
        return
    fi
    echo "Enter your Mac login password so codesign can use the key:"
    security set-key-partition-list -S apple-tool:,apple: -s -l "$identity_name" "$target" >/dev/null
    echo "Ready to sign."
}

if [[ -n $(signing_identity) ]]; then
    echo "'$identity_name' is already in your keychain."
    approve_key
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
security import "$work/identity.p12" -k "$target" \
    -P "$password" -T /usr/bin/codesign >/dev/null
[[ -n $(signing_identity) ]] || fail "the certificate was not added."
echo "Created '$identity_name'."
approve_key
