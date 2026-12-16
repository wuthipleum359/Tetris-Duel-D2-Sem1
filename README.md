# Tetris Duel — 2-Player FPGA & Arduino Hardware System

A hardware-implemented two-player **Tetris Duel** game built using **VHDL on FPGA** paired with an **Arduino** display/interface controller communicating over **UART**.

## System Architecture & Modules

### FPGA Core (VHDL)
- **Top-Level & Game Engine (`tetris_top.vhd`, `tetris_game_engine.vhd`, `tetris_types_pkg.vhd`):** Implements core Tetris game state management, tetromino movement/rotation, collision detection, line clearing, and custom VHDL type packages.
- **Inter-Board & Display Communication (`fpga_comm_controller.vhd`, `display_uart_controller.vhd`, `uart_tx_9600.vhd`, `uart_rx_9600.vhd`, `UART_Tx.vhd`):** Handles 9600-baud UART serial communication for multiplayer state synchronization and display data transmission.
- **Audio & 7-Segment Output (`tetris_audio_controller.vhd`, `seven_segment_display.vhd`):** Drives real-time sound effects and 7-segment score/status displays directly from hardware logic.

### Microcontroller Interface (Arduino)
- **Display & Peripheral Driver (`tetris_duel.ino`):** Receives game board and status packets from the FPGA over UART to render visuals and handle external peripheral I/O.

## Tech Stack
- **Hardware Description Language:** VHDL
- **Microcontroller:** Arduino (C/C++)
- **Communication Protocols:** UART (9600 baud)
- **Tools:** Xilinx ISE / FPGA Toolchain, Arduino IDE

---
*Note: Developed as a collaborative team project for Digital System Fundamentals at King Mongkut's Institute of Technology Ladkrabang (KMITL).*
