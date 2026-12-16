#!/bin/bash
# Builds Siege Squad for the iPhone with the Xcode on this Mac. Guide: Docs/RELEASE.md
#
#   Tools/build_ios.sh           makes the Xcode project and opens it: pick your iPhone, press Run
#   Tools/build_ios.sh upload    builds the app and sends it to TestFlight
#   Tools/build_ios.sh check     builds the app without signing and checks it, needs no Apple account
#
# Works on a copy in ~/Library/Caches/siege-squad-ios (IOS_WORK changes the place), so the project
# stays untouched and the Team ID never gets into the public repository. Builds the files as they
# are on this Mac, committed or not.
# GODOT=/path/to/Godot picks another Godot. The right version is downloaded if it is missing.
set -euo pipefail

mode="${1:-xcode}"
case "$mode" in xcode | upload | check) ;; *) sed -n '2,12s/^# \{0,1\}//p' "$0"; exit 2 ;; esac

repo="$(cd "$(dirname "$0")/.." && pwd)"
work="${IOS_WORK:-$HOME/Library/Caches/siege-squad-ios}"
project="$work/project"
xcode="$work/xcode"
archive="$work/SiegeSquad.xcarchive"
logs="$work/logs"

say() { printf '\n== %s\n' "$*"; }
fail() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }
# Runs a command with its output in a log and shows the log's end if the command fails.
logged() {
  local log="$logs/$1.log"
  shift
  "$@" > "$log" 2>&1 || { tail -n 40 "$log" >&2; fail "see $log"; }
}

[ "$(uname)" = Darwin ] || fail "this needs a Mac with Xcode. Without one, use the GitHub workflow."
mkdir -p "$work" "$logs"

say "Checking Xcode"
xcodebuild -version 2> /dev/null || fail "Xcode is not ready. Install it from the App Store, open it once, then run:
  sudo xcode-select -s /Applications/Xcode.app"
xcodebuild -showsdks 2> /dev/null | grep -q iphoneos || fail "Xcode has no iOS platform. Run:
  xcodebuild -downloadPlatform iOS"
sdk="$(xcrun --sdk iphoneos --show-sdk-version)"
[ "${sdk%%.*}" = 26 ] || echo "NOTE: the TestFlight builds were made with the iOS 26 SDK, this is $sdk.
      From 27 on iOS may resize the game, so look at the layout (Docs/RELEASE.md)."

team=DRYRUN0000 # The exporter refuses an empty Team ID.
if [ "$mode" != check ]; then
  team="${APPLE_TEAM_ID:-$(cat "$work/team_id" 2> /dev/null || true)}"
  if [ -z "$team" ]; then
    read -r -p "Your Team ID (10 characters, developer.apple.com/account, Membership details): " team
  fi
  [[ "$team" =~ ^[A-Z0-9]{10}$ ]] || fail "'$team' is not a Team ID."
  printf '%s\n' "$team" > "$work/team_id"
fi

say "Checking Godot"
# The version and the checksums stand in one place, the GitHub build uses the same.
pins="$repo/.github/actions/setup-godot/action.yml"
pin() { sed -n "s/^ *$1: *//p" "$pins"; }
version="$(pin GODOT_VERSION)"
[ -n "$version" ] || fail "no GODOT_VERSION in $pins"
fetch() { # <file> <sha512>
  echo "Downloading $1"
  curl --fail --location --retry 5 --progress-bar --output "$work/$1" \
    "https://github.com/godotengine/godot-builds/releases/download/$version/$1"
  echo "$2  $work/$1" | shasum -a 512 --check > /dev/null || fail "$1 has the wrong checksum."
}
is_right_godot() { [ -x "$1" ] && [[ "$("$1" --version 2> /dev/null)" == "${version/-/.}".* ]]; }

godot="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
if ! is_right_godot "$godot"; then
  [ -z "${GODOT:-}" ] || fail "GODOT=$GODOT is not Godot $version."
  godot="$work/godot-$version/Godot.app/Contents/MacOS/Godot"
  if ! is_right_godot "$godot"; then
    editor="Godot_v${version}_macos.universal.zip"
    fetch "$editor" "$(pin SHA512_MACOS)"
    rm -rf "$work/godot-$version"
    unzip -q "$work/$editor" -d "$work/godot-$version"
    rm "$work/$editor"
  fi
