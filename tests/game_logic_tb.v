`timescale 1ns/1ps
module game_logic_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset = 1, restart = 0, board_ready = 1;
    reg [1:0] map_sel = 0;
    reg selected_mode = 0, game_valid = 1, game_revealed = 0, game_flagged = 0;
    reg [1:0] game_type = 1;
    reg [143:0] mine_map = 144'h2, reveal_mask = 0, valid_mask = 144'hf;
    reg timer_start = 0;
    wire [1:0] action;
    wire win_now, lose_now;
    wire [15:0] elapsed_time, score, best_score, best_time;
    wire record_valid, new_record;
    integer errors = 0;
    localparam [1:0] NO_ACTION=0, FLAG_CELL=1, REVEAL_CELL=2, FLOOD_FILL=3;

    // Assumed final interface: adjust names, widths and any record-update
    // handshake to match game_logic.v. See README before simulation.
    // Define FAST_SIM only if the DUT has a CLK_FREQ parameter.
`ifdef FAST_SIM
    game_logic #(.CLK_FREQ(10)) dut (
`else
    game_logic dut (
`endif
        .clk(clk), .reset(reset), .restart(restart), .board_ready(board_ready),
        .map_sel(map_sel), .selected_mode(selected_mode),
        .game_valid(game_valid), .game_type(game_type),
        .game_revealed(game_revealed), .game_flagged(game_flagged),
        .mine_map(mine_map), .reveal_mask(reveal_mask), .valid_mask(valid_mask),
        .timer_start(timer_start), .action(action), .win_now(win_now), .lose_now(lose_now),
        .elapsed_time(elapsed_time), .score(score), .best_score(best_score),
        .best_time(best_time), .record_valid(record_valid), .new_record(new_record)
    );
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
    task cycles;
        input integer n;
        begin repeat(n) @(negedge clk); #1; end
    endtask
    task new_game;
        input [1:0] m;
        begin
            restart=1; board_ready=0; map_sel=m; reveal_mask=0;
            cycles(3); restart=0; board_ready=1; cycles(3);
        end
    endtask
    task begin_timer;
        begin timer_start=1; cycles(1); timer_start=0; end
    endtask
    initial begin
        cycles(3); reset=0; cycles(3);
        check(!win_now && !lose_now && !record_valid, "initial result and record");
        check(elapsed_time == 0 && score == 0, "initial timer and score");
        game_valid=0; #1; check(action==NO_ACTION,"invalid cell ignored");
        game_valid=1; game_revealed=1; #1; check(action==NO_ACTION,"revealed cell ignored");
        game_revealed=0; selected_mode=1; #1; check(action==FLAG_CELL,"flag action");
        selected_mode=0; game_flagged=1; #1; check(action==NO_ACTION,"flag protects cell");
        game_flagged=0; game_type=0; #1; check(action==FLOOD_FILL,"empty triggers flood");
        game_type=1; #1; check(action==REVEAL_CELL,"number reveal");
        game_type=2; #1; check(action==REVEAL_CELL,"mine reveal");

        begin_timer;
        reveal_mask=144'h1; cycles(2);
        check(score==10 && !win_now && !lose_now,"one safe cell gives ten points");
`ifdef FAST_SIM
        cycles(10);
        check(elapsed_time>=1 && score==10-elapsed_time,"elapsed time deducted");
`endif
        reveal_mask=144'hd; cycles(4);
        check(win_now && !lose_now,"all three safe cells revealed");
        check(record_valid && best_score==score,"winning record saved");
        check(new_record,"new record indication");
        new_game(0);
        check(score==0 && elapsed_time==0 && record_valid,"restart retains record");
        new_game(1);
        check(!record_valid,"different map has independent record");
        begin_timer; reveal_mask=144'h2; cycles(4);
        check(lose_now && !win_now && !record_valid,"mine loss does not save record");
        new_game(0); check(record_valid,"original map record retained");
        reset=1; cycles(2); reset=0; cycles(2);
        check(!record_valid,"system reset clears record");
        if(errors==0) $display("PASS: game_logic_tb");
        else $display("FAIL: game_logic_tb (%0d errors)",errors);
        $finish;
    end
    initial begin #100000; $display("FAIL: timeout"); $finish; end
endmodule
