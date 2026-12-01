#!/usr/bin/env bash
# One-time: create the self-signed code-signing certificate that signs Stable/RC Clair.app.
# An ad-hoc signature's designated requirement is the cdhash, so macOS privacy (TCC) grants were
# lost on every update; a fixed certificate makes it "identifier + certificate leaf", stable across
# builds. The PKCS#12 goes only to the login Keychain (backup) and the CLAIR_CODESIGN_P12 Actions
# secret; it is never printed. Rotating it resets every user's privacy grants once, so keep the item.
set -euo pipefail
if security find-generic-password -s clair-codesign-p12 >/dev/null 2>&1; then
  echo "setup-codesign-cert: a clair-codesign-p12 Keychain item already exists; refusing to rotate" >&2
  exit 1
fi
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
cat >"$work/req.cnf" <<'CNF'
[req]
distinguished_name=dn
prompt=no
x509_extensions=v3
[dn]
CN=Clair Self-Signed Code Signing
[v3]
basicConstraints=critical,CA:false
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
CNF
openssl req -x509 -newkey rsa:2048 -nodes -days 36500 -config "$work/req.cnf" \
  -keyout "$work/key.pem" -out "$work/cert.pem" 2>/dev/null
# -legacy: macOS `security import` cannot read OpenSSL 3's default PKCS#12 encryption.
openssl pkcs12 -export -legacy -inkey "$work/key.pem" -in "$work/cert.pem" -passout pass:clair -out "$work/c.p12" 2>/dev/null ||
  openssl pkcs12 -export -inkey "$work/key.pem" -in "$work/cert.pem" -passout pass:clair -out "$work/c.p12"
p12="$(base64 <"$work/c.p12" | tr -d '\n')"
security add-generic-password -a clair -s clair-codesign-p12 -l "Clair code-signing certificate (PKCS#12, base64)" -w "$p12"
gh secret set CLAIR_CODESIGN_P12 --repo Diwamoto/clair <<<"$p12"
unset p12
echo "setup-codesign-cert: stored the certificate; the next release keeps macOS privacy grants across updates"
