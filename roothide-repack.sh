#!/usr/bin/env bash
set -euo pipefail
src="${1:?usage: roothide-repack.sh rootless.deb roothide.deb}"
dst="${2:?usage: roothide-repack.sh rootless.deb roothide.deb}"
root="$(mktemp -d)"
trap 'rm -rf "$root"' EXIT

dpkg-deb -R "$src" "$root"
if [[ -d "$root/var/jb" ]]; then
    cp -a "$root/var/jb/." "$root/"
    rm -rf "$root/var"
fi
bundle="$root/Library/ControlCenter/Bundles/PicsewCC.bundle"
test -x "$bundle/PicsewCC"
install_name_tool -id '@loader_path/.jbroot/Library/ControlCenter/Bundles/PicsewCC.bundle/PicsewCC' "$bundle/PicsewCC"

if command -v ldid >/dev/null 2>&1; then
    ldid -S "$bundle/PicsewCC" || true
fi
sed -i.bak 's/^Architecture:.*/Architecture: iphoneos-arm64e/; s/^Version:.*/Version: 0.4.9+roothide.1/' "$root/DEBIAN/control"
rm -f "$root/DEBIAN/control.bak"
mkdir -p "$(dirname "$dst")"
dpkg-deb --build --root-owner-group "$root" "$dst"
