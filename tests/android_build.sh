#!/usr/bin/env bash
# Run only in an ephemeral GitHub-hosted runner after tests/check.sh.
set -euo pipefail
: "${RUNNER_TEMP:?}" "${GODOT_VERSION:?}" "${ANDROID_HOME:?}" "${JAVA_HOME_17_X64:?}"
templates="$HOME/.local/share/godot/export_templates/$GODOT_VERSION.stable"
mkdir -p "$templates" build
(
    cd "$RUNNER_TEMP"
    archive="Godot_v$GODOT_VERSION-stable_export_templates.tpz"
    url="https://github.com/godotengine/godot-builds/releases/download/$GODOT_VERSION-stable"
    curl -fsSLO --retry 3 "$url/$archive"
    grep -F " $archive" SHA512-SUMS.txt | sha512sum -c -
    unzip -jq "$archive" 'templates/android_*.apk' -d "$templates"
)

# Only the APK is uploaded. Keep signing material outside the checkout.
export JAVA_HOME="$JAVA_HOME_17_X64"
export STORE_PASS="$(openssl rand -hex 20)"
key="$RUNNER_TEMP/debug.keystore"
settings="$HOME/.config/godot/editor_settings-$GODOT_VERSION.tres"
cp "$settings" "$RUNNER_TEMP/settings.bak"
trap 'rm -f "$key"; mv "$RUNNER_TEMP/settings.bak" "$settings"' EXIT
"$JAVA_HOME/bin/keytool" -genkeypair -keystore "$key" -alias androiddebugkey \
    -keyalg RSA -keysize 2048 -validity 365 -dname "CN=Android Debug" \
    -storepass:env STORE_PASS -keypass:env STORE_PASS
sed -i '/^export\/android\/\(debug_keystore\|java_sdk_path\|android_sdk_path\)/d' "$settings"
cat >> "$settings" <<SETTINGS
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/debug_keystore = "$key"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "$STORE_PASS"
SETTINGS
# Isolate preview installs from previously distributed APKs and future store builds.
tools=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
package=com.kirill455603.warehouseshift.preview.v12
build_preview() {
    local project=$1 output=$2 code=$3
    sed -i -e "s/^package\/unique_name=.*/package\/unique_name=\"$package\"/" \
        -e 's/^package\/name=.*/package\/name="Склад · 0.12"/' "$project/export_presets.cfg"
    godot --headless --path "$project" --import
    godot --headless --path "$project" --export-debug Android "$output"
    "$tools/apksigner" verify --print-certs "$output" > "$output.certs"
    "$tools/aapt" dump badging "$output" > "$output.info"
    grep -F "package: name='$package' versionCode='$code'" "$output.info"
    grep 'certificate SHA-256 digest:' "$output.certs" > "$output.digest"
}
baseline="$RUNNER_TEMP/warehouse-0.11.0.apk"
candidate="$PWD/build/warehouse-preview.apk"
build_preview "$PWD" "$candidate" 12
# Separate package for the upgrade pair so the clean-install test stays intact.
package="$package.upgrade"
build_preview "$PWD/.baseline" "$baseline" 11
upgrade="$RUNNER_TEMP/warehouse-upgrade.apk"
build_preview "$PWD" "$upgrade" 12
cmp "$baseline.digest" "$upgrade.digest"
cmp "$candidate.digest" "$upgrade.digest"
echo 'Verified matching signing certificates for both test packages'
