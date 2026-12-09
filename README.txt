CRITICAL MASS / EC311 / Person B testbenches

Files:
  game_fsm_tb.v         Original December 3 file, recovered unchanged.
  input_controller_tb.v Reconstructed testbench, assumed interface.
  flood_fill_tb.v       Reconstructed testbench, assumed interface.
  game_logic_tb.v       Reconstructed testbench, assumed interface.

Important: Only the original FSM source/testbench was available. The three
reconstructed testbenches are NOT copies of the GitHub final versions. Their
DUT named ports are assumptions and must be matched to your final source
module declarations. The final FSM may also have additional ports or a
changed dependency on game_logic; check the original testbench against it.
No Verilog simulator was available in this environment; no simulation PASS
is claimed. Testbench expected behavior is based on the earlier design.

Vivado: Add Sources > Add or Create Simulation Sources; add the .v files.
Keep the corresponding RTL in Design Sources. Select one *_tb as simulation
top, Run Behavioral Simulation, then Run All. Repeat with each top.

Assumed input_controller ports: clk, reset, sw[2:0], btnU, map_sel[1:0],
selected_mode, restart. Assumes 100 MHz and a 10 ms stable debounce.
If your source uses another debounce interval, change DEBOUNCE_CYCLES.

Assumed flood_fill ports: clk, reset, start, seed_row, seed_col, read_row,
read_col, cell_valid, cell_type, cell_revealed, cell_flagged, write_en,
write_row, write_col, done. Mock board reads are combinational and writes
are synchronous. If the DUT uses different names, change only its instantiation.

Assumed game_logic ports: see DUT instantiation. Action encoding is 0=no
operation, 1=flag, 2=reveal, 3=flood. Assumes win_now/lose_now are combinational
result signals, and records are updated automatically on win. If records
require a separate result-valid or win input, drive that handshake in the TB.
By default tests check score/record behavior within one real second; elapsed
second deduction is checked only when FAST_SIM is defined and the actual RTL
has a compatible CLK_FREQ parameter. Change output widths to match RTL.

These are simulation-only testbenches, not synthesis sources. Inspect actual
PASS/FAIL in Vivado before reporting test results or committing them as verified.
