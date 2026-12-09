
`timescale 1ns / 1ps

module game_fsm (
    input wire clk,
    input wire reset,
    input wire restart,

    input wire [1:0] map_sel,
    input wire selected_mode,

    // Map initialization
    output reg start,
    output reg [1:0] map_sel_latched,
    input wire board_ready,

    // Coordinate input
    input wire coord_valid,
    input wire [3:0] input_row,
    input wire [3:0] input_col,
    output reg input_ready,

    // Display control
    output reg display_start,
    input wire display_done,
    output reg game_won,
    output reg game_lost,

    // Board memory read interface
    output reg [3:0] game_row,
    output reg [3:0] game_col,
    input wire game_valid,
    input wire [1:0] game_type,
    input wire game_revealed,
    input wire game_flagged,

    // Board memory write interface
    output reg write_en,
    output reg mode,
    output reg [3:0] write_row,
    output reg [3:0] write_col,

    // Board masks
    input wire [143:0] mine_map,
    input wire [143:0] reveal_mask,
    input wire [143:0] valid_mask,

    // Flood fill interface
    output reg flood_start,
    output wire [3:0] flood_seed_row,
    output wire [3:0] flood_seed_col,

    input wire flood_done,
    input wire [3:0] flood_read_row,
    input wire [3:0] flood_read_col,

    input wire flood_write_en,
    input wire [3:0] flood_write_row,
    input wire [3:0] flood_write_col,

    output wire flood_reset,
    output wire display_reset,
    output wire busy,

    // Timer and scoring interface
    output wire [15:0] elapsed_time,
    output wire [15:0] score,

    // Independent high score interface
    output wire [15:0] best_score,
    output wire [15:0] best_time,
    output wire record_valid,
    output wire new_record
);

    // State definitions
    localparam [3:0]
        INIT_MAP     = 4'd0,
        WAIT_LOW     = 4'd1,
        WAIT_READY   = 4'd2,
        DISPLAY      = 4'd3,
        WAIT_DISPLAY = 4'd4,
        WAIT_INPUT   = 4'd5,
        CHECK_CELL   = 4'd6,
        WRITE_CELL   = 4'd7,
        FLOOD_START  = 4'd8,
        FLOOD_WAIT   = 4'd9,
        CHECK_RESULT = 4'd10,
        GAME_OVER    = 4'd11;

    // Action definitions
    localparam [1:0]
        NO_ACTION     = 2'b00,
        FLAG_CELL     = 2'b01,
        REVEAL_CELL   = 2'b10,
        FLOOD_FILL    = 2'b11;

    reg [3:0] state;
    reg [3:0] next_state;

    reg [3:0] saved_row;
    reg [3:0] saved_col;
    reg saved_mode;

    wire [1:0] action;
    wire win_now;
    wire lose_now;
    wire timer_start;

    // Start the timer on a valid reveal
    assign timer_start =
        !reset && !restart &&
        ((state == WRITE_CELL && !saved_mode) ||
         (state == FLOOD_START));

    assign flood_seed_row = saved_row;
    assign flood_seed_col = saved_col;

    assign flood_reset = reset | restart;
    assign display_reset = reset | restart;

    assign busy =
        (state != WAIT_INPUT) &&
        (state != GAME_OVER);

    // Game logic and scoring module
    game_logic u_game_logic (
        .clk(clk),
        .reset(reset),
        .restart(restart),

        .timer_start(timer_start),
        .map_sel(map_sel_latched),

        .board_ready(board_ready),
        .game_valid(game_valid),
        .game_type(game_type),
        .game_revealed(game_revealed),
        .game_flagged(game_flagged),

        .mode(saved_mode),

        .mine_map(mine_map),
        .reveal_mask(reveal_mask),
        .valid_mask(valid_mask),

        .action(action),
        .win(win_now),
        .lose(lose_now),

        .elapsed_time(elapsed_time),
        .timer_running(),
        .revealed_count(),
        .score(score),

        .best_score(best_score),
        .best_time(best_time),
        .record_valid(record_valid),
        .new_record(new_record)
    );

    // Sequential state control
    always @(posedge clk) begin

        if (reset || restart) begin

            state <= INIT_MAP;

            map_sel_latched <= map_sel;

            saved_row <= 4'd0;
            saved_col <= 4'd0;
            saved_mode <= 1'b0;

            game_won <= 1'b0;
            game_lost <= 1'b0;

        end

        else begin

            state <= next_state;

            // Latch an accepted player command
            if (state == WAIT_INPUT &&
                coord_valid &&
                input_ready) begin

                saved_row <= input_row;
                saved_col <= input_col;
                saved_mode <= selected_mode;

            end

            // Store the final game result
            if (state == CHECK_RESULT) begin

                game_won <= win_now;
                game_lost <= lose_now;

            end

        end

    end

    // Combinational state and output control
    always @(*) begin

        next_state = state;

        start = 1'b0;
        display_start = 1'b0;
        input_ready = 1'b0;

        flood_start = 1'b0;
        write_en = 1'b0;

        mode = saved_mode;

        game_row = saved_row;
        game_col = saved_col;

        write_row = saved_row;
        write_col = saved_col;

        if (!reset && !restart) begin

            case (state)

                INIT_MAP: begin

                    start = 1'b1;
                    next_state = WAIT_LOW;

                end

                WAIT_LOW: begin

                    if (!board_ready)
                        next_state = WAIT_READY;

                end

                WAIT_READY: begin

                    if (board_ready)
                        next_state = DISPLAY;

                end

                DISPLAY: begin

                    display_start = 1'b1;
                    next_state = WAIT_DISPLAY;

                end

                WAIT_DISPLAY: begin

                    if (display_done) begin

                        if (game_won || game_lost)
                            next_state = GAME_OVER;
                        else
                            next_state = WAIT_INPUT;

                    end

                end

                WAIT_INPUT: begin

                    input_ready = board_ready;

                    if (coord_valid && input_ready)
                        next_state = CHECK_CELL;

                end

                CHECK_CELL: begin

                    case (action)

                        NO_ACTION:
                            next_state = DISPLAY;

                        FLAG_CELL, REVEAL_CELL:
                            next_state = WRITE_CELL;

                        FLOOD_FILL:
                            next_state = FLOOD_START;

                        default:
                            next_state = DISPLAY;

                    endcase

                end

                WRITE_CELL: begin

                    write_en = 1'b1;
                    next_state = CHECK_RESULT;

                end

                FLOOD_START: begin

                    flood_start = 1'b1;
                    mode = 1'b0;

                    next_state = FLOOD_WAIT;

                end

                FLOOD_WAIT: begin

                    // Route flood fill memory reads
                    game_row = flood_read_row;
                    game_col = flood_read_col;

                    // Route flood fill memory writes
                    write_row = flood_write_row;
                    write_col = flood_write_col;

                    write_en = flood_write_en;

                    // Flood fill always reveals
                    mode = 1'b0;

                    if (flood_done)
                        next_state = CHECK_RESULT;

                end

                CHECK_RESULT: begin

                    next_state = DISPLAY;

                end

                GAME_OVER: begin

                    next_state = GAME_OVER;

                end

                default: begin

                    next_state = INIT_MAP;

                end

            endcase

        end

    end

endmodule

