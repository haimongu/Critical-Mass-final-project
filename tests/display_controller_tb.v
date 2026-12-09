`timescale 1ns / 1ps

module display_controller_tb;
    reg clk = 0;
    always #5 clk = ~clk;

    reg reset = 1;
    reg display_start = 0;
    wire display_done, display_busy;
    reg [3:0] map_size = 6;
    reg [4:0] mine_count = 5;
    reg selected_mode = 0;
    reg game_won = 0, game_lost = 0;
    reg [15:0] elapsed_time = 23, score = 127;
    reg [15:0] best_score = 260, best_time = 50;
    reg record_valid = 0, new_record = 0;
    wire [3:0] display_row, display_col;
    wire display_valid, display_mine, display_revealed, display_flagged;
    wire [3:0] display_count;
    wire [7:0] tx_data;
    wire tx_start;
    reg tx_busy = 0, tx_done = 0;
    reg tx_reset = 1;
    reg [7:0] received [0:2047];
    reg [7:0] expected [0:2047];
    integer received_count = 0, expected_count = 0;
    integer errors = 0;
    integer delay_count = 0;
    integer done_count = 0;
    localparam [7:0] CR = 8'h0D, LF = 8'h0A;

    display_controller dut (
        .clk(clk), .reset(reset),
        .display_start(display_start), .display_done(display_done),
        .display_busy(display_busy),
        .map_size(map_size), .mine_count(mine_count),
        .selected_mode(selected_mode), .game_won(game_won), .game_lost(game_lost),
        .elapsed_time(elapsed_time), .score(score), .best_score(best_score),
        .best_time(best_time), .record_valid(record_valid), .new_record(new_record),
        .display_row(display_row), .display_col(display_col),
        .display_valid(display_valid), .display_mine(display_mine),
        .display_revealed(display_revealed), .display_flagged(display_flagged),
        .display_count(display_count), .tx_data(tx_data), .tx_start(tx_start),
        .tx_busy(tx_busy), .tx_done(tx_done)
    );

    // Mock board with hidden, flagged, empty, numbered and mine cells.
    assign display_valid = display_row < map_size && display_col < map_size;
    assign display_mine = display_row == 1 && (display_col == 1 || display_col == 2);
    assign display_flagged = (display_row == 0 && display_col == 1) ||
                             (display_row == 1 && display_col == 2);
    assign display_revealed = display_row == 0 && (display_col == 2 || display_col == 3);
    assign display_count = (display_row == 0 && display_col == 3) ? 4'd3 : 4'd0;

    // Mock transmitter with variable latency and a one-cycle done pulse.
    // Its reset is independent of the display reset, as on game restart.
    always @(posedge clk) begin
        if (tx_reset) begin
            tx_busy <= 0;
            tx_done <= 0;
            delay_count <= 0;
            received_count <= 0;
        end else begin
            tx_done <= 0;
            if (tx_start && tx_busy) begin
                errors = errors + 1;
                $display("FAIL: UART request while busy");
            end
            if (!tx_busy && tx_start) begin
                if (received_count >= 2048) begin
                    $display("FAIL: Capture overflow");
                    $finish;
                end
                received[received_count] <= tx_data;
                received_count <= received_count + 1;
                tx_busy <= 1;
                delay_count <= 2 + received_count % 5;
            end else if (tx_busy) begin
                if (delay_count == 0) begin
                    tx_busy <= 0;
                    tx_done <= 1;
                end else
                    delay_count <= delay_count - 1;
            end
        end
    end

    always @(posedge clk) begin
        if (tx_reset)
            done_count <= 0;
        else if (display_done)
            done_count <= done_count + 1;
    end

    task tick;
        begin
            @(posedge clk);
            #1;
        end
    endtask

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

    // Append right-aligned ASCII text to the reference stream.
    task append;
        input [1023:0] message;
        integer i;
        begin
            for (i = 127; i >= 0; i = i - 1) begin
                if (message[i*8 +: 8] != 0) begin
                    expected[expected_count] = message[i*8 +: 8];
                    expected_count = expected_count + 1;
                end
            end
        end
    endtask

    // Reference formatting uses division rather than the DUT's BCD algorithm.
    function [39:0] dec5;
        input integer value;
        integer i, v;
        begin
            v = value;
            for (i = 0; i < 5; i = i + 1) begin
                dec5[i*8 +: 8] = 8'h30 + v % 10;
                v = v / 10;
            end
        end
    endfunction

    function [15:0] dec2;
        input integer value;
        begin
            dec2[15:8] = 8'h30 + (value / 10) % 10;
            dec2[7:0] = 8'h30 + value % 10;
        end
    endfunction

    task build_expected;
        integer r, c;
        reg [7:0] ch;
        begin
            expected_count = 0;
            if (map_size != 6 && map_size != 8 && map_size != 10 && map_size != 12) begin
                append({CR, LF, "Invalid map size.", CR, LF});
            end else begin
                append({CR, LF, "========== MINESWEEPER ==========", CR, LF});
                append({"Map Size   : ", dec2(map_size), " x ", dec2(map_size), CR, LF});
                append({"Mines      : ", dec2(mine_count), CR, LF});
                if (selected_mode) append({"Mode       : FLAG", CR, LF});
                else append({"Mode       : REVEAL", CR, LF});
                append({"Time       : ", dec5(elapsed_time), " s", CR, LF});
                append({"Score      : ", dec5(score), CR, LF});
                if (record_valid) begin
                    append({"Best Score : ", dec5(best_score), CR, LF});
                    append({"Best Time  : ", dec5(best_time), " s", CR, LF});
                end else begin
                    append({"Best Score : --", CR, LF});
                    append({"Best Time  : --", CR, LF});
                end
                append({CR, LF, "    "});
                for (c = 1; c <= map_size; c = c + 1)
                    append({dec2(c), " "});
                append({CR, LF});
                for (r = 0; r < map_size; r = r + 1) begin
                    append({dec2(r + 1), "  "});
                    for (c = 0; c < map_size; c = c + 1) begin
                        ch = "#";
                        if (r == 0 && c == 1) ch = "F";
                        if (r == 0 && c == 2) ch = "0";
                        if (r == 0 && c == 3) ch = "3";
                        if (r == 1 && c == 2) ch = "F";
                        if (game_lost && r == 1 && (c == 1 || c == 2)) ch = "*";
                        append({" ", ch, " "});
                    end
                    append({CR, LF});
                end
                if (game_lost)
                    append({CR, LF, "GAME OVER!", CR, LF});
                else if (game_won) begin
                    append({CR, LF, "YOU WIN!", CR, LF});
                    if (new_record) append({"NEW HIGH SCORE!", CR, LF});
                end
                if (game_won || game_lost)
                    append({"Press BTNU to restart.", CR, LF});
                else
                    append({CR, LF, "Enter coordinates (RRCC): ", CR, LF});
            end
        end
    endtask

    task launch;
        begin
            @(negedge clk);
            display_start = 1;
            tick;
            check(display_busy, "Display starts");
            @(negedge clk);
            display_start = 0;
        end
    endtask

    task compare_frame;
        input integer offset;
        integer i;
        begin
            wait (display_done === 1'b1);
            #1;
            check(received_count - offset == expected_count, "Frame byte count matches");
            for (i = 0; i < expected_count; i = i + 1) begin
                if (received[offset+i] !== expected[i]) begin
                    errors = errors + 1;
                    $display("FAIL: Byte %0d expected %h got %h", i, expected[i], received[offset+i]);
                end
            end
            check(!display_busy && !tx_busy, "Display completes after final byte");
            tick;
            check(!display_done, "Display done is one cycle");
        end
    endtask

    task clear_capture;
        begin
            @(negedge clk);
            tx_reset = 1;
            tick;
            @(negedge clk);
            tx_reset = 0;
        end
    endtask

    task run_frame;
        begin
            clear_capture;
            build_expected;
            launch;
            compare_frame(0);
            check(done_count == 1, "One completion per frame");
        end
    endtask

    integer restart_offset;
    initial begin
        repeat (2) tick;
        @(negedge clk);
        reset = 0;
        tx_reset = 0;
        check(!display_busy && !display_done, "Reset returns to idle");

        // Normal six-by-six frame with no stored record.
        run_frame;

        // Eight-by-eight frame and frozen numeric/mode snapshots.
        map_size = 8; mine_count = 10; selected_mode = 1;
        record_valid = 1; elapsed_time = 30; score = 510;
        best_score = 510; best_time = 30;
        clear_capture;
        build_expected;
        launch;
        @(negedge clk);
        elapsed_time = 999; score = 1; selected_mode = 0;
        best_score = 0; best_time = 0; record_valid = 0;
        // A repeated start while busy must not replace the snapshot.
        display_start = 1;
        tick;
        @(negedge clk);
        display_start = 0;
        compare_frame(0);
        check(done_count == 1, "Busy start is ignored");

        // Ten-by-ten victory with a new independent record.
        map_size = 10; mine_count = 15; game_won = 1; new_record = 1;
        record_valid = 1; elapsed_time = 74; score = 776;
        best_score = 776; best_time = 74;
        run_frame;

        // Twelve-by-twelve loss, including maximum 16-bit decimal conversion.
        map_size = 12; mine_count = 22; game_won = 0; game_lost = 1;
        new_record = 0; elapsed_time = 65535; score = 0;
        best_score = 1115; best_time = 105;
        run_frame;

        // Victory without a new record must not emit the record message.
        game_won = 1; game_lost = 0; new_record = 0;
        elapsed_time = 120; score = 1100;
        run_frame;

        // Unsupported map size must terminate rather than overrun the board.
        map_size = 0;
        run_frame;

        // Abort an active display without resetting the transmitter.
        map_size = 6; mine_count = 5; game_won = 0; record_valid = 0;
        clear_capture;
        launch;
        wait (tx_busy && received_count >= 8);
        @(negedge clk);
        reset = 1;
        tick;
        check(!display_busy && !display_done && !tx_start, "Display restart aborts old frame");
        check(tx_busy, "In-flight UART byte is allowed to finish");
        restart_offset = received_count;
        @(negedge clk);
        reset = 0;
        build_expected;
        launch;
        compare_frame(restart_offset);
        check(done_count == 1, "Only replacement frame completes");

        if (errors == 0) $display("PASS: display_controller_tb");
        else $display("FAIL: %0d errors", errors);
        $finish;
    end

    initial begin
        #2000000;
        $display("FAIL: Simulation timeout");
        $finish;
    end
endmodule
