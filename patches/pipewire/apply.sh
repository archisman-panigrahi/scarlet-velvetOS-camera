#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Add device-rotation.hpp to PipeWire's libcamera plugin and call it for every finished frame.
# usage: apply.sh <PipeWire source folder>
# One script instead of a patch, because the code to change sits in different files:
# libcamera-utils.cpp in PipeWire 1.4 (Debian 13), libcamera-source.cpp in 1.6 and later (Debian 14).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dir=${1:?usage: apply.sh <PipeWire source folder>}/spa/plugins/libcamera
include='#include <libcamera/control_ids.h>'
anchor='b->h->dts_offset = 0;'
file=$(grep -lF "$anchor" "$dir"/*.cpp) || { echo "This PipeWire version is not supported."; exit 1; }
for text in "$include" "$anchor"; do
  [ "$(grep -cF "$text" "$file")" = 1 ] || { echo "This PipeWire version is not supported: '$text' not found once."; exit 1; }
done
# The line after the anchor closes "if (b->h) {"
[ "$(grep -A1 -F "$anchor" "$file" | tail -1)" = $'\t}' ] || { echo "This PipeWire version is not supported."; exit 1; }
cp "$here/device-rotation.hpp" "$dir/"
sed -i "\|^$include|a\\
\\
#include \"device-rotation.hpp\"
/$anchor/{n;a\\
\\
\\t/* The device may have been turned since the last frame */\\
\\tfollow_device_rotation(b->videotransform, impl->config->orientation, *impl->camera);
}" "$file"
[ "$(grep -c 'follow_device_rotation(\|"device-rotation.hpp"' "$file")" = 2 ] || { echo "Could not change $file"; exit 1; }
echo "changed: $(basename "$file")"
