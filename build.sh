#!/bin/sh
# Build patched xwayland packages for the version apt would install, or the one given as $1
set -eu

here="$(dirname "$(readlink -f "$0")")"
archive="${XWAYLAND_ARCHIVE:-http://archive.ubuntu.com/ubuntu/pool/main/x/xwayland}"
local_suffix="+patched"
patch_name="pointer-warp-on-unlock.patch"

# Pick the distribution's version: the apt candidate unless given, without epoch for file names
version="${1:-$(apt-cache policy xwayland | awk '/Candidate:/ { print $2 }')}"
version="${version%"$local_suffix"}"
file_version="${version#*:}"
upstream_version="${file_version%-*}"
work="$here/build/$file_version"
echo "building xwayland $version$local_suffix in $work"
rm -rf "$work"
mkdir -p "$work/download"

# Fetch the source package; dpkg-source checks every file against the .dsc checksums
cd "$work/download"
curl -fsSLO "$archive/xwayland_$file_version.dsc"
for file in $(awk '/^Files:/ { listing = 1; next } /^[^ ]/ { listing = 0 } listing { print $3 }' \
    "xwayland_$file_version.dsc"); do
    curl -fsSLO "$archive/$file"
done
dpkg-source -x "xwayland_$file_version.dsc" "$work/xwayland-$upstream_version"

# Add the patch to the quilt series; dpkg-buildpackage applies it before building
source="$work/xwayland-$upstream_version"
cp "$here/$patch_name" "$source/debian/patches/"
echo "$patch_name" >> "$source/debian/patches/series"

# Mark the version with a fixed local suffix that sorts below the next distribution release
distribution="$(dpkg-parsechangelog -l "$source/debian/changelog" -S Distribution)"
{
    echo "xwayland ($version$local_suffix) $distribution; urgency=medium"
    echo
    echo "  * Local build: warp the pointer to the last emulated position when a"
    echo "    pointer lock ends ($patch_name)."
    echo
    echo " -- Morgan Newell Sun <morgan.newell.sun@proton.me>  $(date -R)"
    echo
    cat "$source/debian/changelog"
} > "$source/debian/changelog.new"
mv "$source/debian/changelog.new" "$source/debian/changelog"

# Stop with the install command when build dependencies are missing
cd "$source"
if ! dpkg-checkbuilddeps 2> "$work/missing-build-deps.txt"; then
    echo "missing build dependencies: $(sed -n 's/.*unmet build dependencies: //p' "$work/missing-build-deps.txt")"
    echo "install them, then rerun this script:"
    echo "  sudo apt-get build-dep $source"
    exit 1
fi

# Build binary packages only, logging as it goes
dpkg-buildpackage -us -uc -b -j"$(nproc)" 2>&1 | tee "$work/build.log"
echo "built packages:"
ls "$work"/*.deb
echo "install with:"
echo "  sudo apt-get install --reinstall --allow-downgrades $work/xwayland_${file_version}${local_suffix}_*.deb"
