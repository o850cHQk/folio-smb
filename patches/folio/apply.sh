#!/bin/sh
# Builds the patched folio package and installs it over the repository's.
#
# Needs the build tools (cmake, gcc, make, fakeroot -- already here on
# Omarchy) and your approval for the one pacman call at the end (pkexec
# asks). Run it again after a Folio update: that reinstalls the stock package,
# patch and marker both.

set -eu
here=$(cd "$(dirname "$0")" && pwd)
cd "$here"

if [ ! -f folio-row-button.patch ]; then
    echo "folio-row-button.patch is missing from $here" >&2
    exit 1
fi

echo "Building (a few minutes)..."
makepkg -f --noconfirm --cleanbuild

package=$(ls -t folio-[0-9]*.pkg.tar.zst 2>/dev/null | head -n 1)
if [ -z "$package" ]; then
    echo "Nothing was built; makepkg's output above says why." >&2
    exit 1
fi

echo
echo "Built $package."
echo "Installing it over /usr/bin/folio -- this asks for your approval."
pkexec pacman -U --noconfirm "$here/$package"

echo
echo "Installed. Folio started before this keeps the old binary: start it"
echo "again. The plugin notices the marker by itself and moves the eject onto"
echo "the mount's row."
