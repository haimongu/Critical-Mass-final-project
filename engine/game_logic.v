
`timescale 1ns / 1ps

module game_logic #(
    parameter CLK_FREQ = 100_000_000,
    parameter POINTS_PER_CELL = 10,
    parameter TIME_PENALTY = 1
)(
    input wire clk,
    input wire reset,
    input wire restart,

    // Timer and map selection
    input wire timer_start,
    input wire [1:0] map_sel,

    // Cell information
    input wire board_ready,
    input wire game_valid,
    input wire [1:0] game_type,
    input wire game_revealed,
    input wire game_flagged,
    input wire mode,

    // Board masks
    input wire [143:0] mine_map,
    input wire [143:0] reveal_mask,
    input wire [143:0] valid_mask,

    // Game control outputs
    output reg [1:0] action,
    output wire win,
    output wire lose,

    // Timer and score outputs
    output reg [15:0] elapsed_time,
    output reg timer_running,
    output reg [7:0] revealed_count,
    output wire [15:0] score,

    // High score outputs
    output wire [15:0] best_score,
    output wire [15:0] best_time,
    output wire record_valid,
    output reg new_record
);

    // Cell type definitions
    localparam [1:0]
        EMPTY   = 2'b00,
        NUMBER  = 2'b01,
        MINE    = 2'b10,
        INVALID = 2'b11;

    // Action definitions
    localparam [1:0]
        NO_ACTION   = 2'b00,
        FLAG_CELL   = 2'b01,
        REVEAL_CELL = 2'b10,
        FLOOD_FILL  = 2'b11;

    // Board masks
    wire [143:0] safe_mask;
    wire [143:0] revealed_safe_mask;

    // Timer registers
    reg [31:0] clk_counter;

    // Score calculation signals
    wire [31:0] base_score;
    wire [31:0] time_penalty;
    wire [31:0] raw_score;

    // Independent records for four map sizes
    reg [15:0] high_scores [0:3];
    reg [15:0] high_score_times [0:3];
    reg [3:0] high_score_valid;

    reg result_saved;

    integer i;
    integer j;

    // ========================================
    // 1. Win and Loss Detection
    // ========================================

    assign safe_mask =
        valid_mask & ~mine_map;

    assign revealed_safe_mask =
        reveal_mask & safe_mask;

    // A revealed mine causes a loss
    assign lose =
        board_ready &&
        (|(reveal_mask & mine_map & valid_mask));

    // All safe cells must be revealed to win
    assign win =
        board_ready &&
        !lose &&
        (|safe_mask) &&
        (revealed_safe_mask == safe_mask);

    // ========================================
    // 2. Action Selection
    // ========================================

    always @(*) begin

        action = NO_ACTION;

        if (!reset &&
            !restart &&
            board_ready &&
            game_valid &&
            !game_revealed &&
            game_type != INVALID &&
            !win &&
            !lose) begin

            if (mode == 1'b1) begin

                // Toggle the flag on the selected cell
                action = FLAG_CELL;

            end

            else if (!game_flagged) begin

                case (game_type)

                    EMPTY:
                        action = FLOOD_FILL;

                    NUMBER, MINE:
                        action = REVEAL_CELL;

                    default:
                        action = NO_ACTION;

                endcase

            end

        end

    end

    // ========================================
    // 3. Game Timer
    // ========================================

    always @(posedge clk) begin

        if (reset || restart) begin

            clk_counter <= 32'd0;
            elapsed_time <= 16'd0;
            timer_running <= 1'b0;

        end

        else if (!board_ready) begin

            clk_counter <= 32'd0;
            elapsed_time <= 16'd0;
            timer_running <= 1'b0;

        end

        // Stop the timer when the game ends
        else if (win || lose) begin

            timer_running <= 1'b0;

        end

        else if (timer_running) begin

            if (clk_counter == CLK_FREQ - 1) begin

                clk_counter <= 32'd0;

                // Prevent timer overflow
                if (elapsed_time != 16'hFFFF)
                    elapsed_time <=
                        elapsed_time + 1'b1;

            end

            else begin

                clk_counter <= clk_counter + 1'b1;

            end

        end

        // Start on the first valid reveal
        else if (timer_start) begin

            timer_running <= 1'b1;
            clk_counter <= 32'd0;

        end

    end

    // ========================================
    // 4. Count Revealed Safe Cells
    // ========================================

    always @(*) begin

        revealed_count = 8'd0;

        if (board_ready) begin

            for (i = 0; i < 144; i = i + 1) begin

                if (revealed_safe_mask[i])
                    revealed_count =
                        revealed_count + 1'b1;

            end

        end

    end

    // ========================================
    // 5. Score Calculation
    // ========================================

    // Use the same points per cell for every map
    assign base_score =
        revealed_count * POINTS_PER_CELL;

    // Apply a penalty based on elapsed time
    assign time_penalty =
        elapsed_time * TIME_PENALTY;

    // Prevent negative scores
    assign raw_score =
        (base_score > time_penalty) ?
        (base_score - time_penalty) :
        32'd0;

    // Prevent score overflow
    assign score =
        (!board_ready) ? 16'd0 :
        (raw_score > 32'd65535) ? 16'hFFFF :
        raw_score[15:0];

    // ========================================
    // 6. Independent High Score Storage
    // ========================================

    // Read only the selected map record
    assign best_score =
        high_scores[map_sel];

    assign best_time =
        high_score_times[map_sel];

    assign record_valid =
        high_score_valid[map_sel];

    always @(posedge clk) begin

        // System reset clears all records
        if (reset) begin

            for (j = 0; j < 4; j = j + 1) begin

                high_scores[j] <= 16'd0;
                high_score_times[j] <= 16'd0;

            end

            high_score_valid <= 4'b0000;

            result_saved <= 1'b0;
            new_record <= 1'b0;

        end

        // Game restart preserves existing records
        else if (restart) begin

            result_saved <= 1'b0;
            new_record <= 1'b0;

        end

        // Save a winning result only once
        else if (win &&
                 timer_running &&
                 !result_saved) begin

            result_saved <= 1'b1;

            // Compare only with the current map
            if (!high_score_valid[map_sel] ||

                score > high_scores[map_sel] ||

                ((score == high_scores[map_sel]) &&
                 (elapsed_time <
                  high_score_times[map_sel]))) begin

                high_scores[map_sel] <= score;

                high_score_times[map_sel] <=
                    elapsed_time;

                high_score_valid[map_sel] <= 1'b1;

                new_record <= 1'b1;

            end

        end

    end

endmodule
