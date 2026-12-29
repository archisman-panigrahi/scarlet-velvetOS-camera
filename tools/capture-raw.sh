#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Raw 10-bit Bayer capture through rkisp1, without libcamera. Run on the tablet.
# usage: capture-raw.sh rear|front <test_pattern 0..> <output file>
set -eu
case $1 in
  rear)  S="ov5695 7-0036"; O="ov2685 7-003c"; W=2592; H=1944 ;;
  front) S="ov2685 7-003c"; O="ov5695 7-0036"; W=1600; H=1200 ;;
  *) echo "rear or front"; exit 1 ;;
esac
for m in /dev/media*; do media-ctl -d $m -p 2>/dev/null | grep -q '^driver *rkisp1' && M=$m; done
F=SBGGR10_1X10/${W}x${H}
mc() { media-ctl -d $M "$@"; }
mc -l "'$O':0->'rkisp1_csi':0[0]"
mc -l "'$S':0->'rkisp1_csi':0[1]"
mc -l "'rkisp1_isp':2->'rkisp1_resizer_selfpath':0[0]"
mc -l "'rkisp1_isp':2->'rkisp1_resizer_mainpath':0[1]"
mc -V "'$S':0[fmt:$F]"
mc -V "'rkisp1_csi':0[fmt:$F]"
mc -V "'rkisp1_isp':0[fmt:$F crop:(0,0)/${W}x${H}]"
mc -V "'rkisp1_isp':2[fmt:$F crop:(0,0)/${W}x${H}]"
mc -V "'rkisp1_resizer_mainpath':0[fmt:$F crop:(0,0)/${W}x${H}]"
mc -V "'rkisp1_resizer_mainpath':1[fmt:$F]"
V=$(mc -e rkisp1_mainpath); SD=$(mc -e "$S")
v4l2-ctl -d $SD -c test_pattern=$2
trap 'v4l2-ctl -d $SD -c test_pattern=0' EXIT
v4l2-ctl -d $V --set-fmt-video=width=$W,height=$H,pixelformat=BG10
timeout 15 v4l2-ctl -d $V --stream-mmap=4 --stream-skip=5 --stream-count=10 --stream-to="$3.all" --verbose 2>&1 | grep -E 'fps|error|fail' | tail -3 || true
tail -c $((W*H*2)) "$3.all" > "$3"; rm -f "$3.all"
echo "$1: $(stat -c %s "$3") bytes, expected $((W*H*2))"