fi
templates="$HOME/Library/Application Support/Godot/export_templates/${version/-/.}"
if [ ! -f "$templates/ios.zip" ]; then
  package="Godot_v${version}_export_templates.tpz"
  fetch "$package" "$(pin SHA512_TEMPLATES)"
  mkdir -p "$templates"
  unzip -q -o -j "$work/$package" templates/ios.zip templates/version.txt -d "$templates"
  rm "$work/$package"
fi
echo "$godot"

say "Making the Xcode project"
rsync -a --delete --exclude /.git --exclude /.godot --exclude /build --exclude /android \
  --exclude .DS_Store "$repo/" "$project/"
TEAM_ID="$team" perl -pi -e \
  's/^application\/app_store_team_id=.*/application\/app_store_team_id="$ENV{TEAM_ID}"/' \
  "$project/export_presets.cfg"
rm -rf "$xcode"
mkdir -p "$xcode"
logged import "$godot" --headless --path "$project" --import
logged export "$godot" --headless --path "$project" --export-release iOS "$xcode/SiegeSquad.ipa"
# Godot exports a project with broken scripts without failing.
if grep "SCRIPT ERROR" "$logs/export.log"; then fail "the project has script errors, see $logs/export.log"; fi
[ -d "$xcode/SiegeSquad.xcodeproj" ] || fail "Godot made no Xcode project, see $logs/export.log"
# Run and Archive use Release, where Godot names the distribution certificate. Xcode refuses that
# together with automatic signing. The upload signs the app again with the right one.
perl -pi -e 's/(CODE_SIGN_IDENTITY = )"Apple Distribution"/$1"Apple Development"/' \
  "$xcode/SiegeSquad.xcodeproj/project.pbxproj"

if [ "$mode" = xcode ]; then
  open "$xcode/SiegeSquad.xcodeproj"
  say "Xcode opens now. Connect the iPhone, pick it at the top of the window and press Run."
  exit 0
fi

# Unsigned on purpose, as on GitHub: the upload signs it with the certificate Apple keeps.
say "Building the app (takes a few minutes)"
rm -rf "$archive"
logged archive xcodebuild archive \
  -project "$xcode/SiegeSquad.xcodeproj" \
  -scheme SiegeSquad \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$archive" \
  -derivedDataPath "$work/derived" \
  CODE_SIGNING_ALLOWED=NO \
  DEAD_CODE_STRIPPING=YES

say "Checking the app"
app="$archive/Products/Applications/SiegeSquad.app"
value() { plutil -extract "$1" raw "$app/Info.plist"; }
wanted="$(sed -n 's|^config/version="\(.*\)"|\1|p' "$repo/project.godot")"
[ "$(lipo -archs "$app/SiegeSquad")" = arm64 ] || fail "the app is not built for the iPhone."
[ -f "$app/SiegeSquad.pck" ] || fail "the game data is missing in the app."
[ -f "$app/PrivacyInfo.xcprivacy" ] || fail "the privacy manifest is missing in the app."
[ "$(value CFBundleIdentifier)" = com.maxroth.siegesquad ] || fail "wrong bundle id."
[ "$(value CFBundleShortVersionString)" = "$wanted" ] || fail "the app is not version $wanted."
echo "Siege Squad $wanted, $(du -sh "$app" | cut -f1 | tr -d ' ')"

if [ "$mode" = check ]; then
  say "Everything works. Nothing was signed or uploaded."
  exit 0
fi

say "Uploading to TestFlight"
options="$work/ExportOptions.plist"
cat > "$options" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$team</string>
  <!-- Xcode asks App Store Connect for the next free build number. -->
  <key>manageAppVersionAndBuildNumber</key><true/>
</dict>
</plist>
PLIST
rm -rf "$work/upload"
if ! xcodebuild -exportArchive -archivePath "$archive" -exportPath "$work/upload" \
  -exportOptionsPlist "$options" -allowProvisioningUpdates > "$logs/upload.log" 2>&1; then
  grep -iE "error" "$logs/upload.log" | tail -n 15 >&2 || true
  fail "the upload failed, see $logs/upload.log
If it is about accounts or signing: Xcode, Settings, Accounts, sign in with your Apple account."
fi
say "Uploaded. It shows up in TestFlight once Apple has processed it."
