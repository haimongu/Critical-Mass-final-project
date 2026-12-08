`timescale 1ns/1ps

module board_memory (
    input  wire         clk,
    input  wire         reset,
    input  wire         init_en,
    input  wire [3:0]   init_size,
    input  wire [143:0] init_mines,

    input  wire         write_en,
    input  wire         mode,
    input  wire [3:0]   write_row,
    input  wire [3:0]   write_col,

    input  wire [3:0]   game_row,
    input  wire [3:0]   game_col,
    output wire         game_valid,
    output wire         game_mine,
    output wire [1:0]   game_type,
    output wire         game_revealed,
    output wire         game_flagged,
    output wire [3:0]   game_count,

    input  wire [3:0]   display_row,
    input  wire [3:0]   display_col,
    output wire         display_valid,
    output wire         display_mine,
    output wire [1:0]   display_type,
    output wire         display_revealed,
    output wire         display_flagged,
    output wire [3:0]   display_count,

    output reg  [143:0] mine_map,
    output reg  [143:0] reveal_mask,
    output reg  [143:0] flag_mask,
    output wire [143:0] valid_mask,
    output reg  [3:0]   map_size,
    output reg          board_ready
);
    localparam [1:0] EMPTY = 2'b00, NUMBER = 2'b01,
                     MINE = 2'b10, INVALID = 2'b11;
    reg [1:0] cell_type_map [0:143];
    reg initializing;
    reg [3:0] init_row, init_col;
    integer i;

    wire [7:0] init_addr    = init_row * 8'd12 + init_col;
    wire [7:0] write_addr   = write_row * 8'd12 + write_col;
    wire [7:0] game_addr    = game_row * 8'd12 + game_col;
    wire [7:0] display_addr = display_row * 8'd12 + display_col;

    wire size_ok = (init_size == 4'd6 || init_size == 4'd8 ||
                    init_size == 4'd10 || init_size == 4'd12);
    wire init_cell_valid = (init_row < map_size && init_col < map_size);

    wire [3:0] count_row = initializing ? init_row : game_row;
    wire [3:0] count_col = initializing ? init_col : game_col;
    wire [3:0] shared_count, raw_display_count;

    neighbor_count count_game_or_init (
        .mine_map(mine_map), .map_size(map_size),
        .row(count_row), .col(count_col), .count(shared_count)
    );
    neighbor_count count_display (
        .mine_map(mine_map), .map_size(map_size),
        .row(display_row), .col(display_col), .count(raw_display_count)
    );

    genvar a;
    generate
        for (a = 0; a < 144; a = a + 1) begin : valid_bits
            localparam [3:0] R = a / 12;
            localparam [3:0] C = a % 12;
            assign valid_mask[a] = board_ready && R < map_size && C < map_size;
        end
    endgenerate

    assign game_valid = board_ready && game_row < map_size && game_col < map_size;
    assign display_valid = board_ready && display_row < map_size && display_col < map_size;
    assign game_mine     = game_valid ? mine_map[game_addr] : 1'b0;
    assign game_type     = game_valid ? cell_type_map[game_addr] : INVALID;
    assign game_revealed = game_valid ? reveal_mask[game_addr] : 1'b0;
    assign game_flagged  = game_valid ? flag_mask[game_addr] : 1'b0;
    assign game_count    = game_valid ? shared_count : 4'd0;
    assign display_mine     = display_valid ? mine_map[display_addr] : 1'b0;
    assign display_type     = display_valid ? cell_type_map[display_addr] : INVALID;
    assign display_revealed = display_valid ? reveal_mask[display_addr] : 1'b0;
    assign display_flagged  = display_valid ? flag_mask[display_addr] : 1'b0;
    assign display_count    = display_valid ? raw_display_count : 4'd0;

    always @(posedge clk) begin
        if (reset) begin
            mine_map <= 144'd0;
            reveal_mask <= 144'd0;
            flag_mask <= 144'd0;
            map_size <= 4'd0;
            board_ready <= 1'b0;
            initializing <= 1'b0;
            init_row <= 4'd0;
            init_col <= 4'd0;
            for (i = 0; i < 144; i = i + 1)
                cell_type_map[i] <= INVALID;
        end else if (init_en) begin
          
            mine_map <= size_ok ? init_mines : 144'd0;
            map_size <= size_ok ? init_size : 4'd0;
            reveal_mask <= 144'd0;
            flag_mask <= 144'd0;
            board_ready <= 1'b0;
            initializing <= size_ok;
            init_row <= 4'd0;
            init_col <= 4'd0;
        end else if (initializing) begin
          
            if (!init_cell_valid)
                cell_type_map[init_addr] <= INVALID;
            else if (mine_map[init_addr])
                cell_type_map[init_addr] <= MINE;
            else if (shared_count == 4'd0)
                cell_type_map[init_addr] <= EMPTY;
            else
                cell_type_map[init_addr] <= NUMBER;

            if (init_col == 4'd11) begin
                init_col <= 4'd0;
                if (init_row == 4'd11) begin
                    initializing <= 1'b0;
                    board_ready <= 1'b1;
                end else begin
                    init_row <= init_row + 4'd1;
                end
            end else begin
                init_col <= init_col + 4'd1;
            end
        end else if (board_ready && write_en &&
                     write_row < map_size && write_col < map_size) begin
            if (mode == 1'b0) begin
                if (!flag_mask[write_addr])
                    reveal_mask[write_addr] <= 1'b1;
            end else begin
                if (!reveal_mask[write_addr])
                    flag_mask[write_addr] <= ~flag_mask[write_addr];
            end
        end
    end
endmodule
