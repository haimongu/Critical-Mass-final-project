`timescale 1ns/1ps
// Standalone controller test with mock board, display and flood engine.
module game_fsm_tb;
    reg clk=0; always #5 clk=~clk;
    reg reset=1, restart=0, selected_mode=0, board_ready=0;
    reg [1:0] map_sel=0;
    reg coord_valid=0, display_done=0;
    reg [3:0] input_row=0,input_col=0;
    reg game_valid=1, game_revealed=0, game_flagged=0;
    reg [1:0] game_type=1;
    reg [143:0] mine_map=144'h2, reveal_mask=0, valid_mask=144'hf;
    reg flood_done=0, flood_write_en=0;
    reg [3:0] flood_read_row=0,flood_read_col=0,flood_write_row=0,flood_write_col=0;
    wire start,input_ready,display_start,game_won,game_lost,write_en,mode;
    wire flood_start,flood_reset,display_reset,busy;
    wire [1:0] map_sel_latched;
    wire [3:0] game_row,game_col,write_row,write_col,flood_seed_row,flood_seed_col;
    integer errors=0, writes=0;
    game_fsm dut (
        .clk(clk),.reset(reset),.restart(restart),.map_sel(map_sel),
        .selected_mode(selected_mode),.start(start),.map_sel_latched(map_sel_latched),
        .board_ready(board_ready),.coord_valid(coord_valid),.input_row(input_row),
        .input_col(input_col),.input_ready(input_ready),.display_start(display_start),
        .display_done(display_done),.game_won(game_won),.game_lost(game_lost),
        .game_row(game_row),.game_col(game_col),.game_valid(game_valid),
        .game_type(game_type),.game_revealed(game_revealed),.game_flagged(game_flagged),
        .write_en(write_en),.mode(mode),.write_row(write_row),.write_col(write_col),
        .mine_map(mine_map),.reveal_mask(reveal_mask),.valid_mask(valid_mask),
        .flood_start(flood_start),.flood_seed_row(flood_seed_row),.flood_seed_col(flood_seed_col),
        .flood_done(flood_done),.flood_read_row(flood_read_row),.flood_read_col(flood_read_col),
        .flood_write_en(flood_write_en),.flood_write_row(flood_write_row),.flood_write_col(flood_write_col),
        .flood_reset(flood_reset),.display_reset(display_reset),.busy(busy)
    );
    always @(posedge clk) begin
        if (write_en) begin
            writes <= writes+1;
            if (!mode) reveal_mask[write_row*12+write_col] <= 1;
        end
    end
    task check;
        input condition;
        input [8*100-1:0] message;
        begin
            if (condition !== 1'b1) begin
                errors=errors+1; $display("FAIL: %0s @ %0t",message,$time);
            end
        end
    endtask
    task tick; begin @(posedge clk); #1; end endtask
    task finish_display;
        begin
            wait(display_start); tick;
            @(negedge clk); display_done=1;
            tick;
            @(negedge clk); display_done=0;
        end
    endtask
    task new_board;
        begin
            @(negedge clk); restart=1; map_sel=2;
            tick;
            check(!game_lost && !game_won,"restart clears result");
            @(negedge clk); restart=0;
            #1; check(start && map_sel_latched==2,"start and latched map selection");
            tick; tick;
            check(!display_start && !input_ready,"old ready cannot start new game");
            @(negedge clk); board_ready=0; reveal_mask=0;
            tick;
            @(negedge clk); board_ready=1;
            tick;
            finish_display;
            check(input_ready,"input enabled after display");
        end
    endtask
    task command;
        input [3:0] r,c;
        input m;
        begin
            @(negedge clk); input_row=r; input_col=c; selected_mode=m; coord_valid=1;
            tick;
            @(negedge clk); coord_valid=0;
        end
    endtask
    initial begin
        tick;
        @(negedge clk); reset=0;
        #1; check(start,"initial map request");
        tick; tick;
        @(negedge clk); board_ready=1;
        tick; finish_display;
        check(input_ready,"initial display handshake");
        // Flag command: latch mode even when switch changes immediately.
        command(0,2,1); selected_mode=0;
        tick; check(write_en && mode && write_col==2,"flag uses latched mode and coordinate");
        tick; check(!write_en,"flag writes once");
        tick; finish_display;
        check(writes==1 && reveal_mask==0,"flag did not reveal");
        // Ignore a flagged cell in reveal mode.
        game_flagged=1;
        command(0,2,0); tick; finish_display;
        check(writes==1,"flagged cell blocks reveal");
        game_flagged=0;
        // Ignore invalid and already revealed coordinates.
        game_valid=0; command(9,9,0); tick; finish_display;
        game_valid=1; game_revealed=1; command(0,2,1); tick; finish_display;
        check(writes==1,"invalid and revealed cells ignored");
        game_revealed=0;
        // Number reveal.
        game_type=1; command(0,2,0); tick;
        check(write_en && !mode,"number reveal");
        tick; tick; finish_display;
        check(reveal_mask[2] && !game_won && !game_lost,"number revealed, game continues");
        // Empty cell: hand off to flood, then simulate final write and done.
        game_type=0; command(0,0,0); tick;
        check(flood_start && flood_seed_col==0,"flood start and seed");
        tick;
        @(negedge clk); selected_mode=1; flood_read_col=3;
        flood_write_col=0; flood_write_en=1;
        #1; check(game_col==3 && write_en && !mode && !input_ready,"flood owns ports and forces reveal");
        tick;
        @(negedge clk); flood_write_col=3; flood_done=1;
        tick;
        @(negedge clk); flood_write_en=0; flood_done=0;
        tick;
        check(game_won && !game_lost,"win after final flood write");
        finish_display;
        check(!input_ready && game_won,"win locks input");
        new_board;
        // Mine reveal.
        game_type=2; command(0,1,0); tick; tick; tick;
        check(game_lost && !game_won,"mine loss");
        finish_display;
        check(!input_ready,"loss locks input");
        new_board;
        // Reset during a flood operation.
        game_type=0; command(0,0,0); tick; tick;
        @(negedge clk); flood_write_en=1; restart=1;
        #1; check(flood_reset && display_reset && !write_en,"restart cancels flood write");
        tick;
        @(negedge clk); restart=0; flood_write_en=0;
        if(errors==0) $display("PASS: game_fsm_tb");
        else $display("FAIL: game_fsm_tb (%0d errors)",errors);
        $finish;
    end
    initial begin #100000; $display("FAIL: timeout"); $finish; end
endmodule
