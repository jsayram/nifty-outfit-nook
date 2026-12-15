#!/usr/bin/env bash
# Makes an unsigned Release archive for a real iPhone and checks what would go to App Store
# Connect (Phase 18, docs/testflight.md).
# Usage: scripts/check-archive.sh [archive-path]
#        (default build/Archives/NiftyOutfitNook-unsigned.xcarchive; anything there is replaced)
#        scripts/check-archive.sh --check <signed-archive>
#        runs the same checks on an archive already signed in Xcode, and changes nothing in it.
#
# Signing is off (CODE_SIGNING_ALLOWED=NO), so it needs no team or certificate, and the
# archive it makes can't be uploaded. Jose's signed archive from Xcode is built from the same
# settings, plus his team. It checks:
# - Info.plist: bundle ID, version and a whole-number build number, ITSAppUsesNonExemptEncryption
#   is NO, the icon and launch screen are set, and there's no App Transport Security key, no
#   background mode, and no usage-description (permission) key but the camera's (Phase 22a), with
#   the words in closet/compliance/PERMISSIONS.md;
# - the privacy manifest is in the app and declares only UserDefaults, reason CA92.1, and (since
#   Phase 21a, for the migration's free-space check) disk space, reason E174.1; no tracking; and
#   exactly the collected data types PM1 declared;
# - the entitlements are Data Protection (complete), Sign in with Apple (BA6) and App Attest (S2),
#   and nothing else: the ones in the signature when the archive is signed, otherwise the ones in
#   the file its build settings name (N8; NOOK_WEATHERKIT and NOOK_ICLOUD pick another file);
# - no test bundle, framework or plug-in is in the app, the binary doesn't link XCTest, Swift
#   Testing or swift-snapshot-testing, and it holds no path from the Mac it was built on;
# - scripts/check-release.sh on the device binary (no catalog, benchmark or debug flags);
# - a dSYM was made; then it prints the sizes.
set -euo pipefail
cd "$(dirname "$0")/.."

check_only=0
if [[ "${1:-}" == "--check" ]]; then
    check_only=1
    shift
    if [[ ! -d "${1:-}" ]]; then
        echo "Usage: scripts/check-archive.sh --check <signed-archive>" >&2
        exit 2
    fi
fi
archive="${1:-build/Archives/NiftyOutfitNook-unsigned.xcarchive}"

# The archive and the question about its settings use the same arguments, so they can't differ.
archive_args=(
    -project NiftyOutfitNook.xcodeproj
    -scheme NiftyOutfitNook
    -configuration Release
    -destination "generic/platform=iOS"
    -derivedDataPath build/DerivedData
    -onlyUsePackageVersionsFromResolvedFile
    CODE_SIGNING_ALLOWED=NO
)

if [[ $check_only -eq 0 ]]; then
    rm -rf "$archive"
    SECONDS=0
    xcodebuild archive "${archive_args[@]}" -archivePath "$archive" -quiet
    echo "Archived in ${SECONDS}s: $archive"
fi

app="$archive/Products/Applications/NiftyOutfitNook.app"
binary="$app/NiftyOutfitNook"
failed=0
fail() {
    echo "FAIL: $1" >&2
    failed=1
}

# The entitlements to check, and where they came from. A signature made by the linker alone carries
# none, so it counts as unsigned.
entitlements="$(mktemp)"
trap 'rm -f "$entitlements"' EXIT
if signature="$(codesign -d --verbose=2 "$app" 2>&1)" && [[ "$signature" != *linker-signed* ]]; then
    entitlements_from="the archive's signature"
    codesign -d --entitlements - --xml "$app" >"$entitlements" 2>/dev/null
elif [[ $check_only -eq 1 ]]; then
    echo "FAIL: $archive isn't signed, so it doesn't say which entitlements it was built with. Run this without --check." >&2
    exit 1
else
    # Only this one setting is read: the rest of the output can hold values from Secrets.xcconfig.
    entitlements_from="$(xcodebuild archive "${archive_args[@]}" -showBuildSettings -json 2>/dev/null | python3 -c '
