`timescale 1ns / 1ps

module coordinate_parser (
    input wire clk,
    input wire reset,
    input wire restart,

    input wire [7:0] rx_data,
    input wire rx_valid,

    input wire [3:0] map_size,
    input wire input_ready,

    output reg [3:0] input_row,
    output reg [3:0] input_col,
    output reg coord_valid
);

    localparam [7:0] ASCII_CR = 8'h0D;
    localparam [7:0] ASCII_LF = 8'h0A;

    reg [2:0] digit_count;
    reg [6:0] row_value;
    reg [6:0] col_value;
    reg discard_line;

    wire is_digit;
    wire is_newline;
    wire [3:0] digit;

    assign is_digit = (rx_data >= 8'h30) &&
                      (rx_data <= 8'h39);
    assign is_newline = (rx_data == ASCII_CR) ||
                        (rx_data == ASCII_LF);
    assign digit = rx_data[3:0];

    always @(posedge clk) begin
        if (reset || restart) begin
            digit_count <= 3'd0;
            row_value <= 7'd0;
            col_value <= 7'd0;
            discard_line <= 1'b0;

            input_row <= 4'd0;
            input_col <= 4'd0;
            coord_valid <= 1'b0;
        end
        else begin
            // Keep the output stable until the FSM accepts it.
            if (coord_valid && input_ready)
                coord_valid <= 1'b0;

            if (rx_valid) begin
                if (is_newline) begin
                    // Submit only a complete, in-range command.
                    if (!discard_line && !coord_valid &&
                        digit_count == 3'd4 &&
                        row_value >= 7'd1 &&
                        row_value <= {3'b000, map_size} &&
                        col_value >= 7'd1 &&
                        col_value <= {3'b000, map_size}) begin

                        input_row <= row_value - 7'd1;
                        input_col <= col_value - 7'd1;
                        coord_valid <= 1'b1;
                    end

                    // Empty lines and the LF after CR are harmless.
                    digit_count <= 3'd0;
                    row_value <= 7'd0;
                    col_value <= 7'd0;
                    discard_line <= 1'b0;
                end
                else if (discard_line || coord_valid ||
                         (digit_count == 3'd0 && !input_ready) ||
                         !is_digit || digit_count == 3'd4) begin
                    // Drop the entire invalid or busy line.
                    discard_line <= 1'b1;
                end
                else begin
                    // Decode RRCC without truncating two-digit values.
                    case (digit_count)
                        3'd0: row_value <= {3'b000, digit};
                        3'd1: row_value <= row_value * 7'd10 + digit;
                        3'd2: col_value <= {3'b000, digit};
                        3'd3: col_value <= col_value * 7'd10 + digit;
                        default: begin end
                    endcase
                    digit_count <= digit_count + 1'b1;
                end
            end
        end
    end

endmodule
