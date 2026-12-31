#!/usr/bin/env bash
# Local use only. apksigner prompts for the keystore password.
set -euo pipefail
umask 077
: "${ANDROID_HOME:?Set ANDROID_HOME first}"
sdk=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
src=${1:?Supply unsigned APK}
key=${2:?Supply permanent keystore}
alias_name=${3:?Supply key alias}
dest=${4:-Storage-1.0.0-signed.apk}
[[ -f "$src" && -f "$key" && ! -e "$dest" ]]
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
"$sdk/aapt" dump badging "$src" > "$tmp/info"
grep -F "package: name='com.kirill455603.warehouseshift' versionCode='20'" "$tmp/info"
"$sdk/zipalign" -P 16 -f 4 "$src" "$tmp/aligned.apk"
"$sdk/apksigner" sign --ks "$key" --ks-key-alias "$alias_name" --out "$tmp/signed.apk" "$tmp/aligned.apk"
"$sdk/apksigner" verify --verbose --print-certs "$tmp/signed.apk"
"$sdk/zipalign" -c -P 16 4 "$tmp/signed.apk"
cp -n "$tmp/signed.apk" "$dest"
