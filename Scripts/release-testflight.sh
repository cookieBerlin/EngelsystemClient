#!/usr/bin/env bash
# Archives the app and uploads it to App Store Connect for TestFlight (ADR 0018, docs/release.md). The signing uses the
# Apple account signed in to Xcode; no API key is needed. The version commit and the tests come before this script.
# Usage: Scripts/release-testflight.sh [--dry-run | --export-only | --publish]
#   (no option)    check, archive, ask, upload, then ask again for --publish
#   --dry-run      check and archive without signing; problems that would stop a release are only warnings
#   --export-only  like a release, but the signed app stays in build/testflight/export instead of being uploaded
#   --publish      only the Git tag and the GitHub Release of the last upload
# Without a terminal, the two questions are answered by CONFIRM_UPLOAD and CONFIRM_PUBLISH, each "<version> (<build>)".
set -euo pipefail
cd "$(dirname "$0")/.."

mode="${1:-release}"
case "$mode" in
  release | --dry-run | --export-only | --publish) ;;
  *) sed -n '2,10p' "$0" >&2; exit 2 ;;
esac

out=build/testflight
uploaded="$out/uploaded"

fail() { echo "error: $1" >&2; exit 1; }
problem() { if [[ "$mode" == --dry-run ]]; then echo "warning: $1" >&2; else fail "$1"; fi; }

confirm() { # question, expected answer, answer given in the environment
  local answer="$3"
  if [[ -z "$answer" && -t 0 ]]; then read -r -p "$1 Type \"$2\" to continue: " answer; fi
  [[ "$answer" == "$2" ]]
}

changelog_section() { # version, commit
  git show "$2:CHANGELOG.md" | awk -v head="## [$1] - " 'index($0, head) == 1 { f = 1; next } /^## \[|^\[Unreleased\]:/ { f = 0 } f' |
    sed '/./,$!d'
}

tag_name() { # version, build, commit: v<version>, or v<version>-<build> for a further build of the same version
  if git rev-parse -q --verify "refs/tags/v$1" > /dev/null && [[ "$(git rev-parse "v$1^{commit}")" != "$3" ]]; then
    echo "v$1-$2"
  else
    echo "v$1"
  fi
}

run() { # log name, command...
  local log="$out/$1.log"; shift
  if ! caffeinate -i "$@" > "$log" 2>&1; then
    grep -E 'error:|\*\* ' "$log" | head -20 >&2
    fail "failed, see $log"
  fi
}

publish() {
  [[ -f "$uploaded" ]] || fail "no upload to publish ($uploaded is missing)"
  local version build commit tag title
  read -r version build commit < "$uploaded"
  tag="$(tag_name "$version" "$build" "$commit")"
  title="Version $version"
  [[ "$tag" == "v$version" ]] || title="$title (build $build)"
  if ! confirm "Push the tag $tag and create the GitHub Release \"$title\"?" "$version ($build)" "${CONFIRM_PUBLISH:-}"; then
    echo "Not published. Later: Scripts/release-testflight.sh --publish"
    return
  fi
  changelog_section "$version" "$commit" > "$out/notes.md"
  if ! git rev-parse -q --verify "refs/tags/$tag" > /dev/null; then
    { echo "Version $version (build $build)"; echo; cat "$out/notes.md"; } > "$out/tag-message"
    git tag -a "$tag" "$commit" --cleanup=verbatim -F "$out/tag-message" # verbatim keeps the "###" headings
  fi
  git push origin "refs/tags/$tag"
  gh release create "$tag" --verify-tag --title "$title" --notes-file "$out/notes.md"
}

if [[ "$mode" == --publish ]]; then
  publish
  exit 0
fi

# Checks
commit="$(git rev-parse HEAD)"
short="$(git rev-parse --short HEAD)"
build="$(git rev-list --count HEAD)" # the same number Scripts/embed-build-info.sh stamps
versions="$(sed -nE 's/.*MARKETING_VERSION = ([0-9.]+);.*/\1/p' EngelsystemClient.xcodeproj/project.pbxproj | sort -u)"
[[ "$(wc -l <<< "$versions")" -eq 1 && -n "$versions" ]] || fail "the targets have different versions: $versions"
version="$versions"

git fetch -q --tags origin
[[ "$(git branch --show-current)" == main ]] || problem "not on main"
[[ -z "$(git status --porcelain)" ]] || problem "the working tree is not clean"
[[ "$commit" == "$(git rev-parse origin/main)" ]] || problem "main and origin/main differ (push or pull first)"
[[ -z "$(git tag --points-at HEAD)" ]] || problem "this commit is already released: $(git tag --points-at HEAD | xargs)"
[[ -n "$(changelog_section "$version" HEAD)" ]] || problem "CHANGELOG.md has no section \"## [$version] - <date>\""

