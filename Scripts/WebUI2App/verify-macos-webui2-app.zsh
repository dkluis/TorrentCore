#!/bin/zsh

set -euo pipefail

BUNDLE_PATH=""
REQUIRE_SIGNED=false
TEAM_ID="5GRR76N48V"
fail() { print -ru2 -- "[TorrentCoreWebUI2 verification] ERROR: $*"; exit 1; }
while (( $# > 0 )); do
    case "$1" in
        --bundle) BUNDLE_PATH="${2:-}"; shift 2 ;;
        --require-signed) REQUIRE_SIGNED=true; shift ;;
        --team-id) TEAM_ID="${2:-}"; shift 2 ;;
        *) fail "Unknown argument: $1" ;;
    esac
done

[[ -d "$BUNDLE_PATH" ]] || fail "Bundle was not found: $BUNDLE_PATH"
INFO="$BUNDLE_PATH/Contents/Info.plist"
MAIN="$BUNDLE_PATH/Contents/MacOS/TorrentCoreWebUI2"
RUNTIME="$BUNDLE_PATH/Contents/Resources/Runtime"
HELPER="$RUNTIME/TorrentCore.WebUI2"
DEFAULTS="$BUNDLE_PATH/Contents/Resources/Defaults"
DEPLOYMENT="$BUNDLE_PATH/Contents/Resources/Deployment"
VERSION_JSON="$BUNDLE_PATH/Contents/Resources/version.json"
plutil -lint "$INFO" >/dev/null
[[ "$(plutil -extract CFBundleIdentifier raw -o - "$INFO")" == "com.conadv.torrentcore.webui2" ]] || fail "Bundle identifier is incorrect."
[[ "$(plutil -extract CFBundleExecutable raw -o - "$INFO")" == "TorrentCoreWebUI2" ]] || fail "Bundle executable is incorrect."
[[ "$(plutil -extract CFBundleShortVersionString raw -o - "$INFO")" == "1.0.0" ]] || fail "Bundle version is not 1.0.0."
[[ "$(plutil -extract CFBundleVersion raw -o - "$INFO")" == "18" ]] || fail "Bundle build is not 18."
[[ "$(plutil -extract LSMinimumSystemVersion raw -o - "$INFO")" == "26.0" ]] || fail "Minimum macOS version is not 26.0."
[[ "$(plutil -extract LSBackgroundOnly raw -o - "$INFO")" == "true" ]] || fail "Bundle is not background-only."
[[ -x "$MAIN" && -x "$HELPER" ]] || fail "Bundle executables are incomplete."
[[ -f "$RUNTIME/TorrentCore.WebUI2.runtimeconfig.json" ]] || fail "WebUI2 runtime configuration is missing."
[[ -d "$RUNTIME/wwwroot" ]] || fail "Bundled wwwroot is missing."
for asset in index.html css/app.css TorrentCore.WebUI2.Client.styles.css js/browser.js js/gridLayout.js _framework/blazor.webassembly.js _framework/dotnet.js _content/MudBlazor/MudBlazor.min.css _content/MudBlazor/MudBlazor.min.js; do
    [[ -f "$RUNTIME/wwwroot/$asset" ]] || fail "Bundled WebAssembly asset is missing: $asset"
done
grep -q '"mainAssemblyName": "TorrentCore.WebUI2.Client"' "$RUNTIME/wwwroot/_framework/dotnet.js" || fail "Embedded WebAssembly boot configuration is missing."
[[ -f "$DEFAULTS/appsettings.json" ]] || fail "Default appsettings.json is missing."
[[ ! -e "$RUNTIME/appsettings.json" ]] || fail "Mutable appsettings.json must be in Defaults, not Runtime."
[[ -x "$DEPLOYMENT/install.zsh" && -f "$DEPLOYMENT/com.torrentcore.webui2.plist" ]] || fail "Deployment resources are incomplete."
[[ -f "$VERSION_JSON" ]] || fail "Version metadata is missing."
[[ "$(lipo -archs "$MAIN")" == "arm64" ]] || fail "Native launcher is not Arm64-only."
[[ "$(lipo -archs "$HELPER")" == "arm64" ]] || fail "WebUI2 helper is not Arm64-only."
MAIN_UUID="$(dwarfdump --uuid "$MAIN" | awk 'NR == 1 {print $2}')"
HELPER_UUID="$(dwarfdump --uuid "$HELPER" | awk 'NR == 1 {print $2}')"
[[ -n "$MAIN_UUID" && -n "$HELPER_UUID" && "$MAIN_UUID" != "$HELPER_UUID" ]] || fail "Launcher/helper UUID separation failed."
grep -q '"component": "TorrentCoreWebUI2"' "$VERSION_JSON" || fail "Version component is incorrect."
grep -q '"runtime": "osx-arm64"' "$VERSION_JSON" || fail "Version runtime is incorrect."
grep -q '<string>__BUNDLE_IDENTIFIER__</string>' "$DEPLOYMENT/com.torrentcore.webui2.plist" || fail "Bundle identifier placeholder is missing."
grep -q 'TORRENTCORE_WEBUI2_WORKING_DIRECTORY' "$DEPLOYMENT/com.torrentcore.webui2.plist" || fail "External working-directory environment is missing."
grep -q 'WORKING_DIRECTORY="\$HOME/TorrentCore/WebUI2"' "$DEPLOYMENT/install.zsh" || fail "Installer does not use ~/TorrentCore/WebUI2."
grep -q 'TORRENTCORE_WEBUI2_URLS:=http://0.0.0.0:7510' "$DEPLOYMENT/install.zsh" || fail "Installer does not retain the WebUI2 LAN default."
grep -q 'WORKING_DIRECTORY/Config/browser-connections' "$DEPLOYMENT/install.zsh" || fail "Installer does not create external browser-connection storage."
[[ ! -e "$DEFAULTS/Config" && ! -e "$RUNTIME/Config" ]] || fail "Machine-local configuration was found in bundle."
if find "$BUNDLE_PATH" -type f \( -name '*.db' -o -name '*.resume' -o -name '*.torrent' \) | grep -q .; then fail "Mutable runtime data was found inside the app bundle."; fi

if [[ "$REQUIRE_SIGNED" == true ]]; then
    codesign --verify --deep --strict --verbose=2 "$BUNDLE_PATH"
    while IFS= read -r -d '' candidate; do
        if file -b "$candidate" | grep -q 'Mach-O'; then
            codesign --verify --strict --verbose=2 "$candidate"
            details="$(codesign --display --verbose=4 "$candidate" 2>&1)"
            [[ "$details" == *"TeamIdentifier=$TEAM_ID"* && "$details" == *"runtime"* && "$details" == *"Timestamp="* ]] || fail "Signing metadata is incomplete for ${candidate#$BUNDLE_PATH/}."
        fi
    done < <(find "$BUNDLE_PATH/Contents" -type f -print0)
    helper_entitlements="$(codesign --display --entitlements - "$HELPER" 2>&1)"
    [[ "$helper_entitlements" == *"com.apple.security.cs.allow-jit"* ]] || fail "WebUI2 helper JIT entitlement is missing."
    [[ "$helper_entitlements" == *"com.apple.security.cs.disable-library-validation"* ]] || fail "WebUI2 helper library-validation entitlement is missing."
fi
print -r -- "Verified $BUNDLE_PATH ($([[ "$REQUIRE_SIGNED" == true ]] && print signed || print unsigned) Arm64 app)."
