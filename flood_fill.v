
`timescale 1ns / 1ps

module flood_fill (
    input wire clk,
    input wire reset,

    // Control interface
    input wire start,
    input wire [3:0] seed_row,
    input wire [3:0] seed_col,

    output reg done,
    output wire busy,

    // Board memory read interface
    output reg [3:0] read_row,
    output reg [3:0] read_col,

    input wire game_valid,
    input wire [1:0] game_type,
    input wire game_revealed,
    input wire game_flagged,

    // Board memory write interface
    output reg write_en,
    output reg [3:0] write_row,
    output reg [3:0] write_col
);

    // Cell type definitions
    localparam [1:0]
        EMPTY  = 2'b00,
        NUMBER = 2'b01;

    // State definitions
    localparam [2:0]
        IDLE  = 3'd0,
        SEED  = 3'd1,
        POP   = 3'd2,
        SCAN  = 3'd3,
        CHECK = 3'd4,
        NEXT  = 3'd5,
        DONE  = 3'd6;

    reg [2:0] state;

    // Queue entries store {row, column}
    reg [7:0] queue [0:143];

    reg [7:0] head;
    reg [7:0] tail;

    // Track cells visited during this operation
    reg [143:0] visited;

    // Current empty cell
    reg [3:0] current_row;
    reg [3:0] current_col;

    // Neighbor coordinates
    reg [3:0] neighbor_row;
    reg [3:0] neighbor_col;

    reg [2:0] neighbor_index;

    // Signed coordinates for boundary checking
    integer candidate_row;
    integer candidate_col;

    // Physical board addresses
    wire [7:0] current_addr;
    wire [7:0] neighbor_addr;

    assign current_addr =
        current_row * 8'd12 + current_col;

    assign neighbor_addr =
        neighbor_row * 8'd12 + neighbor_col;

    assign busy = (state != IDLE);

    // ========================================
    // 1. Neighbor Coordinate Calculation
    // ========================================

    always @(*) begin

        candidate_row = current_row;
        candidate_col = current_col;

        case (neighbor_index)

            3'd0: begin
                candidate_row = candidate_row - 1;
                candidate_col = candidate_col - 1;
            end

            3'd1: begin
                candidate_row = candidate_row - 1;
            end

            3'd2: begin
                candidate_row = candidate_row - 1;
                candidate_col = candidate_col + 1;
            end

            3'd3: begin
                candidate_col = candidate_col - 1;
            end

            3'd4: begin
                candidate_col = candidate_col + 1;
            end

            3'd5: begin
                candidate_row = candidate_row + 1;
                candidate_col = candidate_col - 1;
            end

            3'd6: begin
                candidate_row = candidate_row + 1;
            end

            3'd7: begin
                candidate_row = candidate_row + 1;
                candidate_col = candidate_col + 1;
            end

            default: begin
                candidate_row = current_row;
                candidate_col = current_col;
            end

        endcase

    end

    // ========================================
    // 2. Board Memory Interface
    // ========================================

    always @(*) begin

        read_row = current_row;
        read_col = current_col;

        write_row = current_row;
        write_col = current_col;

        write_en = 1'b0;
        done = 1'b0;

        if (!reset) begin

            case (state)

                SEED: begin

                    // Reveal the starting empty cell
                    if (current_row < 12 &&
                        current_col < 12 &&
                        game_valid &&
                        !game_flagged &&
                        !game_revealed &&
                        game_type == EMPTY) begin

                        write_en = 1'b1;

                    end

                end

                CHECK: begin

                    read_row = neighbor_row;
                    read_col = neighbor_col;

                    write_row = neighbor_row;
                    write_col = neighbor_col;

                    // Reveal unvisited safe cells
                    if (game_valid &&
                        !game_flagged &&
                        !game_revealed &&
                        !visited[neighbor_addr] &&
                        (game_type == EMPTY ||
                         game_type == NUMBER)) begin

                        write_en = 1'b1;

                    end

                end

                DONE: begin

                    done = 1'b1;

                end

                default: begin

                    write_en = 1'b0;

                end

            endcase

        end

    end

    // ========================================
    // 3. Flood Fill State Machine
    // ========================================

    always @(posedge clk) begin

        if (reset) begin

            state <= IDLE;

            head <= 8'd0;
            tail <= 8'd0;

            visited <= 144'd0;

            current_row <= 4'd0;
            current_col <= 4'd0;

            neighbor_row <= 4'd0;
            neighbor_col <= 4'd0;

            neighbor_index <= 3'd0;

        end

        else begin

            case (state)

                // Wait for a new operation
                IDLE: begin

                    if (start) begin

                        head <= 8'd0;
                        tail <= 8'd0;

                        visited <= 144'd0;

                        current_row <= seed_row;
                        current_col <= seed_col;

                        neighbor_index <= 3'd0;

                        state <= SEED;

                    end

                end

                // Validate and enqueue the seed
                SEED: begin

                    if (current_row < 12 &&
                        current_col < 12 &&
                        game_valid &&
                        !game_flagged &&
                        game_type == EMPTY) begin

                        queue[0] <= {
                            current_row,
                            current_col
                        };

                        visited[current_addr] <= 1'b1;

                        head <= 8'd0;
                        tail <= 8'd1;

                        state <= POP;

                    end

                    else begin

                        state <= DONE;

                    end

                end

                // Read the next empty cell
                POP: begin

                    if (head < tail) begin

                        current_row <= queue[head][7:4];
                        current_col <= queue[head][3:0];

                        head <= head + 1'b1;

                        neighbor_index <= 3'd0;

                        state <= SCAN;

                    end

                    else begin

                        state <= DONE;

                    end

                end

                // Check physical coordinate boundaries
                SCAN: begin

                    if (candidate_row >= 0 &&
                        candidate_row < 12 &&
                        candidate_col >= 0 &&
                        candidate_col < 12) begin

                        neighbor_row <=
                            candidate_row[3:0];

                        neighbor_col <=
                            candidate_col[3:0];

                        state <= CHECK;

                    end

                    else begin

                        state <= NEXT;

                    end

                end

                // Process one neighboring cell
                CHECK: begin

                    if (game_valid &&
                        !visited[neighbor_addr]) begin

                        // Prevent repeated processing
                        visited[neighbor_addr] <= 1'b1;

                        // Only empty cells propagate
                        if (!game_flagged &&
                            game_type == EMPTY &&
                            tail < 8'd144) begin

                            queue[tail] <= {
                                neighbor_row,
                                neighbor_col
                            };

                            tail <= tail + 1'b1;

                        end

                    end

                    state <= NEXT;

                end

                // Move to the next neighbor
                NEXT: begin

                    if (neighbor_index == 3'd7) begin

                        state <= POP;

                    end

                    else begin

                        neighbor_index <=
                            neighbor_index + 1'b1;

                        state <= SCAN;

                    end

                end

                // Signal completion for one cycle
                DONE: begin

                    state <= IDLE;

                end

                default: begin

                    state <= IDLE;

                end

            endcase

        end

    end

endmodule
