# Critical Mass — FPGA-Based Minesweeper

**Boston University | EC311: Introduction to Digital Logic Design | Fall 2026**

**Repository:** [Critical-Mass-final-project](https://github.com/haimongu/Critical-Mass-final-project)

## Team Members

- Ruiyang Tan
- Shuai Zhang
- Haimon Gu

## Demo Video

**Project demonstration:** [Watch the demo video](https://youtu.be/4smYv8r2Zu0)

The demonstration covers the Verilog design, individual team contributions, and gameplay on the FPGA.

### YouTube Information

**Video Title:** FPGA-Based Minesweeper with Automatic Flood Fill and High-Score Tracking | EC311 Final Project

**Team Name:** Critical Mass

**Team Members:** Ruiyang Tan, Shuai Zhang, Haimon Gu

**YouTube Description:**

Critical Mass presents a hardware-based Minesweeper game designed in Verilog for the Digilent Nexys A7-100T FPGA. The design supports four selectable board sizes, UART-based terminal interaction, reveal and flag operations, and automatic blank-region expansion using breadth-first search. The demonstration presents the Verilog architecture, individual team contributions, and gameplay, including the timing, scoring, and per-map record features of the design.

Code available at: https://github.com/haimongu/Critical-Mass-final-project

## Project Overview

Critical Mass is a hardware implementation of the classic Minesweeper game on a Digilent Nexys A7-100T FPGA. The project combines combinational and sequential logic, finite state machines (FSMs), board memory, a hardware-based search algorithm, and UART serial communication into an interactive digital system.

The player uses the FPGA switches and buttons to select the board size and action mode, and enters cell coordinates from a computer keyboard through a serial terminal. Game state, board processing, and scoring are handled by the FPGA; the computer serves as an input and text-display interface.

Our goal was to reproduce the essential behavior of Minesweeper in digital hardware while exploring modular design and hardware-friendly algorithms. The system can also serve as an interactive educational example of FSMs, memory organization, and search algorithms implemented in Verilog.

### Features

- Four selectable board sizes with fixed mine layouts.
- Reveal and flag/unflag modes, including protection against revealing flagged cells.
- Automatic blank-region expansion using breadth-first search (BFS).
- Win and loss detection and game restart.
- Elapsed-time tracking and score calculation.
- Independent best-score and associated completion-time records for each board size.
- Text-based game display and keyboard coordinate input through UART.

### Hardware and Communication Specifications

| Parameter | Specification |
| --- | --- |
| FPGA board | Digilent Nexys A7-100T |
| FPGA device | Xilinx Artix-7 `xc7a100tcsg324-1` |
| System clock | 100 MHz |
| Design language | Verilog |
| Development environment | AMD/Xilinx Vivado |
| Computer interface | USB-UART serial terminal |
| UART baud rate | 115200 |
| UART frame | 8 data bits, no parity, 1 stop bit (8N1) |
| Flow control | None |
| Maximum board size | 12 × 12 cells |
| Coordinate format | Four ASCII decimal digits: `RRCC` |

## How to Run the Project

### 1. Hardware and Software Setup

1. Connect the Nexys A7-100T to a Windows computer using a USB data cable connected to the board's PROG UART port.
2. Power on the FPGA board.
3. Open Vivado and create or open the RTL project targeting `xc7a100tcsg324-1`.
4. Add the Verilog files from `engine/` as Design Sources and the verified Nexys A7-100T XDC as a Constraints source. Set `top` as the top-level module. Do not use Basys 3 pin assignments for the Nexys A7-100T; verify the actual pin assignments in any legacy-named XDC file before generating the bitstream.
5. Run synthesis, implementation, and bitstream generation.
6. Open Hardware Manager, connect to the FPGA, and program the device with the generated bitstream.

The board uses volatile FPGA configuration memory. Unless a persistent configuration has been programmed separately, program the FPGA again after power loss.

### 2. Open the UART Terminal

Open Windows PowerShell and list the available serial ports:

```powershell
[System.IO.Ports.SerialPort]::GetPortNames()
```

Identify the FPGA's USB Serial Port using Windows Device Manager (Ports — COM & LPT). If necessary, disconnect and reconnect the USB cable to identify the port that appears. Close any other serial terminal that is using the same port.

Run the following PowerShell script in a normal Windows PowerShell console. Replace `COM7` with the actual port on your computer. The script only sends numeric keystrokes to the FPGA and prints received UART characters. Press `Q` to exit and release the port.

```powershell
$port = New-Object System.IO.Ports.SerialPort "COM7",115200,"None",8,"One"
$port.Handshake = "None"
$port.WriteTimeout = 1000

try {
    $port.Open()
    Clear-Host
    Write-Host "CRITICAL MASS - MINESWEEPER"
    Write-Host "Press BTNU to start. Press Q to quit."

    while ($true) {
        if ($port.BytesToRead -gt 0) {
            Write-Host ($port.ReadExisting()) -NoNewline
        }

        if ([Console]::KeyAvailable) {
            $key = [Console]::ReadKey($true)
            $digit = $key.KeyChar.ToString()

            if ($digit -eq "q") { break }

            if ($digit -match '^[0-9]$') {
                Write-Host $digit -NoNewline
                $port.Write($digit)
            }
        }

        Start-Sleep -Milliseconds 10
    }
}
finally {
    if ($port.IsOpen) { $port.Close() }
    $port.Dispose()
}
```

Alternatively, use a serial terminal configured for 115200 baud, 8N1, and no flow control. Send coordinates as ASCII digits without requiring a newline.

### 3. Select a Board

Use switches `SW1:SW0` to select a board, then press `BTNU` to initialize a new game.

| SW1 | SW0 | Board size | Number of mines | Safe cells |
| --- | --- | --- | --- | --- |
| 0 | 0 | 6 × 6 | 5 | 31 |
| 0 | 1 | 8 × 8 | 10 | 54 |
| 1 | 0 | 10 × 10 | 15 | 85 |
| 1 | 1 | 12 × 12 | 22 | 122 |

### 4. Play the Game

| Control | Function |
| --- | --- |
| `SW2 = 0` | Reveal a cell |
| `SW2 = 1` | Place or remove a flag on a hidden cell |
| `BTNU` | Restart the game; retain records and apply the selected board size |
| `BTNC` | System reset; clear current game state and stored records |
| PC keyboard | Enter four-digit row and column coordinates |

Coordinates use one-based row and column numbers. For example, `0305` selects row 3, column 5. Type all four digits without pressing Enter and wait for the terminal to finish refreshing before entering another coordinate.

- A numbered cell indicates how many mines surround that cell.
- Revealing an empty cell triggers automatic expansion of the connected blank region and its numbered boundary.
- A flag marks a suspected mine. Enter the same coordinate again in flag mode to remove the flag.
- Revealing a mine causes a loss. Revealing every safe cell causes a win.
- After a win or loss, press `BTNU` to start another game.

### 5. Timer, Score and Records

The intended scoring rule is:

```text
Score = max(0, 10 * R - T)
```

where `R` is the number of revealed safe cells and `T` is the elapsed time in seconds. The timer starts on the first valid reveal operation and stops when the game ends. Automatically revealed safe cells count toward the score.

Each board size has its own best-score record and corresponding completion time. A winning run replaces the stored record if its score is higher, or if the score is equal and its completion time is shorter. Records are retained during a normal restart but are cleared by system reset or power loss. The records are stored in FPGA registers, not nonvolatile memory.

## System Architecture

```mermaid
flowchart TD
    PC[PC keyboard and serial terminal] --> RX[UART RX]
    RX --> PARSER[Coordinate parser]
    SW[FPGA switches and buttons] --> INPUT[Input controller]
    INPUT --> FSM[Game FSM]
    PARSER --> FSM
    FSM --> MAP[Map generator]
    MAP --> MEM[Board memory]
    COUNT[Neighbor count] --- MAP
    FSM <--> MEM
    FSM <--> LOGIC[Game logic]
    FSM <--> BFS[Flood fill]
    FSM --> DISPLAY[Display controller]
    MEM --> DISPLAY
    LOGIC --> DISPLAY
    DISPLAY --> TX[UART TX]
    TX --> PC
```

This diagram shows the functional relationships between the subsystems, rather than every physical signal or RTL connection.

### Board Representation

All board sizes share a fixed 12 × 12 physical address space. Internally, coordinates are zero-based, and a cell address is calculated as `row * 12 + col`. A valid-cell mask identifies which locations belong to the active board. Static mine locations and cell types are kept separate from the dynamic reveal and flag state.

### Game Control and Flood Fill

The main FSM coordinates board initialization, input acceptance, cell operations, game-result evaluation, and display refresh. Valid/ready and start/done handshakes coordinate the subsystems and prevent overlapping operations.

The flood fill engine implements BFS with a bounded queue of up to 144 cells and a visited mask. It examines the eight neighboring locations, skips invalid cells, mines, and flags, reveals safe numbered cells without further expansion, and enqueues empty cells for continued traversal. The algorithm completes when the queue is empty. This avoids recursive function calls and uses fixed hardware resources.

### UART and Display

The UART receiver converts incoming serial data to ASCII characters. The coordinate parser collects four digits and converts them to internal row and column values. The display controller reads the board state and formats a text matrix together with the game status, timer, score, and records. UART TX sends the result to the computer.

## Repository Structure

The repository uses `engine/` for design sources and `tests/` for simulation sources. The following is the recommended final layout, with constraints grouped in their own directory as required by EC311. Individual RTL filenames are listed according to the design organization.

```text
Critical-Mass-final-project/
├── engine/                         # All Verilog design sources
│   ├── map_generator.v
│   ├── board_memory.v
│   ├── neighbor_count.v
│   ├── input_controller.v
│   ├── game_fsm.v
│   ├── flood_fill.v
│   ├── game_logic.v
│   ├── uart_rx.v
│   ├── uart_tx.v
│   ├── coordinate_parser.v
│   ├── display_controller.v
│   └── top.v
├── tests/                   # All Verilog testbenches
├── constraints/                 # Nexys A7-100T XDC constraints
├── CriticalMass.pptx             # Final project presentation
└── README.md                    # Project documentation
```

### Verilog Modules

| Module | Description |
| --- | --- |
| `map_generator.v` | Selects the map configuration, initializes the fixed mine layout, and coordinates board preparation. |
| `board_memory.v` | Stores board information and the player's reveal and flag states; provides read and write interfaces. |
| `neighbor_count.v` | Counts adjacent mines and supports cell classification. |
| `input_controller.v` | Synchronizes physical inputs, debounces the restart button, and generates a restart pulse. |
| `game_fsm.v` | Controls initialization, input handling, action sequencing, flood fill, game results, and display refresh. |
| `flood_fill.v` | Implements queue-based BFS for automatic blank-region expansion. |
| `game_logic.v` | Implements action decoding, win/loss conditions, timer, scoring, and per-map records. |
| `uart_rx.v` | Receives serial data from the host computer. |
| `uart_tx.v` | Transmits serial data to the host computer. |
| `coordinate_parser.v` | Converts four ASCII digits into row and column coordinates. |
| `display_controller.v` | Formats the board and game status for the text terminal. |
| `top.v` | Integrates the project modules and connects the external FPGA interfaces. |

## Team Contributions

The project was divided into three major subsystems, with collaborative debugging, integration, and presentation preparation.

| Team member / role | Main responsibilities |
| --- | --- |
| Haimon Gu (Person A) — Board generation and memory | Map generation, board memory, mine-neighbor counting, and associated testbenches. |
| Ruiyang Tan (Person B) — Game control and algorithms | Input controller, main FSM, BFS flood fill, game logic, timer, scoring, independent records, and associated testbenches. |
| Shuai Zhang (Person C) — Communication and integration | UART RX/TX, coordinate parser, display controller, top-level integration, XDC constraints, and associated testbenches. |

## Testing and Verification

The `tests/` directory contains the Verilog simulation sources. To run a testbench in Vivado:

1. Add the required RTL files as Design Sources.
2. Add the corresponding testbench as a Simulation Source.
3. Set the desired testbench module as the simulation top.
4. Select **Run Simulation → Run Behavioral Simulation**.
5. Inspect the simulation console and waveforms. For self-checking testbenches, review the reported PASS/FAIL results.

The following are the planned verification areas for the game-control subsystem:

| Testbench | Verification coverage |
| --- | --- |
| `input_controller_tb.v` | Synchronization, debouncing, and restart-pulse generation. |
| `game_fsm_tb.v` | Initialization, input/display handshakes, reveal/flag operations, flood-fill coordination, win/loss, and restart. |
| `flood_fill_tb.v` | BFS traversal, boundary checks, flag/mine protection, and duplicate-visit prevention. |
| `game_logic_tb.v` | Action decoding, win/loss logic, timing, scoring, and per-map record behavior. |

Other subsystem testbenches should be checked for map generation, board memory, neighbor counting, UART communication, coordinate parsing, and display generation, as applicable to the final repository. Check that each testbench matches the final RTL interfaces and clock parameters before running it.

The hardware demonstration is the reference for the gameplay features actually observed on the board. A successfully generated bitstream or an available testbench does not, by itself, establish that every feature passed verification.

## Challenges, Limitations and Future Improvements

The main design challenges included coordinating multiple Verilog modules through consistent interfaces, replacing recursive flood fill with a hardware-friendly search engine, and integrating UART input and text output with the game state machine. The project also required using constraints appropriate for the actual Nexys A7-100T hardware.

Current design limitations include fixed mine layouts, a text-only interface, coordinate-based rather than mouse-based interaction, and volatile high-score storage. Potential improvements include randomized mine placement, a graphical display, cursor-based navigation, persistent record storage, and additional verification and timing optimization.

## Acknowledgments

Developed for EC311: Introduction to Digital Logic Design at Boston University, Fall 2026, taught by Prof. Douglas Densmore. The project uses the Digilent Nexys A7-100T FPGA development board and Vivado design tools.