if [[ "$mode" == release && -f "$uploaded" && "$(cut -d' ' -f3 "$uploaded")" == "$commit" ]]; then
  fail "this commit is already uploaded; use --publish for the tag and the GitHub Release"
fi

# Everything but the note about the last upload, which --publish needs.
rm -rf "$out/export" "$out/DerivedData" "$out/EngelsystemClient.xcarchive" "$out/ExportOptions.plist"
mkdir -p "$out"
python3 - "$version" docs/release.md > "$out/what-to-test.txt" << 'PY' || problem "docs/release.md has no \"What to Test\" text for $version"
import re, sys
match = re.search(r'\*\*What to Test\*\*[^\n]*version ' + re.escape(sys.argv[1]) + r': "(.*?)"\n', open(sys.argv[2], encoding="utf-8").read(), re.S)
if not match:
    sys.exit(1)
print(re.sub(r"\s*\n\s*", " ", match.group(1)))
PY

# Archive. A real one goes where the Xcode Organizer lists it, which also keeps its symbols for crash reports.
archive="$out/EngelsystemClient.xcarchive"
signing=(CODE_SIGNING_ALLOWED=NO)
if [[ "$mode" != --dry-run ]]; then
  signing=(-allowProvisioningUpdates)
  [[ "$mode" == release ]] && archive="$HOME/Library/Developer/Xcode/Archives/$(date +%F)/EngelsystemClient $version ($build) $(date +%H.%M.%S).xcarchive"
fi
echo "Archiving $version ($build), commit $short"
run archive xcodebuild archive -scheme EngelsystemClient -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$out/DerivedData" -archivePath "$archive" "${signing[@]}"

# All three bundles must carry the version, the build number and the commit.
app="$archive/Products/Applications/EngelsystemClient.app"
watch="$app/Watch/EngelsystemClient Watch App.app"
for bundle in "$app" "$watch" "$watch/PlugIns/EngelsystemComplication.appex"; do
  found="$(for key in CFBundleShortVersionString CFBundleVersion GitCommitHash; do plutil -extract "$key" raw "$bundle/Info.plist"; done | xargs)"
  [[ "$found" == "$version $build $short" ]] || fail "$(basename "$bundle") has \"$found\", expected \"$version $build $short\""
done
[[ "$(git rev-parse HEAD)" == "$commit" ]] || fail "HEAD moved while archiving"

last_tag="$(git describe --tags --abbrev=0 --match 'v*' 2> /dev/null || true)"
echo
echo "Version $version ($build), commit $short, last release ${last_tag:-none}"
echo "iPhone app, Watch app and complication match"
if [[ -n "$last_tag" ]]; then
  models="$(git diff --name-only "$last_tag" HEAD -- '*/Persistence/Instance.swift' '*/Persistence/NotificationLeadTimeSettings.swift' | xargs -n1 basename | xargs)"
  [[ -z "$models" ]] || echo "CloudKit: $models changed since $last_tag; deploy the schema first if a stored field changed (docs/release.md)"
fi
echo "Not checked here: the tests on stock simulators (docs/release.md)"
echo

if [[ "$mode" == --dry-run ]]; then
  echo "Dry run: not signed, not uploaded"
  exit 0
fi

destination=upload
[[ "$mode" == --export-only ]] && destination=export
options="$out/ExportOptions.plist"
plutil -create xml1 "$options"
plutil -insert method -string app-store-connect "$options"
plutil -insert destination -string "$destination" "$options"
plutil -insert signingStyle -string automatic "$options"
plutil -insert manageAppVersionAndBuildNumber -bool false "$options"

if [[ "$mode" == release ]] &&
  ! confirm "Upload this build to App Store Connect?" "$version ($build)" "${CONFIRM_UPLOAD:-}"; then
  echo "Not uploaded. The archive is in the Xcode Organizer: $archive"
  exit 1
fi
run export xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$options" -exportPath "$out/export" \
  -allowProvisioningUpdates
if [[ "$mode" == --export-only ]]; then
  echo "Signed, not uploaded: $out/export"
  exit 0
fi

echo "$version $build $commit" > "$uploaded"
rm -rf "$out/DerivedData"
echo "Uploaded $version ($build). In App Store Connect: paste $out/what-to-test.txt into \"What to Test\" and assign the groups."
echo
publish
