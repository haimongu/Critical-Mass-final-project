`timescale 1ns/1ps
module neighbor_count_tb;
    reg [143:0] mine_map;
    reg [3:0] map_size, row, col;
    wire [3:0] count;
    integer errors = 0;
    integer s, r, c, a;
    integer seed;

    neighbor_count dut (
        .mine_map(mine_map), .map_size(map_size), .row(row),
        .col(col), .count(count)
    );

    // Independent reference: scan the whole active board rather than
    // reproduce the DUT's nested offset loops.
    function integer reference_count;
        input integer rr, cc, size;
        input [143:0] mines;
        integer x, y;
        begin
            reference_count = 0;
            if (size <= 12 && rr < size && cc < size) begin
                for (x = 0; x < size; x = x + 1)
                    for (y = 0; y < size; y = y + 1)
                        if ((x != rr || y != cc) &&
                            x >= rr-1 && x <= rr+1 &&
                            y >= cc-1 && y <= cc+1 && mines[x*12+y])
                            reference_count = reference_count + 1;
            end
        end
    endfunction

    task check_count;
        input integer rr, cc, expected;
        begin
            row = rr; col = cc; #1;
            if (count !== expected[3:0]) begin
                $display("FAIL: size=%0d row=%0d col=%0d expected=%0d got=%0d",
                         map_size, row, col, expected, count);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        seed = 12345;
        map_size = 6; mine_map = 0; row = 0; col = 0;
        check_count(2,2,0);
        mine_map[2*12+2] = 1;
        check_count(2,2,0); // center never counts itself
        mine_map[1*12+1] = 1; mine_map[1*12+2] = 1;
        mine_map[2*12+3] = 1;
        check_count(2,2,3);
        mine_map = {144{1'b1}};
        check_count(0,0,3);
        check_count(0,3,5);
        check_count(3,3,8);
        check_count(5,5,3);
        check_count(6,0,0);
        check_count(0,6,0);
        // All physical bits set: cells outside each logical board must
        // still be ignored. Test all valid and invalid coordinate pairs.
        for (s = 6; s <= 12; s = s + 2) begin
            map_size = s;
            mine_map = {144{1'b1}};
            for (r = 0; r < 16; r = r + 1)
                for (c = 0; c < 16; c = c + 1)
                    check_count(r,c,reference_count(r,c,s,mine_map));
            // Seeded nonuniform map tests for diagonal and wraparound errors.
            for (a = 0; a < 144; a = a + 1)
                mine_map[a] = ($random(seed) & 3) == 0;
            for (r = 0; r < 16; r = r + 1)
                for (c = 0; c < 16; c = c + 1)
                    check_count(r,c,reference_count(r,c,s,mine_map));
        end
        map_size = 0; check_count(0,0,0);
        map_size = 15; check_count(1,1,0);
        if (errors == 0) $display("PASS: neighbor_count_tb");
        else $display("FAIL: neighbor_count_tb (%0d errors)", errors);
        $finish;
    end
endmodule
