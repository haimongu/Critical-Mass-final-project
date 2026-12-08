`timescale 1ns/1ps
module board_memory_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset, start;
    reg [1:0] map_sel;
    wire [3:0] gen_size;
    wire [4:0] mine_count;
    wire [143:0] gen_mines;
    wire done;
    reg write_en, mode;
    reg [3:0] write_row, write_col;
    reg [3:0] game_row, game_col, display_row, display_col;
    wire game_valid, game_mine, game_revealed, game_flagged;
    wire display_valid, display_mine, display_revealed, display_flagged;
    wire [1:0] game_type, display_type;
    wire [3:0] game_count, display_count, map_size;
    wire [143:0] mine_map, reveal_mask, flag_mask, valid_mask;
    wire board_ready;
    integer errors = 0;
    integer r,c,sel,expected,wait_cycles,valid_total;
    reg [1:0] expected_type;
    reg [143:0] saved_mines, saved_reveal, saved_flags;

    map_generator generator (
        .clk(clk), .reset(reset), .start(start), .map_sel(map_sel),
        .map_size(gen_size), .mine_count(mine_count),
        .mine_map(gen_mines), .done(done)
    );

    board_memory dut (
        .clk(clk), .reset(reset), .init_en(done),
        .init_size(gen_size), .init_mines(gen_mines),
        .write_en(write_en), .mode(mode), .write_row(write_row), .write_col(write_col),
        .game_row(game_row), .game_col(game_col), .game_valid(game_valid),
        .game_mine(game_mine), .game_type(game_type), .game_revealed(game_revealed),
        .game_flagged(game_flagged), .game_count(game_count),
        .display_row(display_row), .display_col(display_col), .display_valid(display_valid),
        .display_mine(display_mine), .display_type(display_type),
        .display_revealed(display_revealed), .display_flagged(display_flagged),
        .display_count(display_count), .mine_map(mine_map),
        .reveal_mask(reveal_mask), .flag_mask(flag_mask), .valid_mask(valid_mask),
        .map_size(map_size), .board_ready(board_ready)
    );

    task check;
        input condition;
        input [8*110-1:0] message;
        begin
            if (condition !== 1'b1) begin
                $display("FAIL: %0s at %0t", message, $time);
                errors = errors + 1;
            end
        end
    endtask

    function integer ref_count;
        input integer rr, cc, size;
        input [143:0] mines;
        integer x,y;
        begin
            ref_count = 0;
            for (x = 0; x < size; x = x+1)
                for (y = 0; y < size; y = y+1)
                    if ((x != rr || y != cc) && x >= rr-1 && x <= rr+1 &&
                        y >= cc-1 && y <= cc+1 && mines[x*12+y])
                        ref_count = ref_count + 1;
        end
    endfunction

    task init_board;
        input [1:0] selection;
        begin
            @(negedge clk); map_sel = selection; start = 1; write_en = 0;
            @(posedge clk); #1;
            check(done, "generator done pulse");
            @(negedge clk); start = 0;
            @(posedge clk); #1; // board captures generator outputs
            check(!board_ready && reveal_mask == 0 && flag_mask == 0,
                  "init clears masks and deasserts ready");
            check(!game_valid && !display_valid && valid_mask == 0,
                  "reads invalid while initializing");
            // Attempts to write during classification must be ignored.
            @(negedge clk); write_en = 1; mode = 1; write_row = 0; write_col = 0;
            @(posedge clk); #1;
            check(flag_mask == 0, "write ignored while initializing");
            @(negedge clk); write_en = 0;
            wait_cycles = 1;
            while (board_ready !== 1'b1 && wait_cycles < 150) begin
                @(posedge clk); #1;
                wait_cycles = wait_cycles + 1;
            end
            check(board_ready && wait_cycles == 144, "classification completes after 144 cycles");
            check(mine_map == gen_mines && map_size == gen_size, "map captured correctly");
            check(reveal_mask == 0 && flag_mask == 0, "masks empty at ready");
        end
    endtask

    task write_cell;
        input [3:0] rr, cc;
        input op_mode;
        begin
            @(negedge clk);
            write_row = rr; write_col = cc; mode = op_mode; write_en = 1;
            @(posedge clk); #1;
            @(negedge clk); write_en = 0;
        end
    endtask

    task verify_map;
        begin
            valid_total = 0;
            for (r = 0; r < 12; r = r+1) begin
                for (c = 0; c < 12; c = c+1) begin
                    game_row = r; game_col = c;
                    display_row = r; display_col = c; #1;
                    if (r < map_size && c < map_size) begin
                        valid_total = valid_total + 1;
                        expected = ref_count(r,c,map_size,mine_map);
                        if (mine_map[r*12+c]) expected_type = 2'b10;
                        else if (expected == 0) expected_type = 2'b00;
                        else expected_type = 2'b01;
                        check(game_valid && display_valid && valid_mask[r*12+c], "valid cell");
                        check(game_mine == mine_map[r*12+c] && display_mine == game_mine,
                              "both ports return correct mine bit");
                        check(game_type == expected_type && display_type == expected_type,
                              "both ports return correct cell type");
                        check(game_count == expected[3:0] && display_count == expected[3:0],
                              "both ports return correct neighbor count");
                        check(!game_revealed && !game_flagged && !display_revealed && !display_flagged,
                              "cells initially hidden and unflagged");
                    end else begin
                        check(!game_valid && !display_valid && !valid_mask[r*12+c] &&
                              game_type == 2'b11 && display_type == 2'b11 &&
                              game_count == 0 && display_count == 0 &&
                              !game_mine && !display_mine, "inactive cell invalid");
                    end
                end
            end
            check(valid_total == map_size*map_size, "valid mask population");
        end
    endtask

    initial begin
        reset = 1; start = 0; map_sel = 0;
        write_en = 0; mode = 0; write_row = 0; write_col = 0;
        game_row = 0; game_col = 0; display_row = 0; display_col = 0;
        @(posedge clk); #1;
        check(!board_ready && mine_map == 0 && reveal_mask == 0 && flag_mask == 0,
              "reset clears memory");
        @(negedge clk); reset = 0;
        init_board(2'b00);
        verify_map;
        saved_mines = mine_map;

        // Fixed 6x6 map: (0,0) is empty, (0,4) is a mine.
        game_row = 0; game_col = 0; display_row = 0; display_col = 4; #1;
        check(game_type == 2'b00 && display_type == 2'b10 &&
              !game_mine && display_mine, "independent read coordinates");

        // Mode alone must not change a mask.
        @(negedge clk); mode = 1; write_en = 0;
        repeat (3) @(posedge clk); #1;
        check(flag_mask == 0 && reveal_mask == 0, "mode alone does not write");

        write_cell(0,0,1);
        check(flag_mask == 144'd1 && game_flagged && !display_flagged,
              "flag a safe cell, game and display ports independent");
        write_cell(0,0,0);
        check(flag_mask == 144'd1 && reveal_mask == 0, "flag blocks reveal");
        write_cell(0,0,1);
        check(flag_mask == 0, "second flag command clears flag");
        write_cell(0,0,0);
        check(reveal_mask == 144'd1 && game_revealed, "single reveal writes only one bit");
        write_cell(0,0,1);
        check(flag_mask == 0 && reveal_mask == 144'd1, "revealed cell cannot flag");
        write_cell(0,0,0);
        check(reveal_mask == 144'd1, "repeat reveal is idempotent");

        // Flag a mine: does not alter the underlying type.
        write_cell(0,4,1);
        check(display_flagged && display_mine && display_type == 2'b10,
              "flag does not change mine/type");
        saved_flags = flag_mask; saved_reveal = reveal_mask;
        write_cell(6,0,1); write_cell(0,6,0);
        write_cell(15,15,1);
        check(flag_mask == saved_flags && reveal_mask == saved_reveal,
              "out-of-range writes ignored");
        game_row = 15; game_col = 15; #1;
        check(!game_valid && game_type == 2'b11 && !game_flagged && !game_revealed,
              "out-of-range read is invalid");
        write_cell(0,4,1); write_cell(0,4,0);
        check(display_revealed && display_mine, "mine may be revealed for game-over logic");
        check(mine_map == saved_mines && (flag_mask & reveal_mask) == 0,
              "mine map immutable; masks mutually exclusive");

        // Reinitialize at every other size, then back to a small map.
        for (sel = 1; sel <= 3; sel = sel+1) begin
            init_board(sel[1:0]);
            verify_map;
            write_cell(0,0,1);
            check(flag_mask[0] == 1, "write works after changing size");
        end
        init_board(2'b00);
        verify_map;
        @(negedge clk); reset = 1;
        @(posedge clk); #1;
        check(!board_ready && map_size == 0 && valid_mask == 0 &&
              mine_map == 0 && reveal_mask == 0 && flag_mask == 0, "final reset");
        if (errors == 0) $display("PASS: board_memory_tb");
        else $display("FAIL: board_memory_tb (%0d errors)", errors);
        $finish;
    end

    // Watchdog prevents an indefinitely running test if a handshake breaks.
    initial begin
        #100000;
        $display("FAIL: board_memory_tb timed out");
        $finish;
    end
endmodule
