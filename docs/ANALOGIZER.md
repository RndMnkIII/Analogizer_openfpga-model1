# Analogizer support (test build)

[Español](ANALOGIZER.es.md)

**Status: compiles with Quartus but does not meet timing yet. Not tried on hardware.**

RGBS, 15 kHz interlaced, on the Analogizer. The Pocket screen is unchanged.
This build has sound but **no cheats** (to free FPGA resources) and no `analogizer.bin`.

**SNAC:** two SNES pads, always on, together with the Pocket/Dock controls (player 1 data on bank0[4], player 2 on bank0[5]).
Build: `ANALOGIZER=1 sh tools/build_pocket.sh` (`SEED=n` for another fitter seed). Bench: `sim/analogizer/tb_snes_pad.sv`.

## Installation
The core is `RndMnkIII.Model1_Analogizer` and installs beside the original one.
1. Take `Model1-Analogizer-seedN-SD` (the seed with the best timing) from the `analogizer` workflow in GitHub Actions and copy its contents to the root of the SD card.
2. Put your MAME ZIPs in `Assets/segamodel1/common/` and run `python build_roms.py Assets/segamodel1/common` from the root of the card. Game files already built for the original core are shared.
3. Set the Analogizer's output switches for RGBS.

## Video
`m1_scan15_pocket.sv` turns 496x384 (23.5 kHz, 57.59 Hz) into 480 visible lines in two fields (4:5 blend),
with no frame buffer. Two fields last exactly two native frames.

| RING | lines per field | line rate | M10K (expected) | D_PX |
|---|---|---|---|---|
| 16 (used) | 262/263 | 15.12 kHz | 16 | 5750 |
| 24 | 268/269 | 15.46 kHz | 24 to 32 | 9250 |
| 32 | 273/274 | 15.75 kHz | 32 | 12750 |

The Pocket raster has less vertical blank than MiSTer's, so 15.75 kHz needs a longer ring.
Some TVs may not lock at 15.12 kHz. Field pairing to the 3D image cadence is off.

## Simulation
`sim/analogizer/run_scan15.sh [RING] [MODE]`. All three rows pass over 40 frames with no pixel mismatches.
The pin module `m1_analogizer.sv` is not covered by that bench.

## Credits
Converter by retrorepair, carried by alphanu1's sega-model1-mister (GPL-3.0-or-later).


## PSX variant
`SNAC=psx ANALOGIZER=1 sh tools/build_pocket.sh` makes `RndMnkIII.Model1_Analogizer_PSX`: two PlayStation pads instead of SNES (the framework's reader, `analogizer_psx.sv` and `dualshock_controller.v`). Press the pad's ANALOG button for the sticks.
Left stick: wheel / flight stick. R2 / L2 or right stick up / down: accelerator / brake (the right stick is analog). Cross: accelerator, Square: brake, L1 / R1: shift.
Bench: `sim/analogizer/tb_psx_pad.sv`.
`dualshock_controller.v` (K. Degawa and others) is marked freeware for non-commercial use, which the GPL does not allow to combine: settle this before publishing a release.
