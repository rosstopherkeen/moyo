#!/bin/zsh
# Builds Moyo and installs it to ~/Applications/Moyo.app.
# project.yml -> Moyo.xcodeproj (XcodeGen) -> xcodebuild -> sign -> install.
# Build products live in ~/Library/Developer/Moyo, outside the repo.
#
# Usage: ./build.sh            release build, install
#        ./build.sh --debug    debug build, install
#        ./build.sh --open     install, then quit the running copy and open the new one
set -euo pipefail
here=${0:A:h}
name="Moyo"
derived="$HOME/Library/Developer/$name/DerivedData"
config=Release
[[ " $* " == *" --debug "* ]] && config=Debug

# Sign with your Apple Development certificate when you have one (a free
# Apple ID works: Xcode > Settings > Accounts). Otherwise sign ad hoc.
identity="${SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  identity=$(security find-identity -v -p codesigning 2>/dev/null | grep -m1 -o '"Apple Development: [^"]*"' | tr -d '"' || true)
fi
[[ -n "$identity" ]] || identity=-

# The icon: Icon/AppIcon.icon -> Resources/Assets.car + AppIcon.icns, rebuilt when it changed.
car="$here/Resources/Assets.car"
if [[ ! -f "$car" || -n "$(find "$here/Icon/AppIcon.icon" -newer "$car" | head -1)" ]]; then
  "$here/tools/make_icon.sh"
fi

(cd "$here" && xcodegen generate --quiet)

build_log=$(mktemp)
build_ok=1
xcodebuild -project "$here/$name.xcodeproj" -scheme "$name" -configuration "$config" \
  -derivedDataPath "$derived" -destination 'platform=macOS,arch=arm64' \
  CURRENT_PROJECT_VERSION="$(date +%Y%m%d%H%M)" build > "$build_log" 2>&1 || build_ok=0
grep -E "error:|warning:" "$build_log" | grep -v "^ld: warning: ignoring duplicate" | sort -u || true
[[ "$build_ok" == 1 ]] || { tail -20 "$build_log"; rm -f "$build_log"; echo "build failed"; exit 1; }
rm -f "$build_log"

product="$derived/Build/Products/$config/$name.app"
[[ -d "$product" ]] || { echo "build failed: $product missing"; exit 1; }
# Apple Silicon only.
[[ "$(lipo -archs "$product/Contents/MacOS/$name")" == "arm64" ]] || { echo "build failed: not arm64-only"; exit 1; }

app="$HOME/Applications/$name.app"
mkdir -p "$HOME/Applications"
rm -rf "$app"
cp -R "$product" "$app"
xattr -cr "$app"
codesign --force --options runtime --sign "$identity" "$app" 2>&1 | grep -v "replacing existing signature" || true
codesign --verify --strict "$app"
echo "installed $app (signed: ${identity})"

if [[ " $* " == *" --open "* ]]; then
  osascript -e "quit app \"$name\"" 2>/dev/null || true
  sleep 0.5
  open "$app"
fi