import json, sys
for item in json.load(sys.stdin):
    if item["target"] == "NiftyOutfitNook":
        print(item["buildSettings"].get("CODE_SIGN_ENTITLEMENTS", ""))
')"
    if [[ ! -f "$entitlements_from" ]]; then
        echo "FAIL: the build settings name no entitlements file that exists: '$entitlements_from'" >&2
        exit 1
    fi
    cp "$entitlements_from" "$entitlements"
fi

# Info.plist, the privacy manifest and the entitlements, read with plistlib.
python3 - "$app/Info.plist" "$app/PrivacyInfo.xcprivacy" "$entitlements" "$entitlements_from" <<'PY' || failed=1
import plistlib
import re
import sys

info_path, privacy_path, entitlements_path, entitlements_from = sys.argv[1:5]
problems = []

with open(info_path, "rb") as f:
    info = plistlib.load(f)
expected = {
    "CFBundleIdentifier": "com.jsayram.niftyoutfitnook",
    "CFBundleDisplayName": "Outfit Nook",
    "CFBundleShortVersionString": "0.1.0",
    "ITSAppUsesNonExemptEncryption": False,
    "MinimumOSVersion": "26.0",
}
for key, value in expected.items():
    if info.get(key) != value:
        problems.append(f"Info.plist {key} is {info.get(key)!r}, expected {value!r}")
build = info.get("CFBundleVersion", "")
if not re.fullmatch(r"[0-9]+(\.[0-9]+){0,2}", build):
    problems.append(f"build number {build!r} isn't one to three whole numbers")
if info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {}).get("CFBundleIconName") != "AppIcon":
    problems.append("no AppIcon in CFBundleIcons")
if info.get("UILaunchScreen", {}).get("UIColorName") != "LaunchBackground":
    problems.append("the launch screen isn't the LaunchBackground colour")
# The only permissions the app asks for, with their words: the camera (Phase 22a; picking photos
# uses the system picker, which needs no key) and approximate location while in use, for the
# weather (Phase 29), which must stay reduced accuracy.
allowed_permissions = {
    "NSCameraUsageDescription": "Take photos of your clothes to add them to your closet, and take your try-on photo if you set one up.",
    "NSLocationWhenInUseUsageDescription": "Your rough location gets the forecast, so outfit ideas suit the weather. It's used only for the forecast and isn't saved.",
}
if info.get("NSLocationDefaultAccuracyReduced") is not True:
    problems.append("Info.plist doesn't ask for reduced location accuracy (NSLocationDefaultAccuracyReduced)")
for key in ("NSLocationAlwaysAndWhenInUseUsageDescription", "NSLocationAlwaysUsageDescription"):
    if key in info:
        problems.append(f"Info.plist asks for always-on location: {key}")
for key, words in allowed_permissions.items():
    if info.get(key) != words:
        problems.append(f"Info.plist {key} is {info.get(key)!r}, expected {words!r}")
for key in info:
    if key == "NSAppTransportSecurity":
        problems.append("Info.plist has an App Transport Security key")
    if key.endswith("UsageDescription") and key not in allowed_permissions:
        problems.append(f"Info.plist asks for a permission: {key}")
    if key == "UIBackgroundModes":
        problems.append("Info.plist has background modes")

with open(privacy_path, "rb") as f:
    privacy = plistlib.load(f)
if privacy.get("NSPrivacyTracking") is not False:
    problems.append("privacy manifest: NSPrivacyTracking isn't false")
if privacy.get("NSPrivacyTrackingDomains"):
    problems.append("privacy manifest lists tracking domains")
