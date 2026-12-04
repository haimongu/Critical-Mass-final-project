
`timescale 1ns / 1ps

module input_controller #(
    parameter DEBOUNCE_CYCLES = 1_000_000
)(
    input wire clk,
    input wire reset,

    // Physical FPGA inputs
    input wire [2:0] sw,
    input wire btnU,

    // Game control outputs
    output wire [1:0] map_sel,
    output wire selected_mode,
    output reg restart
);

    // Synchronizer registers
    (* ASYNC_REG = "TRUE" *)
    reg [2:0] sw_sync_1;

    (* ASYNC_REG = "TRUE" *)
    reg [2:0] sw_sync_2;

    (* ASYNC_REG = "TRUE" *)
    reg btn_sync_1;

    (* ASYNC_REG = "TRUE" *)
    reg btn_sync_2;

    // Debounced button state
    reg btn_stable;

    // Previous stable button state
    reg btn_previous;

    // Debounce counter
    reg [31:0] debounce_counter;

    // ========================================
    // 1. Input Synchronization
    // ========================================

    always @(posedge clk) begin

        if (reset) begin

            sw_sync_1 <= 3'b000;
            sw_sync_2 <= 3'b000;

            btn_sync_1 <= 1'b0;
            btn_sync_2 <= 1'b0;

        end

        else begin

            sw_sync_1 <= sw;
            sw_sync_2 <= sw_sync_1;

            btn_sync_1 <= btnU;
            btn_sync_2 <= btn_sync_1;

        end

    end

    // ========================================
    // 2. Switch Decoding
    // ========================================

    // Map size selection
    assign map_sel = sw_sync_2[1:0];

    // Reveal or flag mode
    assign selected_mode = sw_sync_2[2];

    // ========================================
    // 3. Button Debouncing
    // ========================================

    always @(posedge clk) begin

        if (reset) begin

            btn_stable <= 1'b0;

            debounce_counter <= 32'd0;

        end

        else begin

            // Input matches the stable state
            if (btn_sync_2 == btn_stable) begin

                debounce_counter <= 32'd0;

            end

            // Input remains different long enough
            else if (
                debounce_counter >=
                DEBOUNCE_CYCLES - 1
            ) begin

                btn_stable <= btn_sync_2;

                debounce_counter <= 32'd0;

            end

            // Continue checking input stability
            else begin

                debounce_counter <=
                    debounce_counter + 1'b1;

            end

        end

    end

    // ========================================
    // 4. Rising Edge Detection
    // ========================================

    always @(posedge clk) begin

        if (reset) begin

            btn_previous <= 1'b0;

            restart <= 1'b0;

        end

        else begin

            btn_previous <= btn_stable;

            // Generate a one-cycle restart pulse
            restart <= btn_stable &&
                       !btn_previous;

        end

    end

endmodule
