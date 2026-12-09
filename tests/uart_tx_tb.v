`timescale 1ns / 1ps

module uart_tx_tb;

    localparam CLK_FREQ = 100_000_000;
    localparam BAUD_RATE = 10_000_000;

    localparam CLKS_PER_BIT =
        (CLK_FREQ + BAUD_RATE / 2) / BAUD_RATE;

    reg clk = 0;
    always #5 clk = ~clk;

    reg reset = 1;
    reg [7:0] tx_data = 0;
    reg tx_start = 0;

    wire tx;
    wire tx_busy;
    wire tx_done;

    integer errors = 0;

    // Device under test
    uart_tx #(
        .CLK_FREQ(CLK_FREQ),
        .BAUD_RATE(BAUD_RATE)
    ) dut (
        .clk(clk),
        .reset(reset),
        .tx_data(tx_data),
        .tx_start(tx_start),
        .tx(tx),
        .tx_busy(tx_busy),
        .tx_done(tx_done)
    );

    // Advance one clock cycle
    task tick;
        begin
            @(posedge clk);
            #1;
        end
    endtask

    // Check a test condition
    task check;
        input condition;
        input [799:0] message;
        begin
            if (condition !== 1'b1) begin
                errors = errors + 1;
                $display("FAIL: %0s", message);
            end
            else begin
                $display("PASS: %0s", message);
            end
        end
    endtask

    // Transmit and verify one byte
    task send_and_check;
        input [7:0] data;
        input test_busy_request;
        integer i;
        begin
            @(negedge clk);
            tx_data = data;
            tx_start = 1'b1;
            tick;

            check(tx_busy,
                  "Transmitter becomes busy");
            check(tx == 1'b0,
                  "Start bit begins");

            @(negedge clk);
            // Change input data during transmission
            tx_data = ~data;
            // Optionally request another byte while busy
            tx_start = test_busy_request;

            // Sample the middle of the start bit
            repeat (CLKS_PER_BIT / 2) tick;
            check(tx == 1'b0,
                  "Valid start bit");

            @(negedge clk);
            tx_start = 1'b0;

            // Sample each data bit
            for (i = 0; i < 8; i = i + 1) begin
                repeat (CLKS_PER_BIT) tick;
                if (tx !== data[i]) begin
                    errors = errors + 1;
                    $display(
                        "FAIL: Bit %0d expected %b got %b",
                        i, data[i], tx
                    );
                end
                check(tx_busy && !tx_done,
                      "Transmission remains active");
            end

            // Sample the stop bit
            repeat (CLKS_PER_BIT) tick;
            check(tx == 1'b1,
                  "Valid stop bit");
            check(tx_busy && !tx_done,
                  "Stop bit remains active");

            // Wait for the stop bit to complete
            repeat (CLKS_PER_BIT - CLKS_PER_BIT / 2) tick;
            check(tx_done,
                  "Transmission completed");
            check(!tx_busy,
                  "Transmitter returns to idle");
            check(tx == 1'b1,
                  "UART returns to high level");

            tick;
            check(!tx_done,
                  "Done lasts one clock cycle");
            $display("Tested byte: 0x%h", data);
        end
    endtask

    // Test sequence
    initial begin
        // Test 1: Reset and idle state
        repeat (2) tick;
        check(tx == 1'b1,
              "Idle output is high");
        check(!tx_busy,
              "Initially not busy");
        check(!tx_done,
              "Initially not done");

        @(negedge clk);
        reset = 0;

        // Test 2: ASCII digit
        send_and_check(8'h35, 1'b0);
        // Test 3: ASCII flag character
        send_and_check(8'h46, 1'b0);
        // Test 4: Hidden cell character
        send_and_check(8'h23, 1'b0);
        // Test 5: All zero bits
        send_and_check(8'h00, 1'b0);
        // Test 6: All one bits
        send_and_check(8'hFF, 1'b0);
        // Test 7: Alternating bits
        send_and_check(8'h55, 1'b0);
        send_and_check(8'hAA, 1'b0);
        // Test 8: Carriage return and line feed
        send_and_check(8'h0D, 1'b0);
        send_and_check(8'h0A, 1'b0);
        // Test 9: Ignore requests while busy
        send_and_check(8'hA5, 1'b1);

        repeat (CLKS_PER_BIT * 12) tick;
        check(!tx_busy && tx == 1'b1,
              "Busy request was not queued");

        // Test 10: Reset during transmission
        @(negedge clk);
        tx_data = 8'h55;
        tx_start = 1'b1;
        tick;
        @(negedge clk);
        tx_start = 0;
        repeat (CLKS_PER_BIT * 3) tick;

        @(negedge clk);
        reset = 1;
        tick;
        check(tx == 1'b1,
              "Reset restores idle output");
        check(!tx_busy && !tx_done,
              "Reset cancels transmission");

        // Test 11: Transmission after reset
        @(negedge clk);
        reset = 0;
        send_and_check(8'h41, 1'b0);

        // Final result
        if (errors == 0)
            $display("PASS: uart_tx_tb");
        else
            $display("FAIL: %0d errors", errors);
        $finish;
    end

    // Simulation watchdog
    initial begin
        #1000000;
        $display("FAIL: Simulation timeout");
        $finish;
    end
endmodule