# PM1: exactly the data the app sends, as closet compliance/PRIVACY_MANIFEST.md lists it. Each type:
# linked to her, never tracking, and its purposes. A new type, or a changed one, fails until it's
# declared here too.
APP = "NSPrivacyCollectedDataTypePurposeAppFunctionality"
expected_collected = {
    "NSPrivacyCollectedDataTypeUserID": (True, [APP]),
    "NSPrivacyCollectedDataTypeDeviceID": (True, [APP]),
    "NSPrivacyCollectedDataTypeEmailAddress": (True, [APP]),
    "NSPrivacyCollectedDataTypeCustomerSupport": (True, [APP]),
    "NSPrivacyCollectedDataTypeOtherUserContent": (True, [APP]),
    "NSPrivacyCollectedDataTypeHealth": (True, [APP]),
    "NSPrivacyCollectedDataTypePurchaseHistory": (True, [APP]),
    "NSPrivacyCollectedDataTypeCrashData": (True, [APP]),
    "NSPrivacyCollectedDataTypePerformanceData": (True, [APP]),
    "NSPrivacyCollectedDataTypeProductInteraction": (False, ["NSPrivacyCollectedDataTypePurposeAnalytics"]),
    "NSPrivacyCollectedDataTypePhotosorVideos": (True, [APP, "NSPrivacyCollectedDataTypePurposeOther"]),
}
collected = {}
for item in privacy.get("NSPrivacyCollectedDataTypes", []):
    kind = item.get("NSPrivacyCollectedDataType")
    if kind in collected:
        problems.append(f"privacy manifest lists {kind} twice")
    if item.get("NSPrivacyCollectedDataTypeTracking") is not False:
        problems.append(f"privacy manifest: {kind} isn't marked as not tracking")
    collected[kind] = (item.get("NSPrivacyCollectedDataTypeLinked"), item.get("NSPrivacyCollectedDataTypePurposes"))
if collected != expected_collected:
    problems.append(f"privacy manifest collected data changed: {collected}")
apis = {
    item["NSPrivacyAccessedAPIType"]: item["NSPrivacyAccessedAPITypeReasons"]
    for item in privacy.get("NSPrivacyAccessedAPITypes", [])
}
if apis != {
    "NSPrivacyAccessedAPICategoryUserDefaults": ["CA92.1"],
    "NSPrivacyAccessedAPICategoryDiskSpace": ["E174.1"],
}:
    problems.append(f"privacy manifest APIs changed: {apis}")

with open(entitlements_path, "rb") as f:
    data = f.read()
# A signature with no entitlements at all reads as nothing.
entitlements = plistlib.loads(data) if data.strip() else {}
if entitlements_from == "the archive's signature":
    # Signing adds these from the team and the provisioning profile; the app doesn't ask for them.
    for key in (
        "application-identifier",
        "com.apple.developer.team-identifier",
        "get-task-allow",
        "beta-reports-active",
    ):
        entitlements.pop(key, None)
if entitlements != {
    "com.apple.developer.default-data-protection": "NSFileProtectionComplete",
    "com.apple.developer.applesignin": ["Default"],
    # S2: App Attest. A shipped app always uses Apple's production environment.
    "com.apple.developer.devicecheck.appattest-environment": "production",
}:
    problems.append(f"entitlements changed (from {entitlements_from}): {entitlements}")

for problem in problems:
    print(f"FAIL: {problem}", file=sys.stderr)
if problems:
    sys.exit(1)
print(f"Info.plist, privacy manifest and entitlements: as expected (build {build}; entitlements from {entitlements_from})")
PY

# Nothing from the tests ships.
extras="$(find "$app" \( -name '*.xctest' -o -name 'Frameworks' -o -name 'PlugIns' -o -iname '*snapshot*' \) -print)"
if [[ -n "$extras" ]]; then
    fail "the app contains test code, frameworks or plug-ins: $extras"
fi
if otool -L "$binary" | grep -E -i "xctest|/Testing\.framework|snapshot"; then
    fail "the binary links a test framework"
fi
# Not `strings | grep -q`: under pipefail, grep stopping early makes strings die of SIGPIPE and the
# check pass by mistake (Phase 20a).
if grep -q "/Users/" <<<"$(strings "$binary")"; then
    fail "the binary holds a path from the build Mac"
fi
scripts/check-release.sh "$binary" || failed=1

dsym="$archive/dSYMs/NiftyOutfitNook.app.dSYM"
if [[ ! -d "$dsym" ]]; then
    fail "no dSYM in the archive"
fi

if [[ $failed -ne 0 ]]; then
    exit 1
fi
echo "Sizes: app $(du -sh "$app" | cut -f1), binary $(du -sh "$binary" | cut -f1), dSYM $(du -sh "$dsym" | cut -f1)"
echo "The archive is ready to check by hand: $archive"
