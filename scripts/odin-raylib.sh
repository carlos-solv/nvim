#!/usr/bin/env bash
# Puts a project-local copy of Odin's raylib bindings in <project>/raylib,
# statically linked against the official raylib 6.0 release. Use it with
# `import rl "raylib"` (from the project root) instead of "vendor:raylib".
#
# Needed while Arch ships raylib 6.2 next to Odin bindings made for 6.0.
# Once `odin` catches up, delete <project>/raylib and import vendor:raylib.
set -euo pipefail

VERSION=6.0
NAME="raylib-${VERSION}_linux_amd64"
SHA256=b64ba618a19e7da9e9c0e09bb398ecfd477a77d2d7231901bafc8739d27c08d2

project=${1:?usage: odin-raylib.sh <project-dir>}
dest="$project/raylib"

[[ $(uname -m) == x86_64 ]] || { echo "x86_64 only" >&2; exit 1; }
[[ ! -e $dest ]] || { echo "$dest already exists" >&2; exit 1; }

vendor="$(odin root)"
vendor="${vendor%/}/vendor/raylib"
grep -q "^VERSION :: \"$VERSION\"" "$vendor/raylib.odin" || {
  echo "Odin's bindings are no longer raylib $VERSION: try vendor:raylib" >&2
  exit 1
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
curl -fsSL -o "$tmp/raylib.tar.gz" \
  "https://github.com/raysan5/raylib/releases/download/$VERSION/$NAME.tar.gz"
echo "$SHA256  $tmp/raylib.tar.gz" | sha256sum --check --quiet
tar -xzf "$tmp/raylib.tar.gz" -C "$tmp" "$NAME/lib/libraylib.a"

mkdir -p "$project"
cp -r "$vendor" "$dest"
rm -f "$dest/linux/libraylib.so.600" # link to the system library
cp "$tmp/$NAME/lib/libraylib.a" "$dest/linux/"
sed -i 's/#config(RAYLIB_SHARED, true)/#config(RAYLIB_SHARED, false)/' \
  "$dest/raylib.odin" "$dest/rlgl/rlgl.odin"

echo "Done. In $project use: import rl \"raylib\""
