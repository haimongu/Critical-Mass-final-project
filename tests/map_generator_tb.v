`timescale 1ns/1ps
module map_generator_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset, start;
    reg [1:0] map_sel;
    wire [3:0] map_size;
    wire [4:0] mine_count;
    wire [143:0] mine_map;
    wire done;
    integer errors = 0;
    reg [143:0] saved_map;

    map_generator dut (
        .clk(clk), .reset(reset), .start(start), .map_sel(map_sel),
        .map_size(map_size), .mine_count(mine_count),
        .mine_map(mine_map), .done(done)
    );

    task check;
        input condition;
        input [8*100-1:0] message;
        begin
            if (condition !== 1'b1) begin
                $display("FAIL: %0s at %0t", message, $time);
                errors = errors + 1;
            end
        end
    endtask

    task test_map;
        input [1:0] sel;
        input [3:0] expected_size;
        input [4:0] expected_mines;
        integer i, total;
        begin
            @(negedge clk); map_sel = sel; start = 1;
            @(posedge clk); #1;
            check(done == 1, "done asserted after start");
            check(map_size == expected_size, "correct map size");
            check(mine_count == expected_mines, "correct mine_count output");
            total = 0;
            for (i = 0; i < 144; i = i + 1) begin
                if (mine_map[i] === 1'b1) total = total + 1;
                check(mine_map[i] === 1'b0 || mine_map[i] === 1'b1,
                      "mine bit is known");
                if (i/12 >= expected_size || i%12 >= expected_size)
                    check(mine_map[i] == 0, "no mine outside active board");
            end
            check(total == expected_mines, "exact number of distinct mine bits");
            saved_map = mine_map;
            @(negedge clk); start = 0; map_sel = ~sel;
            @(posedge clk); #1;
            check(done == 0, "done is a one-cycle pulse");
            check(mine_map == saved_map && map_size == expected_size &&
                  mine_count == expected_mines, "switch change alone does not change board");
            @(negedge clk); map_sel = sel; start = 1;
            @(posedge clk); #1;
            check(done && mine_map == saved_map, "fixed map is reproducible");
            @(negedge clk); start = 0;
            @(posedge clk); #1;
            $display("Checked %0dx%0d map with %0d mines", expected_size,
                     expected_size, expected_mines);
        end
    endtask

    initial begin
        reset = 1; start = 0; map_sel = 0;
        @(posedge clk); #1;
        check(map_size == 0 && mine_count == 0 && mine_map == 0 && !done,
              "reset outputs");
        @(negedge clk); reset = 0;
        test_map(2'b00, 4'd6, 5'd5);
        test_map(2'b01, 4'd8, 5'd10);
        test_map(2'b10, 4'd10, 5'd15);
        test_map(2'b11, 4'd12, 5'd22);
        @(negedge clk); reset = 1; start = 1;
        @(posedge clk); #1;
        check(map_size == 0 && mine_count == 0 && mine_map == 0 && !done,
              "reset takes precedence over start");
        if (errors == 0) $display("PASS: map_generator_tb");
        else $display("FAIL: map_generator_tb (%0d errors)", errors);
        $finish;
    end
endmodule
