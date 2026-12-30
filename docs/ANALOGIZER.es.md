# Soporte Analogizer (build de prueba)

[English](ANALOGIZER.md)

**Estado: compila con Quartus pero todavía no cumple tiempos. Sin probar en hardware.**

RGBS entrelazado a 15 kHz por Analogizer. La pantalla de la Pocket no cambia.
Esta build tiene sonido pero va **sin trucos** (para liberar recursos de la FPGA) y sin `analogizer.bin`.

**SNAC:** dos mandos de SNES, siempre activos, junto con los controles de la Pocket/Dock (datos del jugador 1 en bank0[4], del 2 en bank0[5]).
Compilar: `ANALOGIZER=1 sh tools/build_pocket.sh` (`SEED=n` para otra semilla del fitter). Banco: `sim/analogizer/tb_snes_pad.sv`.

## Instalación
El core es `RndMnkIII.Model1_Analogizer` y se instala junto al original.
1. Descarga `Model1-Analogizer-seedN-SD` (la semilla con mejores tiempos) del workflow `analogizer` de GitHub Actions y copia su contenido en la raíz de la SD.
2. Pon tus ZIP de MAME en `Assets/segamodel1/common/` y ejecuta `python build_roms.py Assets/segamodel1/common` desde la raíz de la tarjeta. Los juegos ya generados para el core original se comparten.
3. Pon los interruptores de salida del Analogizer como para RGBS.

## Vídeo
`m1_scan15_pocket.sv` convierte 496x384 (23,5 kHz, 57,59 Hz) en 480 líneas visibles en dos campos (mezcla 4:5),
sin framebuffer. Dos campos duran exactamente dos frames nativos.

| RING | líneas por campo | frecuencia de línea | M10K (previstos) | D_PX |
|---|---|---|---|---|
| 16 (usado) | 262/263 | 15,12 kHz | 16 | 5750 |
| 24 | 268/269 | 15,46 kHz | 24 a 32 | 9250 |
| 32 | 273/274 | 15,75 kHz | 32 | 12750 |

El raster de Pocket tiene menos borrado vertical que el de MiSTer, por eso 15,75 kHz necesita un anillo más largo.
Algunas TV pueden no sincronizar a 15,12 kHz. El emparejado de campos con la cadencia 3D está desactivado.

## Simulación
`sim/analogizer/run_scan15.sh [RING] [MODO]`. Las tres filas pasan 40 frames sin ningún píxel erróneo.
El módulo de pines `m1_analogizer.sv` no está cubierto por ese banco.

## Créditos
Conversor de retrorepair, incluido en sega-model1-mister de alphanu1 (GPL-3.0-or-later).


## Variante PSX
`SNAC=psx ANALOGIZER=1 sh tools/build_pocket.sh` genera `RndMnkIII.Model1_Analogizer_PSX`: dos mandos de PlayStation en lugar de SNES (el lector del framework, `analogizer_psx.sv` y `dualshock_controller.v`). Pulsa el botón ANALOG del mando para usar los sticks.
Stick izquierdo: volante / palanca de vuelo. R2 / L2 o stick derecho arriba / abajo: acelerador / freno (el stick derecho es analógico). Cruz: acelerador, Cuadrado: freno, L1 / R1: marchas.
Banco: `sim/analogizer/tb_psx_pad.sv`.
`dualshock_controller.v` (K. Degawa y otros) está marcado como freeware no comercial, algo que la GPL no permite combinar: resolverlo antes de publicar una release.
