
`timescale 1ns/1ps

// EC311 Minesweeper
// Person B - Main Game FSM
// All coordinates are zero-based.
// Reset is active-high and synchronous.

module game_fsm (
    input wire clk, reset, restart,
    input wire [1:0] map_sel,
    input wire selected_mode,

    // Map generator interface
    output reg start,
    output reg [1:0] map_sel_latched,
    input wire board_ready,

    // Person C: coordinate input
    input wire coord_valid,
    input wire [3:0] input_row, input_col,
    output reg input_ready,

    // Person C: display interface
    output reg display_start,
    input wire display_done,
    output reg game_won, game_lost,

    // Person A: game read port
    output reg [3:0] game_row, game_col,
    input wire game_valid,
    input wire [1:0] game_type,
    input wire game_revealed, game_flagged,

    // Person A: memory write port
    output reg write_en, mode,
    output reg [3:0] write_row, write_col,

    // Person A: full board masks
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
    output wire busy
);

    // ========================================
    // 1. State definitions
    // ========================================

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

    // Cell type encoding from Person A
    localparam [1:0]
        EMPTY  = 2'b00,
        NUMBER = 2'b01,
        MINE   = 2'b10;

    reg [3:0] state;
    reg [3:0] next_state;

    // Store the accepted player command
    reg [3:0] saved_row;
    reg [3:0] saved_col;
    reg saved_mode;

    // ========================================
    // 2. Win and loss detection
    // ========================================

    wire [143:0] safe_mask;

    wire lose_now;
    wire win_now;

    assign safe_mask = valid_mask & ~mine_map;

    assign lose_now =
        board_ready &&
        (|(reveal_mask & mine_map));

    assign win_now =
        board_ready &&
        !lose_now &&
        (|valid_mask) &&
        ((reveal_mask & safe_mask) == safe_mask);

    // Flood fill starts from the saved coordinate
    assign flood_seed_row = saved_row;
    assign flood_seed_col = saved_col;

    // Reset active submodules when restarting
    assign flood_reset = reset | restart;
    assign display_reset = reset | restart;

    assign busy =
        (state != WAIT_INPUT) &&
        (state != GAME_OVER);

    // ========================================
    // 3. Sequential logic
    // ========================================

    always @(posedge clk) begin

        if (reset || restart) begin

            state <= INIT_MAP;

            map_sel_latched <= map_sel;

            saved_row  <= 4'd0;
            saved_col  <= 4'd0;
            saved_mode <= 1'b0;

            game_won  <= 1'b0;
            game_lost <= 1'b0;

        end else begin

            state <= next_state;

            // Save coordinates and operation mode
            // when a valid command is accepted.
            if (state == WAIT_INPUT &&
                coord_valid &&
                input_ready) begin

                saved_row  <= input_row;
                saved_col  <= input_col;
                saved_mode <= selected_mode;

            end

            // Store the game result after the
            // memory update has completed.
            if (state == CHECK_RESULT) begin

                game_lost <= lose_now;
                game_won  <= win_now;

            end

        end
    end

    // ========================================
    // 4. Combinational next-state logic
    // ========================================

    always @(*) begin

        // Default values prevent inferred latches.
        next_state = state;

        start         = 1'b0;
        display_start = 1'b0;
        input_ready   = 1'b0;
        flood_start   = 1'b0;
        write_en      = 1'b0;

        mode = saved_mode;

        game_row = saved_row;
        game_col = saved_col;

        write_row = saved_row;
        write_col = saved_col;

        if (!reset && !restart) begin

            case (state)

                // ----------------------------
                // Generate a new map
                // ----------------------------

                INIT_MAP: begin

                    start = 1'b1;

                    next_state = WAIT_LOW;

                end

                // Wait for the old board to
                // become invalid.

                WAIT_LOW: begin

                    if (!board_ready)
                        next_state = WAIT_READY;

                end

                // Wait for the new board to
                // finish initialization.

                WAIT_READY: begin

                    if (board_ready)
                        next_state = DISPLAY;

                end

                // ----------------------------
                // Display the board
                // ----------------------------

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

                // ----------------------------
                // Wait for player coordinates
                // ----------------------------

                WAIT_INPUT: begin

                    input_ready = board_ready;

                    if (coord_valid && input_ready)
                        next_state = CHECK_CELL;

                end

                // ----------------------------
                // Determine the player action
                // ----------------------------

                CHECK_CELL: begin

                    // Invalid or revealed cells
                    // cannot be modified.

                    if (!game_valid ||
                        game_revealed) begin

                        next_state = DISPLAY;

                    end

                    // Flag mode
                    else if (saved_mode) begin

                        next_state = WRITE_CELL;

                    end

                    // Flagged cells cannot be
                    // revealed directly.
                    else if (game_flagged) begin

                        next_state = DISPLAY;

                    end

                    // Reveal mode
                    else begin

                        case (game_type)

                            EMPTY: begin

                                next_state =
                                    FLOOD_START;

                            end

                            NUMBER, MINE: begin

                                next_state =
                                    WRITE_CELL;

                            end

                            default: begin

                                next_state =
                                    DISPLAY;

                            end

                        endcase

                    end

                end

                // ----------------------------
                // Single-cell operation
                // ----------------------------

                WRITE_CELL: begin

                    write_en = 1'b1;

                    next_state = CHECK_RESULT;

                end

                // ----------------------------
                // Start flood fill
                // ----------------------------

                FLOOD_START: begin

                    flood_start = 1'b1;

                    mode = 1'b0;

                    next_state = FLOOD_WAIT;

                end

                // Give flood fill control of
                // the board memory interfaces.

                FLOOD_WAIT: begin

                    game_row = flood_read_row;
                    game_col = flood_read_col;

                    write_row = flood_write_row;
                    write_col = flood_write_col;

                    // Flood fill always reveals.
                    mode = 1'b0;

                    write_en = flood_write_en;

                    if (flood_done)
                        next_state = CHECK_RESULT;

                end

                // ----------------------------
                // Check win or loss
                // ----------------------------

                CHECK_RESULT: begin

                    next_state = DISPLAY;

                end

                // ----------------------------
                // Wait for restart
                // ----------------------------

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

