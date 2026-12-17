# Tetris Duel — 2-Player FPGA (VHDL) & ESP32 Hardware Console

A two-player hardware **Tetris Duel** game implemented on **Xilinx Spartan-6 (`XC6SLX9`) FPGA** boards using **VHDL**, paired with an **ESP32** driving an **ST7735 TFT display** over **UART**. Supports both competitive **2-player UART multiplayer** and **single-player mode**, complete with background music, sound effects, and a multiplexed 4-digit 7-segment score display.

## Demo Video
- Watch the console in action on YouTube: [CE_KMITL_Digital_2568_TetrisDuel](https://youtu.be/O32HJn0rQD0)

## System Architecture

### Dual-UART Communication
- **FPGA ↔ FPGA (`9600` baud):** Synchronizes ready/pause states, game-over detection, and garbage-line attacks between two players (`fpga_comm_controller.vhd`, `uart_tx_9600.vhd`, `uart_rx_9600.vhd`).
- **FPGA → ESP32 (`115200` baud):** Streams serialized `10×20` game-board frames with start/header framing (`0xFF`, `0xA0` tag + active shape code) to the display controller (`display_uart_controller.vhd`, `UART_Tx.vhd`).

### FPGA Core Modules (`Source Code/*.vhd`, 20 MHz clock)
- `tetris_top.vhd` — Top-level integration (6-button input bus: Left, Right, Rotate, Hard Drop, Ready, Pause; single-player & music switches; 4 status LEDs).
- `tetris_game_engine.vhd` — Core FSM game engine handling movement, rotation, collision, line clearing, and multiplayer interactions.
- `tetris_types_pkg.vhd` — Custom VHDL types, constants, and shared package definitions.
- `display_uart_controller.vhd` & `UART_Tx.vhd` — Frame serialization and `115200`-baud UART transmitter for ESP32 display updates.
- `fpga_comm_controller.vhd`, `uart_tx_9600.vhd`, `uart_rx_9600.vhd` — Multiplayer handshake and `9600`-baud UART TX/RX between FPGA boards.
- `tetris_audio_controller.vhd` — Square-wave ROM-based Tetris BGM and game-event SFX driver via FPGA buzzer.
- `seven_segment_display.vhd` — Multiplexed 4-digit 7-segment score display driver (`0–9999`).

### ESP32 Display Firmware (`Source Code/tetris_duel.ino`)
- Receives `115200`-baud frames over `Serial2` (`RXD2 = 16`, `TXD2 = 17`) and renders the `10×20` board on an **ST7735 `128×160` TFT** (`CS = 22`, `DC = 21`, `RST = 19`).
- Supports a toggleable **ghost-piece preview** (`g`) and USB Serial debug panel (`d`, `1`–`4` for FPS, filled cells, frames drawn, and current shape).

## Tech Stack
- **FPGA & HDL:** Xilinx Spartan-6 (`XC6SLX9`), VHDL (Xilinx ISE toolchain)
- **Display Controller:** ESP32 (Arduino C/C++), `Adafruit_GFX`, `Adafruit_ST7735`, `HardwareSerial`
- **Protocols:** Dual UART (`9600` baud FPGA-to-FPGA, `115200` baud FPGA-to-ESP32)
- **Output Peripherals:** ST7735 TFT Display, 4-digit 7-Segment Display, Buzzer, Status LEDs

## Project Documents (`Tetris Duel/`)
- `3. Design Document/TetrisDuelDesignDoc.pdf` — Full design report (architecture, 3D enclosure, module breakdown, testing)
- `3. Design Document/2nd Layer.pdf` — 2nd-layer circuit diagram
- `1. Proposal/TetrisDuelProposal.pdf` — Project proposal
- `2. Brochure/Tetris_Brochure.pdf` — Project brochure *(update path if keeping original folder/file name)*

## Getting Started
1. Synthesize all `.vhd` files in `Source Code/` with `tetris_top.vhd` as the top-level module in **Xilinx ISE** targeting **Spartan-6 (`XC6SLX9`)**, and assign your board's pin constraints (`.ucf` is not included in this repository).
2. Flash `Source Code/tetris_duel.ino` to an **ESP32** using **Arduino IDE** with `Adafruit_GFX` and `Adafruit_ST7735` installed.
3. Connect FPGA `o_arduino_uart_tx` → ESP32 `GPIO 16` (`RXD2`) with shared `GND`. For 2-player mode, cross-connect `TX`/`RX` and share `GND` between the two FPGA boards.
4. Use `i_sw_single_player` to toggle single-player mode and `i_sw_music` to toggle BGM.

---
*Note: Developed as a collaborative team project (4 members) for 01076112 Digital System Fundamentals at King Mongkut's Institute of Technology Ladkrabang (KMITL), Semester 1 / 2025.*
