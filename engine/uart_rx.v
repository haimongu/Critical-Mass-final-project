`timescale 1ns / 1ps

module uart_rx #(
    parameter CLK_FREQ = 100_000_000,
    parameter BAUD_RATE = 115200
)(
    input wire clk,
    input wire reset,
    input wire rx,

    output reg [7:0] rx_data,
    output reg rx_valid
);

    // Use the same rounded bit period as the transmitter.
    localparam CLKS_PER_BIT =
        (CLK_FREQ + BAUD_RATE / 2) / BAUD_RATE;
    localparam HALF_BIT = CLKS_PER_BIT / 2;

    localparam [2:0]
        IDLE      = 3'd0,
        START     = 3'd1,
        DATA      = 3'd2,
        STOP      = 3'd3,
        WAIT_HIGH = 3'd4;

    reg [2:0] state;
    reg [31:0] clk_counter;
    reg [2:0] bit_index;
    reg [7:0] data_buffer;

    // Synchronize the asynchronous UART input.
    (* ASYNC_REG = "TRUE" *) reg rx_sync_1;
    (* ASYNC_REG = "TRUE" *) reg rx_sync_2;

    always @(posedge clk) begin
        if (reset) begin
            rx_sync_1 <= 1'b1;
            rx_sync_2 <= 1'b1;
        end else begin
            rx_sync_1 <= rx;
            rx_sync_2 <= rx_sync_1;
        end
    end

    // Receive one 8N1 frame, least significant bit first.
    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            clk_counter <= 32'd0;
            bit_index <= 3'd0;
            data_buffer <= 8'd0;
            rx_data <= 8'd0;
            rx_valid <= 1'b0;
        end else begin
            rx_valid <= 1'b0;

            case (state)
                IDLE: begin
                    clk_counter <= 32'd0;
                    bit_index <= 3'd0;

                    // A low line may be the start of a frame.
                    if (!rx_sync_2)
                        state <= START;
                end

                START: begin
                    // Confirm the start bit near its center.
                    if (clk_counter == HALF_BIT - 1) begin
                        clk_counter <= 32'd0;
                        if (!rx_sync_2) begin
                            bit_index <= 3'd0;
                            state <= DATA;
                        end else begin
                            state <= IDLE;
                        end
                    end else begin
                        clk_counter <= clk_counter + 1'b1;
                    end
                end

                DATA: begin
                    // Sample each data bit one bit period apart.
                    if (clk_counter == CLKS_PER_BIT - 1) begin
                        clk_counter <= 32'd0;
                        data_buffer[bit_index] <= rx_sync_2;

                        if (bit_index == 3'd7)
                            state <= STOP;
                        else
                            bit_index <= bit_index + 1'b1;
                    end else begin
                        clk_counter <= clk_counter + 1'b1;
                    end
                end

                STOP: begin
                    if (clk_counter == CLKS_PER_BIT - 1) begin
                        clk_counter <= 32'd0;

                        // Publish the byte only with a valid stop bit.
                        if (rx_sync_2) begin
                            rx_data <= data_buffer;
                            rx_valid <= 1'b1;
                            state <= IDLE;
                        end else begin
                            // Discard a framing error and wait for idle.
                            state <= WAIT_HIGH;
                        end
                    end else begin
                        clk_counter <= clk_counter + 1'b1;
                    end
                end

                WAIT_HIGH: begin
                    clk_counter <= 32'd0;
                    if (rx_sync_2)
                        state <= IDLE;
                end

                default: begin
                    state <= IDLE;
                    clk_counter <= 32'd0;
                    bit_index <= 3'd0;
                end
            endcase
        end
    end

endmodule
