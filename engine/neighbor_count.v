`timescale 1ns/1ps

// Pure combinational eight-neighbor count. Invalid queries return zero.
module neighbor_count (
    input  wire [143:0] mine_map,
    input  wire [3:0]   map_size,
    input  wire [3:0]   row,
    input  wire [3:0]   col,
    output reg  [3:0]   count
);
    integer dr, dc;
    integer nr, nc;

    always @(*) begin
        count = 4'd0;
        nr = 0;
        nc = 0;
        if (map_size <= 4'd12 && row < map_size && col < map_size) begin
            for (dr = -1; dr <= 1; dr = dr + 1) begin
                for (dc = -1; dc <= 1; dc = dc + 1) begin
                    // Use signed integer temporaries: row-1 must not wrap.
                    nr = row;
                    nc = col;
                    nr = nr + dr;
                    nc = nc + dc;
                    if ((dr != 0 || dc != 0) &&
                        nr >= 0 && nc >= 0 &&
                        nr < map_size && nc < map_size) begin
                        if (mine_map[nr * 12 + nc])
                            count = count + 4'd1;
                    end
                end
            end
        end
    end
endmodule
