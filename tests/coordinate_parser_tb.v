`timescale 1ns / 1ps

module coordinate_parser_tb;
    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg reset = 1'b1;
    reg restart = 1'b0;
    reg [7:0] rx_data = 8'd0;
    reg rx_valid = 1'b0;
    reg [3:0] map_size = 4'd8;
    reg input_ready = 1'b0;

    wire [3:0] input_row;
    wire [3:0] input_col;
    wire coord_valid;

    integer errors = 0;
    integer accepted_count = 0;
    reg [3:0] last_row;
    reg [3:0] last_col;

    coordinate_parser dut (
        .clk(clk),
        .reset(reset),
        .restart(restart),
        .rx_data(rx_data),
        .rx_valid(rx_valid),
        .map_size(map_size),
        .input_ready(input_ready),
        .input_row(input_row),
        .input_col(input_col),
        .coord_valid(coord_valid)
    );

    // Model the FSM accepting coordinates on a rising edge.
    always @(posedge clk) begin
        if (reset) begin
            accepted_count <= 0;
            last_row <= 4'd0;
            last_col <= 4'd0;
        end
        else if (!restart && coord_valid && input_ready) begin
            accepted_count <= accepted_count + 1;
            last_row <= input_row;
            last_col <= input_col;
        end
    end

    task tick;
        begin
            @(posedge clk);
            #1;
        end
    endtask

    task check;
        input condition;
        input [639:0] message;
        begin
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL: %0s", message);
            end
            else
                $display("PASS: %0s", message);
        end
    endtask

    // Model a one-cycle UART RX valid pulse.
    task send_byte;
        input [7:0] data;
        begin
            @(negedge clk);
            rx_data = data;
            rx_valid = 1'b1;
            tick;
            @(negedge clk);
            rx_valid = 1'b0;
        end
    endtask

    task send_four;
        input [31:0] text_bytes;
        begin
            send_byte(text_bytes[31:24]);
            send_byte(text_bytes[23:16]);
            send_byte(text_bytes[15:8]);
            send_byte(text_bytes[7:0]);
        end
    endtask

    task send_command;
        input [31:0] text_bytes;
        input [7:0] terminator;
        begin
            send_four(text_bytes);
            send_byte(terminator);
            repeat (2) tick;
        end
    endtask

    task expect_accepted;
        input integer expected_count;
        input [3:0] expected_row;
        input [3:0] expected_col;
        begin
            check(accepted_count == expected_count &&
                  last_row == expected_row &&
                  last_col == expected_col && !coord_valid,
                  "Expected coordinate accepted exactly once");
        end
    endtask

    task expect_no_command;
        input integer expected_count;
        begin
            repeat (2) tick;
            check(accepted_count == expected_count && !coord_valid,
                  "No invalid or duplicate command accepted");
        end
    endtask

    initial begin
        repeat (2) tick;
        check(!coord_valid, "Reset clears valid");
        @(negedge clk);
        reset = 1'b0;
        input_ready = 1'b1;

        // A command is not valid until Enter arrives.
        send_four("0305");
        check(!coord_valid && accepted_count == 0,
              "Four digits alone do not submit a command");
        send_byte(8'h0D);
        check(coord_valid && input_row == 2 && input_col == 4,
              "0305 converts to zero-based (2,4)");
        tick;
        expect_accepted(1, 2, 4);
        send_byte(8'h0A);
        expect_no_command(1);

        // Lower and upper boundaries for all supported map sizes.
        map_size = 4'd6;
        send_command("0101", 8'h0A);
        expect_accepted(2, 0, 0);
        send_command("0606", 8'h0D);
        expect_accepted(3, 5, 5);
        send_command("0701", 8'h0D);
        expect_no_command(3);
        map_size = 4'd8;
        send_command("0808", 8'h0D);
        expect_accepted(4, 7, 7);
        send_command("0109", 8'h0D);
        expect_no_command(4);
        map_size = 4'd10;
        send_command("1010", 8'h0A);
        expect_accepted(5, 9, 9);
        send_command("1101", 8'h0D);
        expect_no_command(5);
        map_size = 4'd12;
        send_command("1212", 8'h0D);
        expect_accepted(6, 11, 11);
        send_command("1301", 8'h0D);
        expect_no_command(6);

        // Reject zero, overflow, invalid length, and non-digit input.
        send_command("0001", 8'h0D);
        expect_no_command(6);
        send_command("0100", 8'h0D);
        expect_no_command(6);
        send_command("1701", 8'h0D);
        expect_no_command(6);
        send_command("0199", 8'h0D);
        expect_no_command(6);
        send_command("01A2", 8'h0D);
        expect_no_command(6);
        send_byte("0");
        send_byte("1");
        send_byte(8'h0D);
        expect_no_command(6);
        send_four("0102");
        send_byte("3");
        send_byte(8'h0D);
        expect_no_command(6);
        send_byte(8'h0D);
        send_byte(8'h0A);
        expect_no_command(6);

        // A line started while the FSM is busy is discarded in full.
        @(negedge clk);
        input_ready = 1'b0;
        send_byte("9");
        @(negedge clk);
        input_ready = 1'b1;
        send_four("0102");
        send_byte(8'h0D);
        expect_no_command(6);
        send_command("0102", 8'h0D);
        expect_accepted(7, 0, 1);

        // If readiness drops after a line starts, hold the result.
        send_four("0406");
        input_ready = 1'b0;
        send_byte(8'h0D);
        repeat (5) tick;
        check(coord_valid && input_row == 3 && input_col == 5 &&
              accepted_count == 7, "Pending coordinate held while busy");
        send_byte("0");
        send_byte("1");
        check(coord_valid && input_row == 3 && input_col == 5,
              "Pending coordinate cannot be overwritten");
        @(negedge clk);
        input_ready = 1'b1;
        tick;
        expect_accepted(8, 3, 5);
        send_byte("0");
        send_byte("2");
        send_byte(8'h0D);
        expect_no_command(8);

        // Restart clears a partially typed command.
        send_byte("0");
        send_byte("3");
        restart = 1'b1;
        tick;
        @(negedge clk);
        restart = 1'b0;
        send_byte("0");
        send_byte("5");
        send_byte(8'h0D);
        expect_no_command(8);
        send_command("0305", 8'h0D);
        expect_accepted(9, 2, 4);

        // Restart also cancels a command waiting for acceptance.
        send_four("0202");
        input_ready = 1'b0;
        send_byte(8'h0D);
        check(coord_valid, "Command pending before restart");
        restart = 1'b1;
        tick;
        check(!coord_valid && input_row == 0 && input_col == 0,
              "Restart clears pending command");
        @(negedge clk);
        restart = 1'b0;
        input_ready = 1'b1;
        expect_no_command(9);
        send_command("0202", 8'h0A);
        expect_accepted(10, 1, 1);

        // System reset clears all parser registers.
        @(negedge clk);
        reset = 1'b1;
        tick;
        check(!coord_valid && input_row == 0 && input_col == 0,
              "System reset restores parser outputs");

        if (errors == 0)
            $display("PASS: coordinate_parser_tb");
        else
            $display("FAIL: %0d errors", errors);
        $finish;
    end

    initial begin
        #100000;
        $display("FAIL: Simulation timeout");
        $finish;
    end
endmodule
