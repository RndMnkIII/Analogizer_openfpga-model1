#!/bin/sh
# 15 kHz converter bench (Verilator 5). Usage: sim/analogizer/run_scan15.sh [RING] [MODE] [FRAMES]
#   16 2 -> 262/263 (15.1 kHz)   24 1 -> 268/269 (15.5 kHz)   32 0 -> 273/274 (15.75 kHz)
set -e
root=$(cd "$(dirname "$0")/../.." && pwd)
ring=${1:-16}; mode=${2:-2}; frames=${3:-40}; obj="$root/build/scan15_$ring"
mkdir -p "$obj"
verilator --binary --timing -Wno-fatal -Wno-lint -Wno-style --top-module tb_m1_scan15 -GRING=$ring --Mdir "$obj" \
  "$root/sim/analogizer/tb_scan15_pocket.sv" "$root/rtl/analogizer/m1_scan15_pocket.sv" \
  "$root/third_party/sega-model1-mister/rtl/video/m1_video_timing.sv" -o tb > "$obj/build.log"
"$obj/tb" +mode=$mode +frames=$frames +cad=0
