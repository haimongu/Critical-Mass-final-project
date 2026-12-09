`timescale 1ns / 1ps

module uart_rx_tb;

    localparam CLK_FREQ = 100_000_000;
    localparam BAUD_RATE = 6_250_000;
    localparam CLKS_PER_BIT =
        (CLK_FREQ + BAUD_RATE / 2) / BAUD_RATE;

    reg clk = 1'b0;
    always #5 clk = ~clk;

    reg reset = 1'b1;
    reg rx = 1'b1;
    wire [7:0] rx_data;
    wire rx_valid;

    integer errors = 0;
    integer received_count = 0;
    reg [7:0] received [0:63];
    reg previous_valid = 1'b0;

    uart_rx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) dut (
        .clk(clk),
        .reset(reset),
        .rx(rx),
        .rx_data(rx_data),
        .rx_valid(rx_valid)
    );

    // Record every valid byte and check pulse duration.
    always @(posedge clk) begin
        #1;
        if (reset) begin
            previous_valid = 1'b0;
        end else begin
            if (rx_valid) begin
                if (previous_valid) begin
                    errors = errors + 1;
                    $display("FAIL: rx_valid exceeds one cycle");
                end
                if (received_count < 64) begin
                    received[received_count] = rx_data;
                    received_count = received_count + 1;
                end else begin
                    errors = errors + 1;
                    $display("FAIL: Receive log overflow");
                end
            end
            previous_valid = rx_valid;
        end
    end

    task check;
        input condition;
        input [799:0] message;
        begin
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL: %0s", message);
            end else begin
                $display("PASS: %0s", message);
            end
        end
    endtask

    // Drive a complete bit between falling clock edges.
    task send_bit;
        input value;
        begin
            rx = value;
            repeat (CLKS_PER_BIT) @(negedge clk);
        end
    endtask

    // Send a UART frame with a selectable stop bit.
    task send_frame;
        input [7:0] data;
        input stop_bit;
        integer i;
        begin
            send_bit(1'b0);
            for (i = 0; i < 8; i = i + 1)
                send_bit(data[i]);
            send_bit(stop_bit);
        end
    endtask

    task send_and_check;
        input [7:0] data;
        integer before_count;
        begin
            before_count = received_count;
            send_frame(data, 1'b1);
            repeat (4) @(negedge clk);
            check(received_count == before_count + 1,
                  "Exactly one valid byte received");
            check(received[before_count] === data,
                  "Received byte matches transmitted data");
            check(!rx_valid, "Valid pulse has ended");
        end
    endtask

    integer saved_count;

    initial begin
        // Reset and idle behavior.
        repeat (4) @(negedge clk);
        check(rx_data == 8'd0 && !rx_valid,
              "Reset clears receive outputs");
        reset = 1'b0;
        repeat (CLKS_PER_BIT * 2) @(negedge clk);
        check(received_count == 0, "Idle produces no bytes");

        // ASCII and binary data patterns.
        send_and_check(8'h35);
        send_and_check(8'h46);
        send_and_check(8'h00);
        send_and_check(8'hFF);
        send_and_check(8'h55);
        send_and_check(8'hAA);
        send_and_check(8'h0D);
        send_and_check(8'h0A);

        // Back-to-back coordinate characters, with no extra gap.
        saved_count = received_count;
        send_frame(8'h30, 1'b1);
        send_frame(8'h33, 1'b1);
        send_frame(8'h30, 1'b1);
        send_frame(8'h35, 1'b1);
        send_frame(8'h0D, 1'b1);
        repeat (4) @(negedge clk);
        check(received_count == saved_count + 5,
              "Five consecutive bytes received");
        check(received[saved_count]     === 8'h30 &&
              received[saved_count + 1] === 8'h33 &&
              received[saved_count + 2] === 8'h30 &&
              received[saved_count + 3] === 8'h35 &&
              received[saved_count + 4] === 8'h0D,
              "0305 and Enter received in order");

        // A short low pulse is not a valid start bit.
        saved_count = received_count;
        rx = 1'b0;
        repeat (2) @(negedge clk);
        rx = 1'b1;
        repeat (CLKS_PER_BIT * 12) @(negedge clk);
        check(received_count == saved_count,
              "False start is rejected");
        send_and_check(8'h41);

        // A low stop bit must not publish data.
        saved_count = received_count;
        send_frame(8'hA5, 1'b0);
        repeat (CLKS_PER_BIT * 12) @(negedge clk);
        check(received_count == saved_count,
              "Invalid stop bit and held-low line rejected");
        check(rx_data == 8'h41,
              "Framing error preserves last valid byte");
        rx = 1'b1;
        repeat (CLKS_PER_BIT * 2) @(negedge clk);
        send_and_check(8'h42);

        // Reset during an incomplete frame.
        saved_count = received_count;
        send_bit(1'b0);
        send_bit(1'b1);
        reset = 1'b1;
        rx = 1'b1;
        repeat (4) @(negedge clk);
        check(!rx_valid && rx_data == 8'd0,
              "Reset cancels incomplete reception");
        reset = 1'b0;
        repeat (CLKS_PER_BIT * 12) @(negedge clk);
        check(received_count == saved_count,
              "No byte emitted after aborted frame");
        send_and_check(8'h43);

        if (errors == 0)
            $display("PASS: uart_rx_tb");
        else
            $display("FAIL: %0d errors", errors);
        $finish;
    end

    initial begin
        #1000000;
        $display("FAIL: Simulation timeout");
        $finish;
    end

endmodule
