# Soporte Analogizer (build de prueba)

[English](ANALOGIZER.md)

**Estado: solo simulado. Todavía sin compilar con Quartus ni probar en hardware.**

RGBS entrelazado a 15 kHz por Analogizer. La pantalla de la Pocket no cambia.
Esta primera build va **sin sonido y sin trucos** (para liberar recursos de la FPGA), sin SNAC y sin `analogizer.bin`.

## Instalación
1. Instala el core original 1.0.0 y genera los juegos como indica su README. Guarda una copia de `Cores/Chainy.Model1`.
2. Descarga `model1-analogizer-test` del workflow `analogizer` de GitHub Actions y cópialo sobre la SD.
3. Pon los interruptores de salida del Analogizer como para RGBS. Para volver, restaura la copia.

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
