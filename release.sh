#!/bin/sh
set -eu
cd "$(dirname "$0")"

case "${1-}" in
  "") publish=true ;;
  --no-publish) publish=false ;;
  *) echo "usage: $0 [--no-publish]" >&2; exit 2 ;;
esac

fail() { echo "error: $*" >&2; exit 1; }

if [ -f .env ]; then . ./.env; fi
[ -n "${NOTARY_KEY_ID-}" ] && [ -n "${NOTARY_ISSUER_ID-}" ] && [ -n "${NOTARY_KEY_PATH-}" ] \
  || fail "set NOTARY_KEY_ID, NOTARY_ISSUER_ID and NOTARY_KEY_PATH, in the environment or .env, to an App Store Connect API key"
[ -r "$NOTARY_KEY_PATH" ] || fail "cannot read the API key $NOTARY_KEY_PATH"
notarytool() {
  command=$1; shift
  xcrun notarytool "$command" "$@" --key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID"
}

project=Analemma.xcodeproj/project.pbxproj
version=$(sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' "$project" | sort -u)
team=$(sed -n 's/.*DEVELOPMENT_TEAM = \(.*\);/\1/p' "$project" | sort -u)
echo "$version" | grep -Eqx '[0-9]+(\.[0-9]+)+' || fail "no single MARKETING_VERSION in $project"
tag=v$version
commit=$(git rev-parse HEAD)

security find-identity -v -p codesigning | grep -q "Developer ID Application: .*($team)" \
  || fail "no Developer ID Application certificate for team $team in the keychain"

if $publish; then
  git diff --quiet HEAD || fail "commit your changes first"
  [ -z "$(git status --porcelain -- Analemma Analemma.xcodeproj DimmerCore)" ] || fail "untracked files would end up in the app"
  [ "$(git branch --show-current)" = main ] || fail "releases are made from main"
  gh auth status >/dev/null || fail "sign in with 'gh auth login'"
  repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
  [ "$(gh repo view --json visibility --jq .visibility)" = PUBLIC ] || fail "$repo is not public, so nobody could download the release"
  git fetch --quiet --tags origin main
  git merge-base --is-ancestor FETCH_HEAD "$commit" || fail "origin/main has commits that main does not"
  if git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then fail "$tag is already released; bump MARKETING_VERSION"; fi
fi

swift test --package-path DimmerCore

out=dist/release
app=$out/Analemma.app
zip=$out/Analemma-$version-arm64.zip
rm -rf "$out"
mkdir -p "$out"

xcodebuild -project Analemma.xcodeproj -scheme Analemma -configuration Release \
  -derivedDataPath .build/xcode-release -destination 'generic/platform=macOS' ARCHS=arm64 \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS=--timestamp clean build
ditto .build/xcode-release/Build/Products/Release/Analemma.app "$app"
codesign --verify --strict --verbose=2 "$app"

echo "Notarizing $version"
ditto -c -k --keepParent "$app" "$zip"
notarytool submit "$zip" --wait --output-format plist >"$out/notary.plist"
if [ "$(plutil -extract status raw "$out/notary.plist")" != Accepted ]; then
  notarytool log "$(plutil -extract id raw "$out/notary.plist")" >&2 || true
  fail "Apple did not accept the app"
fi
xcrun stapler staple "$app"
spctl --assess --type execute --verbose=2 "$app"

rm "$zip"
ditto -c -k --keepParent "$app" "$zip"
sha256=$(shasum -a 256 "$zip" | cut -d ' ' -f 1)
echo "Built $(pwd)/$zip"
echo "sha256 $sha256"
$publish || exit 0

{
  if previous=$(git describe --tags --abbrev=0 --match 'v*' "$commit" 2>/dev/null); then
    git log --reverse --format='- %s' "$previous..$commit" -- . ':!Casks'
  else
    echo "First release."
  fi
  cat <<EOF

Requires macOS 26 or later on Apple Silicon. See the [README](https://github.com/$repo#install) for how to install it.
EOF
} >"$out/notes.md"

printf 'Press enter to push main and publish %s, or Ctrl-C to stop: ' "$tag"
read -r _
git push origin "$commit:refs/heads/main"
gh release create "$tag" "$zip" --target "$commit" --title "Analemma $version" --notes-file "$out/notes.md"
git fetch --quiet --tags origin

cask=Casks/analemma.rb
sed -i '' -e "s/^  version \".*\"/  version \"$version\"/" -e "s/^  sha256 \".*\"/  sha256 \"$sha256\"/" "$cask"
git commit --quiet -m "Update the cask to $version" -- "$cask"
[ "$(git rev-parse HEAD^)" = "$commit" ] || fail "$tag is published, but main got other commits meanwhile; push main to update the cask"
git push origin HEAD:refs/heads/main
