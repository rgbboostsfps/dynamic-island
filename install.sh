#!/bin/zsh
# Builds the finished version and puts it in your Applications folder. Run it again after any change.
set -e
cd "${0:A:h}"
echo "Building. This can take a minute..."
if ! xcodebuild -project DynamicIsland.xcodeproj -scheme DynamicIsland -configuration Release \
    -derivedDataPath build/release build > build/install.log 2>&1; then
    grep -E "error:" build/install.log | sort -u | head
    echo "The build failed. The full log is in build/install.log"
    exit 1
fi
app="$HOME/Applications/Dynamic Island.app"
mkdir -p "$HOME/Applications"
# Quit a running copy first, so it is not replaced while in use.
pkill -x DynamicIsland || true
sleep 1
rm -rf "$app"
ditto "build/release/Build/Products/Release/DynamicIsland.app" "$app"
open "$app"
echo "Installed in $app and opened."
