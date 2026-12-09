`timescale 1ns/1ps
module input_controller_tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg reset = 1;
    reg [2:0] sw = 0;
    reg btnU = 0;
    wire [1:0] map_sel;
    wire selected_mode, restart;
    integer errors = 0, pulses = 0;
    localparam integer DEBOUNCE_CYCLES = 1000000;

    // Check these named ports against the final input_controller module.
    input_controller dut (
        .clk(clk), .reset(reset), .sw(sw), .btnU(btnU),
        .map_sel(map_sel), .selected_mode(selected_mode), .restart(restart)
    );

    always @(posedge clk) if (!reset && restart) pulses <= pulses + 1;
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

    initial begin
        cycles(4); reset = 0;
        cycles(5); check(map_sel == 0 && !selected_mode && !restart, "reset state");
        sw = 3'b101; cycles(8);
        check(map_sel == 1 && selected_mode, "switch decoding 101");
        sw = 3'b010; cycles(8);
        check(map_sel == 2 && !selected_mode, "switch decoding 010");

        // Short button bounce must not cause a restart.
        btnU = 1; cycles(20); btnU = 0; cycles(20);
        btnU = 1; cycles(20); btnU = 0; cycles(20);
        check(pulses == 0, "reject short bounce");

        // Stable press and hold: exactly one pulse.
        btnU = 1; cycles(DEBOUNCE_CYCLES + 20);
        check(pulses == 1, "stable press produces one pulse");
        cycles(DEBOUNCE_CYCLES + 20);
        check(pulses == 1, "holding button does not repeat");
        btnU = 0; cycles(DEBOUNCE_CYCLES + 20);
        check(pulses == 1, "release does not restart");
        btnU = 1; cycles(DEBOUNCE_CYCLES + 20);
        check(pulses == 2, "second stable press");
        btnU = 0;
        if (errors == 0) $display("PASS: input_controller_tb");
        else $display("FAIL: input_controller_tb (%0d errors)", errors);
        $finish;
    end
    initial begin #100000000; $display("FAIL: timeout"); $finish; end
endmodule
