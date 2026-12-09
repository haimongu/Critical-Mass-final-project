`timescale 1ns / 1ps

module display_controller (
    input wire clk,
    input wire reset,
    input wire display_start,
    output reg display_done,
    output wire display_busy,

    // Game information
    input wire [3:0] map_size,
    input wire [4:0] mine_count,
    input wire selected_mode,
    input wire game_won,
    input wire game_lost,
    input wire [15:0] elapsed_time,
    input wire [15:0] score,
    input wire [15:0] best_score,
    input wire [15:0] best_time,
    input wire record_valid,
    input wire new_record,

    // Combinational board read port
    output reg [3:0] display_row,
    output reg [3:0] display_col,
    input wire display_valid,
    input wire display_mine,
    input wire display_revealed,
    input wire display_flagged,
    input wire [3:0] display_count,

    // UART transmitter interface
    output reg [7:0] tx_data,
    output wire tx_start,
    input wire tx_busy,
    input wire tx_done
);
    localparam [7:0] CR = 8'h0D, LF = 8'h0A;
    localparam [1:0] IDLE = 0, SEND = 1, WAIT_TX = 2;
    localparam [4:0]
        HEADER = 0, MAP_INFO = 1, MINES = 2, MODE = 3,
        TIME_INFO = 4, SCORE_INFO = 5, BEST_SCORE = 6,
        BEST_TIME = 7, COL_PREFIX = 8, COL_LABEL = 9,
        COL_END = 10, ROW_PREFIX = 11, CELL = 12,
        ROW_END = 13, RESULT = 14, NEW_RECORD = 15,
        PROMPT = 16, ERROR_MAP = 17;

    reg [1:0] state;
    reg [4:0] phase;
    reg [5:0] byte_index;
    reg [3:0] size_snapshot;
    reg [4:0] mines_snapshot;
    reg mode_snapshot, won_snapshot, lost_snapshot;
    reg valid_snapshot, new_snapshot;
    reg [15:0] time_snapshot, score_snapshot;
    reg [15:0] best_score_snapshot, best_time_snapshot;

    reg [383:0] segment;
    reg [5:0] segment_len;
    reg [15:0] number_value;
    wire [39:0] digits;
    reg [7:0] cell_char;

    assign display_busy = (state != IDLE);
    assign tx_start = !reset && (state == SEND) && !tx_busy;

    // Convert a 16-bit unsigned number to five ASCII digits.
    function [39:0] decimal_ascii;
        input [15:0] value;
        reg [19:0] bcd;
        integer i, j;
        begin
            bcd = 20'd0;
            for (i = 15; i >= 0; i = i - 1) begin
                for (j = 0; j < 5; j = j + 1) begin
                    if (bcd[j*4 +: 4] >= 4'd5)
                        bcd[j*4 +: 4] = bcd[j*4 +: 4] + 4'd3;
                end
                bcd = {bcd[18:0], value[i]};
            end
            for (j = 0; j < 5; j = j + 1)
                decimal_ascii[j*8 +: 8] = 8'h30 + bcd[j*4 +: 4];
        end
    endfunction

    // Share one decimal converter among all numeric fields.
    always @(*) begin
        number_value = 16'd0;
        case (phase)
            MAP_INFO:   number_value = {12'd0, size_snapshot};
            MINES:      number_value = {11'd0, mines_snapshot};
            TIME_INFO:  number_value = time_snapshot;
            SCORE_INFO: number_value = score_snapshot;
            BEST_SCORE: number_value = best_score_snapshot;
            BEST_TIME:  number_value = best_time_snapshot;
            COL_LABEL:  number_value = {12'd0, display_col} + 16'd1;
            ROW_PREFIX: number_value = {12'd0, display_row} + 16'd1;
            default:    number_value = 16'd0;
        endcase
    end
    assign digits = decimal_ascii(number_value);

    // Hide unrevealed cells during play and expose mines on loss.
    always @(*) begin
        if (!display_valid)
            cell_char = 8'h3F;
        else if (lost_snapshot && display_mine)
            cell_char = 8'h2A;
        else if (display_flagged)
            cell_char = 8'h46;
        else if (!display_revealed)
            cell_char = 8'h23;
        else if (display_mine)
            cell_char = 8'h2A;
        else if (display_count <= 4'd8)
            cell_char = 8'h30 + {4'd0, display_count};
        else
            cell_char = 8'h3F;
    end

    // Each phase produces a short, right-aligned ASCII segment.
    always @(*) begin
        segment = 384'd0;
        segment_len = 6'd1;
        case (phase)
            HEADER: begin
                segment = {CR, LF, "========== MINESWEEPER ==========", CR, LF};
                segment_len = 6'd37;
            end
            MAP_INFO: begin
                segment = {"Map Size   : ", digits[15:0], " x ", digits[15:0], CR, LF};
                segment_len = 6'd22;
            end
            MINES: begin
                segment = {"Mines      : ", digits[15:0], CR, LF};
                segment_len = 6'd17;
            end
            MODE: begin
                if (mode_snapshot) begin
                    segment = {"Mode       : FLAG", CR, LF};
                    segment_len = 6'd19;
                end else begin
                    segment = {"Mode       : REVEAL", CR, LF};
                    segment_len = 6'd21;
                end
            end
            TIME_INFO: begin
                segment = {"Time       : ", digits, " s", CR, LF};
                segment_len = 6'd22;
            end
            SCORE_INFO: begin
                segment = {"Score      : ", digits, CR, LF};
                segment_len = 6'd20;
            end
            BEST_SCORE: begin
                if (valid_snapshot) begin
                    segment = {"Best Score : ", digits, CR, LF};
                    segment_len = 6'd20;
                end else begin
                    segment = {"Best Score : --", CR, LF};
                    segment_len = 6'd17;
                end
            end
            BEST_TIME: begin
                if (valid_snapshot) begin
                    segment = {"Best Time  : ", digits, " s", CR, LF};
                    segment_len = 6'd22;
                end else begin
                    segment = {"Best Time  : --", CR, LF};
                    segment_len = 6'd17;
                end
            end
            COL_PREFIX: begin
                segment = {CR, LF, "    "};
                segment_len = 6'd6;
            end
            COL_LABEL: begin
                segment = {digits[15:0], " "};
                segment_len = 6'd3;
            end
            COL_END, ROW_END: begin
                segment = {CR, LF};
                segment_len = 6'd2;
            end
            ROW_PREFIX: begin
                segment = {digits[15:0], "  "};
                segment_len = 6'd4;
            end
            CELL: begin
                segment = {" ", cell_char, " "};
                segment_len = 6'd3;
            end
            RESULT: begin
                if (lost_snapshot) begin
                    segment = {CR, LF, "GAME OVER!", CR, LF};
                    segment_len = 6'd14;
                end else begin
                    segment = {CR, LF, "YOU WIN!", CR, LF};
                    segment_len = 6'd12;
                end
            end
            NEW_RECORD: begin
                segment = {"NEW HIGH SCORE!", CR, LF};
                segment_len = 6'd17;
            end
            PROMPT: begin
                if (won_snapshot || lost_snapshot) begin
                    segment = {"Press BTNU to restart.", CR, LF};
                    segment_len = 6'd24;
                end else begin
                    segment = {CR, LF, "Enter coordinates (RRCC): ", CR, LF};
                    segment_len = 6'd30;
                end
            end
            ERROR_MAP: begin
                segment = {CR, LF, "Invalid map size.", CR, LF};
                segment_len = 6'd21;
            end
            default: begin
                segment = 384'd0;
                segment_len = 6'd1;
            end
        endcase
    end

    always @(*) begin
        tx_data = 8'h20;
        if (byte_index < segment_len)
            tx_data = segment[(segment_len - 1 - byte_index)*8 +: 8];
    end

    // Advance only after the current UART byte has completed.
    always @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            phase <= HEADER;
            byte_index <= 0;
            display_done <= 0;
            display_row <= 0;
            display_col <= 0;
            size_snapshot <= 0;
            mines_snapshot <= 0;
            mode_snapshot <= 0;
            won_snapshot <= 0;
            lost_snapshot <= 0;
            valid_snapshot <= 0;
            new_snapshot <= 0;
            time_snapshot <= 0;
            score_snapshot <= 0;
            best_score_snapshot <= 0;
            best_time_snapshot <= 0;
        end else begin
            display_done <= 0;
            case (state)
                IDLE: begin
                    if (display_start) begin
                        size_snapshot <= map_size;
                        mines_snapshot <= mine_count;
                        mode_snapshot <= selected_mode;
                        won_snapshot <= game_won;
                        lost_snapshot <= game_lost;
                        valid_snapshot <= record_valid;
                        new_snapshot <= new_record;
                        time_snapshot <= elapsed_time;
                        score_snapshot <= score;
                        best_score_snapshot <= best_score;
                        best_time_snapshot <= best_time;
                        display_row <= 0;
                        display_col <= 0;
                        byte_index <= 0;
                        if (map_size == 6 || map_size == 8 ||
                            map_size == 10 || map_size == 12)
                            phase <= HEADER;
                        else
                            phase <= ERROR_MAP;
                        state <= SEND;
                    end
                end
                SEND: begin
                    if (!tx_busy)
                        state <= WAIT_TX;
                end
                WAIT_TX: begin
                    if (tx_done) begin
                        state <= SEND;
                        if (byte_index + 1 < segment_len) begin
                            byte_index <= byte_index + 1'b1;
                        end else begin
                            byte_index <= 0;
                            case (phase)
                                HEADER:     phase <= MAP_INFO;
                                MAP_INFO:   phase <= MINES;
                                MINES:      phase <= MODE;
                                MODE:       phase <= TIME_INFO;
                                TIME_INFO:  phase <= SCORE_INFO;
                                SCORE_INFO: phase <= BEST_SCORE;
                                BEST_SCORE: phase <= BEST_TIME;
                                BEST_TIME:  phase <= COL_PREFIX;
                                COL_PREFIX: phase <= COL_LABEL;
                                COL_LABEL: begin
                                    if (display_col == size_snapshot - 1'b1) begin
                                        display_col <= 0;
                                        phase <= COL_END;
                                    end else
                                        display_col <= display_col + 1'b1;
                                end
                                COL_END: phase <= ROW_PREFIX;
                                ROW_PREFIX: phase <= CELL;
                                CELL: begin
                                    if (display_col == size_snapshot - 1'b1) begin
                                        display_col <= 0;
                                        phase <= ROW_END;
                                    end else
                                        display_col <= display_col + 1'b1;
                                end
                                ROW_END: begin
                                    if (display_row == size_snapshot - 1'b1) begin
                                        if (won_snapshot || lost_snapshot)
                                            phase <= RESULT;
                                        else
                                            phase <= PROMPT;
                                    end else begin
                                        display_row <= display_row + 1'b1;
                                        phase <= ROW_PREFIX;
                                    end
                                end
                                RESULT: begin
                                    if (won_snapshot && !lost_snapshot && new_snapshot)
                                        phase <= NEW_RECORD;
                                    else
                                        phase <= PROMPT;
                                end
                                NEW_RECORD: phase <= PROMPT;
                                PROMPT, ERROR_MAP: begin
                                    display_done <= 1;
                                    state <= IDLE;
                                end
                                default: state <= IDLE;
                            endcase
                        end
                    end
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule
