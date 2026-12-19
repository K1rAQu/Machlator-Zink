#!/bin/sh
# Downloads a Mesa release and checks it against the keys of Mesa's release maintainers (keys/).
#   sh scripts/fetch_mesa.sh <version, e.g. 26.3.2> <output dir>
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
VERSION=$1
OUT=$2
NAME=mesa-$VERSION.tar.xz
echo "$VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "not a Mesa release version: $VERSION" >&2; exit 1; }
mkdir -p "$OUT"
for f in "$NAME" "$NAME.sig"; do
  [ -s "$OUT/$f" ] || curl -fsSL --retry 3 -o "$OUT/$f" "https://archive.mesa3d.org/$f"
done
# A keyring of its own, holding those keys alone: whoever else signed the file fails here.
GNUPGHOME=$(mktemp -d)
export GNUPGHOME
trap 'rm -rf "$GNUPGHOME"' EXIT
gpg --batch --quiet --import "$HERE/keys/release-maintainers-keys.asc"
gpg --batch --verify "$OUT/$NAME.sig" "$OUT/$NAME" || {
  echo "$NAME: the signature is not one of a Mesa release maintainer. If Mesa has a new one, take the new" >&2
  echo "https://docs.mesa3d.org/release-maintainers-keys.asc into keys/ after checking it." >&2
  rm -f "$OUT/$NAME" "$OUT/$NAME.sig"
  exit 1
}
