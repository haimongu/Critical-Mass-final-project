
`timescale 1ns / 1ps

module game_logic (
    input wire board_ready,
    input wire game_valid,
    input wire [1:0] game_type,
    input wire game_revealed,
    input wire game_flagged,
    input wire mode,

    input wire [143:0] mine_map,
    input wire [143:0] reveal_mask,
    input wire [143:0] valid_mask,

    output reg [1:0] action,
    output wire win,
    output wire lose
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

    wire [143:0] safe_mask;

    // Identify valid non-mine cells
    assign safe_mask = valid_mask & ~mine_map;

    // Detect a revealed mine
    assign lose = board_ready &&
                  (|(reveal_mask & mine_map));

    // Check whether all safe cells are revealed
    assign win = board_ready &&
                 !lose &&
                 (|valid_mask) &&
                 ((reveal_mask & safe_mask) == safe_mask);

    // Determine the requested action
    always @(*) begin
        action = NO_ACTION;

        if (board_ready &&
            game_valid &&
            !game_revealed &&
            game_type != INVALID &&
            !win && !lose) begin

            if (mode == 1'b1) begin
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

endmodule
