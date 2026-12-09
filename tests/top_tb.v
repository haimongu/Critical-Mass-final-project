`timescale 1ns / 1ps

module top_tb;
    localparam CLK_FREQ = 100_000_000;
    localparam BAUD_RATE = 5_000_000;
    localparam BIT_NS = 200;

    reg clk = 0;
    always #5 clk = ~clk;
    reg [2:0] sw = 3'b000;
    reg btnU = 0, btnC = 1;
    reg uart_rxd = 1;
    wire uart_txd;
    wire [7:0] pc_data;
    wire pc_valid;

    integer errors = 0;
    integer commands = 0;
    integer frames = 0;
    integer i, r, c, mine_addr;
    reg [15:0] saved_score, saved_time;
    reg [127:0] text_window = 0;
    reg saw_win = 0, saw_loss = 0, saw_record = 0;
    reg saw_title = 0;

    top #(.CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE),
          .DEBOUNCE_CYCLES(4)) dut (
        .clk(clk), .sw(sw), .btnU(btnU), .btnC(btnC),
        .uart_rxd(uart_rxd), .uart_txd(uart_txd)
    );

    // Decode the actual serial output, not the internal byte bus.
    uart_rx #(.CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE)) u_pc_rx (
        .clk(clk), .reset(dut.reset), .rx(uart_txd),
        .rx_data(pc_data), .rx_valid(pc_valid)
    );

    always @(posedge clk) begin
        if (!dut.reset) begin
            if (dut.coord_valid && dut.input_ready)
                commands <= commands + 1;
            if (dut.display_done)
                frames <= frames + 1;
            if (pc_valid) begin
                text_window <= {text_window[119:0], pc_data};
                if ({text_window[79:0], pc_data} == "MINESWEEPER")
                    saw_title <= 1;
                if ({text_window[55:0], pc_data} == "YOU WIN!")
                    saw_win <= 1;
                if ({text_window[71:0], pc_data} == "GAME OVER!")
                    saw_loss <= 1;
                if ({text_window[111:0], pc_data} == "NEW HIGH SCORE!")
                    saw_record <= 1;
            end
        end
    end

    task check;
        input condition;
        input [799:0] message;
        begin
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL: %0s", message);
            end else
                $display("PASS: %0s", message);
        end
    endtask

    // Drive complete 8N1 frames from the host side.
    task send_byte;
        input [7:0] data;
        integer b;
        begin
            @(negedge clk);
            uart_rxd = 0;
            #BIT_NS;
            for (b = 0; b < 8; b = b + 1) begin
                uart_rxd = data[b];
                #BIT_NS;
            end
            uart_rxd = 1;
            #BIT_NS;
        end
    endtask

    task send_coord;
        input integer row;
        input integer col;
        begin
            send_byte(8'h30 + (row / 10));
            send_byte(8'h30 + (row % 10));
            send_byte(8'h30 + (col / 10));
            send_byte(8'h30 + (col % 10));
            send_byte(8'h0D);
        end
    endtask

    // Wait for a complete new display after a command.
    task play_cell;
        input integer row;
        input integer col;
        integer before_commands, before_frames;
        begin
            wait (dut.input_ready === 1'b1);
            before_commands = commands;
            before_frames = frames;
            send_coord(row, col);
            wait (commands > before_commands);
            wait (frames > before_frames);
            @(negedge clk);
            check(commands == before_commands + 1, "One command accepted");
        end
    endtask

    task restart_map;
        input [1:0] difficulty;
        integer before_frames;
        begin
            @(negedge clk);
            sw = {1'b0, difficulty};
            repeat (8) @(negedge clk);
            before_frames = frames;
            btnU = 1;
            repeat (16) @(negedge clk);
            btnU = 0;
            wait (frames > before_frames);
            wait (dut.input_ready === 1'b1);
            @(negedge clk);
        end
    endtask

    initial begin
        repeat (12) @(negedge clk);
        btnC = 0;
        wait (dut.input_ready === 1'b1);
        @(negedge clk);
        check(dut.map_size == 6 && dut.mine_count == 5, "Initial 6x6 map");
        check(saw_title, "Title received over UART");
        check(!dut.record_valid, "No initial record");

        // Verify flag and unflag through physical switch and UART inputs.
        sw[2] = 1;
        repeat (8) @(negedge clk);
        play_cell(1, 1);
        check(dut.flag_mask[0] && !dut.reveal_mask[0], "Flag cell");
        play_cell(1, 1);
        check(!dut.flag_mask[0], "Unflag cell");
        check(dut.score == 0 && dut.elapsed_time == 0, "Flags do not score or start timer");
        sw[2] = 0;
        repeat (8) @(negedge clk);

        // Reveal all safe cells; skip cells already expanded by flood fill.
        for (r = 0; r < 6; r = r + 1) begin
            for (c = 0; c < 6; c = c + 1) begin
                if (!dut.game_won && !dut.mine_map[r*12+c] &&
                    !dut.reveal_mask[r*12+c])
                    play_cell(r+1, c+1);
            end
        end
        check(dut.game_won && !dut.game_lost, "Win after all safe cells revealed");
        check(dut.record_valid && dut.new_record, "Winning record stored");
        check(dut.best_score == dut.score, "Record matches final score");
        check(dut.score == 310, "Full score at accelerated simulation time");
        check(saw_win && saw_record, "Win and record text received over UART");
        saved_score = dut.best_score;
        saved_time = dut.best_time;

        // A different map has an independent record.
        restart_map(2'b01);
        check(dut.map_size == 8 && dut.mine_count == 10, "8x8 map selected");
        check(!dut.record_valid, "8x8 record initially empty");
        check(dut.reveal_mask == 0 && dut.flag_mask == 0, "Restart clears board masks");

        // Select a mine from the actual map rather than assuming its location.
        mine_addr = -1;
        for (i = 0; i < 144; i = i + 1)
            if (mine_addr == -1 && dut.mine_map[i] && dut.valid_mask[i])
                mine_addr = i;
        check(mine_addr >= 0, "Map contains a mine");
        if (mine_addr >= 0) begin
            play_cell(mine_addr/12+1, mine_addr%12+1);
            check(dut.game_lost && !dut.game_won, "Revealing mine loses game");
            check(!dut.record_valid, "Loss does not create record");
            check(saw_loss, "Loss message received over UART");
        end

        restart_map(2'b10);
        check(dut.map_size == 10 && dut.mine_count == 15, "10x10 map selected");
        restart_map(2'b11);
        check(dut.map_size == 12 && dut.mine_count == 22, "12x12 map selected");
        restart_map(2'b00);
        check(dut.map_size == 6 && dut.record_valid, "6x6 record preserved");
        check(dut.best_score == saved_score && dut.best_time == saved_time,
              "Record unchanged across map switches");
        check(!dut.new_record && dut.score == 0, "New game state cleared");

        // System reset is intentionally different from restart.
        btnC = 1;
        repeat (12) @(negedge clk);
        btnC = 0;
        wait (dut.input_ready === 1'b1);
        @(negedge clk);
        check(!dut.record_valid, "System reset clears records");
        if (errors == 0) $display("PASS: top_tb");
        else $display("FAIL: %0d errors", errors);
        $finish;
    end

    initial begin
        #500000000;
        $display("FAIL: System simulation timeout");
        $finish;
    end
endmodule
