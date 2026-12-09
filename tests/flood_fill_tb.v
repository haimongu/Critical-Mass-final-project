`timescale 1ns/1ps
module flood_fill_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset = 1, start = 0;
    reg [3:0] seed_row = 0, seed_col = 0;
    wire [3:0] read_row, read_col, write_row, write_col;
    wire write_en, done;
    reg [143:0] reveal_mask = 0, flag_mask = 0;
    reg [143:0] valid_mask = 0, mine_map = 0;
    reg read_valid, read_revealed, read_flagged;
    reg [1:0] read_type;
    integer errors = 0, writes = 0;
    integer r, c, a, rr, cc;
    integer rd, wr;
    localparam [1:0] EMPTY=0, NUMBER=1, MINE=2, INVALID=3;

    // Check these named ports against the final flood_fill module.
    flood_fill dut (
        .clk(clk), .reset(reset), .start(start),
        .seed_row(seed_row), .seed_col(seed_col),
        .read_row(read_row), .read_col(read_col),
        .cell_valid(read_valid), .cell_type(read_type),
        .cell_revealed(read_revealed), .cell_flagged(read_flagged),
        .write_en(write_en), .write_row(write_row), .write_col(write_col),
        .done(done)
    );

    // Combinational board read model: 6x6 in a 12-column address space.
    // One mine at (0,0), its three neighboring cells are NUMBER.
    always @* begin
        rd = read_row*12 + read_col;
        read_valid = 0; read_type = INVALID;
        read_revealed = 0; read_flagged = 0;
        if (read_row < 6 && read_col < 6) begin
            read_valid = valid_mask[rd];
            read_revealed = reveal_mask[rd];
            read_flagged = flag_mask[rd];
            if (mine_map[rd]) read_type = MINE;
            else if (read_row <= 1 && read_col <= 1) read_type = NUMBER;
            else read_type = EMPTY;
        end
    end
    task check;
        input condition;
        input [8*100-1:0] message;
        begin
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL: %0s at %0t", message, $time);
            end
        end
    endtask
    // Model synchronous reveal writes, checking all accesses.
    always @(posedge clk) begin
        if (!reset && write_en) begin
            wr = write_row*12 + write_col;
            if (write_row >= 6 || write_col >= 6 ||
                !valid_mask[wr] || mine_map[wr] || flag_mask[wr]) begin
                errors = errors + 1;
                $display("FAIL: illegal reveal (%0d,%0d)",write_row,write_col);
            end else begin
                reveal_mask[wr] <= 1;
                writes <= writes + 1;
            end
        end
    end
    task run_fill;
        input [3:0] row, col;
        begin
            @(negedge clk); seed_row = row; seed_col = col; start = 1;
            @(negedge clk); start = 0;
            wait(done === 1'b1);
            @(negedge clk);
        end
    endtask
    initial begin
        for (r=0; r<6; r=r+1)
            for (c=0; c<6; c=c+1) valid_mask[r*12+c] = 1;
        mine_map[0] = 1;
        flag_mask[65] = 1; // (5,5), protected safe cell
        repeat(3) @(negedge clk); reset = 0;
        run_fill(3,3);
        check(reveal_mask == (valid_mask & ~mine_map & ~flag_mask),
              "reveal all reachable safe unflagged cells including numbers");
        check(writes == 34, "34 safe cells written exactly once");
        check(!reveal_mask[0] && !reveal_mask[65], "mine and flag protected");

        // Start again from a previously revealed empty cell. The unflagged
        // cell must be reachable through already opened empty cells.
        flag_mask = 0;
        run_fill(3,3);
        check(reveal_mask == (valid_mask & ~mine_map), "previously revealed blanks can propagate");
        check(writes == 35, "only one additional reveal write");
        if (errors == 0) $display("PASS: flood_fill_tb");
        else $display("FAIL: flood_fill_tb (%0d errors)", errors);
        $finish;
    end
    initial begin #2000000; $display("FAIL: timeout"); $finish; end
endmodule
