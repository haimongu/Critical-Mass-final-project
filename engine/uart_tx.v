`timescale 1ns / 1ps

module uart_tx #(
    parameter CLK_FREQ = 100_000_000,
    parameter BAUD_RATE = 115200
)(
    input wire clk,
    input wire reset,

    // Transmission interface
    input wire [7:0] tx_data,
    input wire tx_start,

    // UART output
    output reg tx,
    output reg tx_busy,
    output reg tx_done
);

    // Number of clock cycles per UART bit
    localparam CLKS_PER_BIT =
        (CLK_FREQ + BAUD_RATE / 2) / BAUD_RATE;

    // State definitions
    localparam [1:0]
        IDLE  = 2'd0,
        START = 2'd1,
        DATA  = 2'd2,
        STOP  = 2'd3;

    reg [1:0] state;

    // Baud rate counter
    reg [31:0] clk_counter;

    // Data bit index
    reg [2:0] bit_index;

    // Transmission data register
    reg [7:0] data_buffer;

    // UART transmission state machine
    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            tx <= 1'b1;
            tx_busy <= 1'b0;
            tx_done <= 1'b0;
            clk_counter <= 32'd0;
            bit_index <= 3'd0;
            data_buffer <= 8'd0;
        end
        else begin
            // Default completion signal
            tx_done <= 1'b0;

            case (state)
                // Wait for a transmission request
                IDLE: begin
                    tx <= 1'b1;
                    tx_busy <= 1'b0;
                    clk_counter <= 32'd0;
                    bit_index <= 3'd0;

                    if (tx_start) begin
                        // Store the input byte
                        data_buffer <= tx_data;
                        tx_busy <= 1'b1;
                        // Begin the start bit
                        tx <= 1'b0;
                        state <= START;
                    end
                end

                // Transmit the start bit
                START: begin
                    if (clk_counter == CLKS_PER_BIT - 1) begin
                        clk_counter <= 32'd0;
                        bit_index <= 3'd0;
                        tx <= data_buffer[0];
                        state <= DATA;
                    end
                    else begin
                        clk_counter <= clk_counter + 1'b1;
                    end
                end

                // Transmit eight data bits
                DATA: begin
                    if (clk_counter == CLKS_PER_BIT - 1) begin
                        clk_counter <= 32'd0;
                        // All data bits transmitted
                        if (bit_index == 3'd7) begin
                            tx <= 1'b1;
                            state <= STOP;
                        end
                        else begin
                            bit_index <= bit_index + 1'b1;
                            // Send the next data bit
                            tx <= data_buffer[bit_index + 1'b1];
                        end
                    end
                    else begin
                        clk_counter <= clk_counter + 1'b1;
                    end
                end

                // Transmit the stop bit
                STOP: begin
                    tx <= 1'b1;
                    if (clk_counter == CLKS_PER_BIT - 1) begin
                        clk_counter <= 32'd0;
                        tx_busy <= 1'b0;
                        tx_done <= 1'b1;
                        state <= IDLE;
                    end
                    else begin
                        clk_counter <= clk_counter + 1'b1;
                    end
                end

                default: begin
                    state <= IDLE;
                    tx <= 1'b1;
                    tx_busy <= 1'b0;
                    tx_done <= 1'b0;
                    clk_counter <= 32'd0;
                    bit_index <= 3'd0;
                end
            endcase
        end
    end
endmodule
