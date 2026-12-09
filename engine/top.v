`timescale 1ns / 1ps

module top #(
    parameter CLK_FREQ = 100_000_000,
    parameter BAUD_RATE = 115200,
    parameter DEBOUNCE_CYCLES = 1_000_000
)(
    input wire clk,
    input wire [2:0] sw,
    input wire btnU,
    input wire btnC,
    input wire uart_rxd,
    output wire uart_txd
);
    // Synchronize the system reset and provide a power-on reset.
    (* ASYNC_REG = "TRUE" *) reg [1:0] reset_sync = 2'b11;
    reg [3:0] reset_hold = 4'b1111;
    wire input_reset = reset_sync[1];
    wire reset = input_reset | reset_hold[3];

    always @(posedge clk) begin
        reset_sync <= {reset_sync[0], btnC};
        // Allow the synchronized switches to settle before game startup.
        if (input_reset)
            reset_hold <= 4'b1111;
        else
            reset_hold <= {reset_hold[2:0], 1'b0};
    end

    wire [1:0] map_sel, map_sel_latched;
    wire selected_mode, restart;
    wire board_reset = reset | restart;
    wire start, map_done, board_ready;
    wire [3:0] generated_size, map_size;
    wire [4:0] mine_count;
    wire [143:0] generated_mines, mine_map;
    wire [143:0] reveal_mask, flag_mask, valid_mask;

    wire [7:0] rx_data, tx_data;
    wire rx_valid, tx_start, tx_busy, tx_done;
    wire [3:0] input_row, input_col;
    wire coord_valid, input_ready;
    wire display_start, display_done, display_reset;
    wire game_won, game_lost, game_busy;
    wire [15:0] elapsed_time, score, best_score, best_time;
    wire record_valid, new_record;

    wire [3:0] game_row, game_col, write_row, write_col;
    wire game_valid, game_mine, game_revealed, game_flagged;
    wire [1:0] game_type;
    wire [3:0] game_count;
    wire write_en, mode;

    wire flood_start, flood_done, flood_reset, flood_write_en;
    wire [3:0] flood_seed_row, flood_seed_col;
    wire [3:0] flood_read_row, flood_read_col;
    wire [3:0] flood_write_row, flood_write_col;

    wire [3:0] display_row, display_col, display_count;
    wire display_valid, display_mine, display_revealed, display_flagged;
    wire [1:0] display_type;

    input_controller #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES))
    u_input_controller (
        .clk(clk), .reset(input_reset), .sw(sw), .btnU(btnU),
        .map_sel(map_sel), .selected_mode(selected_mode), .restart(restart)
    );

    uart_rx #(.CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE)) u_uart_rx (
        .clk(clk), .reset(reset), .rx(uart_rxd),
        .rx_data(rx_data), .rx_valid(rx_valid)
    );

    uart_tx #(.CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE)) u_uart_tx (
        .clk(clk), .reset(reset), .tx_data(tx_data), .tx_start(tx_start),
        .tx(uart_txd), .tx_busy(tx_busy), .tx_done(tx_done)
    );

    coordinate_parser u_coordinate_parser (
        .clk(clk), .reset(reset), .restart(restart),
        .rx_data(rx_data), .rx_valid(rx_valid), .map_size(map_size),
        .input_ready(input_ready), .input_row(input_row),
        .input_col(input_col), .coord_valid(coord_valid)
    );

    // Map generation and board initialization use a fresh restart.
    map_generator u_map_generator (
        .clk(clk), .reset(board_reset), .start(start),
        .map_sel(map_sel_latched), .map_size(generated_size),
        .mine_count(mine_count), .mine_map(generated_mines), .done(map_done)
    );

    board_memory u_board_memory (
        .clk(clk), .reset(board_reset), .init_en(map_done),
        .init_size(generated_size), .init_mines(generated_mines),
        .write_en(write_en), .mode(mode),
        .write_row(write_row), .write_col(write_col),
        .game_row(game_row), .game_col(game_col),
        .game_valid(game_valid), .game_mine(game_mine), .game_type(game_type),
        .game_revealed(game_revealed), .game_flagged(game_flagged),
        .game_count(game_count),
        .display_row(display_row), .display_col(display_col),
        .display_valid(display_valid), .display_mine(display_mine),
        .display_type(display_type), .display_revealed(display_revealed),
        .display_flagged(display_flagged), .display_count(display_count),
        .mine_map(mine_map), .reveal_mask(reveal_mask), .flag_mask(flag_mask),
        .valid_mask(valid_mask), .map_size(map_size), .board_ready(board_ready)
    );

    // The main FSM owns the board write port and selects flood reads.
    game_fsm u_game_fsm (
        .clk(clk), .reset(reset), .restart(restart),
        .map_sel(map_sel), .selected_mode(selected_mode),
        .start(start), .map_sel_latched(map_sel_latched),
        .board_ready(board_ready), .coord_valid(coord_valid),
        .input_row(input_row), .input_col(input_col), .input_ready(input_ready),
        .display_start(display_start), .display_done(display_done),
        .game_won(game_won), .game_lost(game_lost),
        .game_row(game_row), .game_col(game_col), .game_valid(game_valid),
        .game_type(game_type), .game_revealed(game_revealed),
        .game_flagged(game_flagged), .write_en(write_en), .mode(mode),
        .write_row(write_row), .write_col(write_col),
        .mine_map(mine_map), .reveal_mask(reveal_mask), .valid_mask(valid_mask),
        .flood_start(flood_start), .flood_seed_row(flood_seed_row),
        .flood_seed_col(flood_seed_col), .flood_done(flood_done),
        .flood_read_row(flood_read_row), .flood_read_col(flood_read_col),
        .flood_write_en(flood_write_en), .flood_write_row(flood_write_row),
        .flood_write_col(flood_write_col), .flood_reset(flood_reset),
        .display_reset(display_reset), .busy(game_busy),
        .elapsed_time(elapsed_time), .score(score), .best_score(best_score),
        .best_time(best_time), .record_valid(record_valid), .new_record(new_record)
    );

    flood_fill u_flood_fill (
        .clk(clk), .reset(flood_reset), .start(flood_start),
        .seed_row(flood_seed_row), .seed_col(flood_seed_col),
        .done(flood_done), .busy(),
        .read_row(flood_read_row), .read_col(flood_read_col),
        .game_valid(game_valid), .game_type(game_type),
        .game_revealed(game_revealed), .game_flagged(game_flagged),
        .write_en(flood_write_en), .write_row(flood_write_row),
        .write_col(flood_write_col)
    );

    // Cancel a display on restart without truncating the active UART byte.
    display_controller u_display_controller (
        .clk(clk), .reset(display_reset), .display_start(display_start),
        .display_done(display_done), .display_busy(),
        .map_size(map_size), .mine_count(mine_count),
        .selected_mode(selected_mode), .game_won(game_won), .game_lost(game_lost),
        .elapsed_time(elapsed_time), .score(score), .best_score(best_score),
        .best_time(best_time), .record_valid(record_valid), .new_record(new_record),
        .display_row(display_row), .display_col(display_col),
        .display_valid(display_valid), .display_mine(display_mine),
        .display_revealed(display_revealed), .display_flagged(display_flagged),
        .display_count(display_count), .tx_data(tx_data), .tx_start(tx_start),
        .tx_busy(tx_busy), .tx_done(tx_done)
    );
endmodule
