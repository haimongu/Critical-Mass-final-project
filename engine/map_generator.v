
`timescale 1ns/1ps

// Fixed-map ROM with registered outputs. Internal coordinates are zero-based.
// Address = row*12 + col, even for smaller boards.
module map_generator (
    input  wire         clk,
    input  wire         reset,
    input  wire         start,
    input  wire [1:0]   map_sel,
    output reg  [3:0]   map_size,
    output reg  [4:0]   mine_count,
    output reg  [143:0] mine_map,
    output reg          done
);
    // Each set bit is a mine. Unused cells are always zero.
    // Fixed layouts make the first version reproducible; no random seed.
    localparam [143:0] MAP_6  = 144'h000000000000000000010001020004000010;
    localparam [143:0] MAP_8  = 144'h000000000000012080004020001010082020;
    localparam [143:0] MAP_10 = 144'h000000080010202020088201020104040208;
    localparam [143:0] MAP_12 = 144'h010202040808101220804080211440104820;

    always @(posedge clk) begin
        if (reset) begin
            map_size   <= 4'd0;
            mine_count <= 5'd0;
            mine_map   <= 144'd0;
            done       <= 1'b0;
        end else begin
            done <= 1'b0;
            // start must be a one-cycle request from the controller.
            if (start) begin
                case (map_sel)
                    2'b00: begin
                        map_size <= 4'd6;  mine_count <= 5'd5;
                        mine_map <= MAP_6;
                    end
                    2'b01: begin
                        map_size <= 4'd8;  mine_count <= 5'd10;
                        mine_map <= MAP_8;
                    end
                    2'b10: begin
                        map_size <= 4'd10; mine_count <= 5'd15;
                        mine_map <= MAP_10;
                    end
                    2'b11: begin
                        map_size <= 4'd12; mine_count <= 5'd22;
                        mine_map <= MAP_12;
                    end
                    default: begin
                        map_size <= 4'd0; mine_count <= 5'd0;
                        mine_map <= 144'd0;
                    end
                endcase
                done <= 1'b1;
            end
        end
    end
endmodule
