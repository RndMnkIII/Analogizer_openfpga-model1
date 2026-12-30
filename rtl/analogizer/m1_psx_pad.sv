// SPDX-License-Identifier: GPL-3.0-or-later
// Two PlayStation pads on the Analogizer SNAC port, with the framework's reader (analogizer_psx,
// dualshock_controller). Pins as in the framework: clock = pin30, command = pin31,
// attention = bank1[6] (P1) and bank1[7] (P2), data = bank0[7].
// Keys are in the Pocket's cont_key order, sticks in cont_joy order. Pedals (player 1):
// R2 / L2 go to the end, the right stick up / down accelerates / brakes as far as it is pushed.
`default_nettype none
module m1_psx_pad #(
    parameter int unsigned CLK_HZ = 74_250_000,
    parameter int unsigned PSX_HZ = 125_000
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        dat,
    output wire        sck,
    output wire        cmd,
    output wire        att1,
    output wire        att2,
    output wire [15:0] p1_key,
    output wire [15:0] p2_key,
    output wire [15:0] p1_stick,      // {y, x}
    output wire [15:0] p2_stick,
    output reg  [15:0] p1_trig        // {right (accelerator), left (brake)}
);
    localparam [31:0] STEP = 32'(((64'd1 << 32) * 64'(2 * PSX_HZ)) / 64'(CLK_HZ));

    wire stb;
    clock_divider_fract div (.i_clk(clk), .i_rst(~rst_n), .i_step(STEP), .o_stb(stb));

    reg [1:0] dat_s = 2'b11;
    always @(posedge clk) dat_s <= {dat_s[0], dat};

    wire [15:0] k1, k2;
    wire [31:0] j1, j2;
    analogizer_psx #(.MASTER_CLK_FREQ(CLK_HZ)) psx (
        .i_clk(clk), .i_rst(~rst_n), .i_ena(1'b1), .i_stb(stb), .o_gun_seen(),
        .key1(k1), .joy1(j1), .key2(k2), .joy2(j2),
        .i_VIB_SW1(2'd0), .i_VIB_DAT1(8'd0), .i_VIB_SW2(2'd0), .i_VIB_DAT2(8'd0),
        .PSX_CLK(sck), .PSX_DAT(dat_s[1]), .PSX_CMD(cmd),
        .PSX_ATT1(att1), .PSX_ATT2(att2), .PSX_ACK(1'b1), .DBG_TX());

    // the reader's registers are not valid before each pad has been read once
    reg seen1 = 1'b0, seen2 = 1'b0, att1_q = 1'b1, att2_q = 1'b1;
    always @(posedge clk) begin
        att1_q <= att1; att2_q <= att2;
        if (!rst_n) begin seen1 <= 1'b0; seen2 <= 1'b0; end
        else begin
            if (att1 && !att1_q) seen1 <= 1'b1;
            if (att2 && !att2_q) seen2 <= 1'b1;
        end
    end
    reg ok1 = 1'b0, ok2 = 1'b0;        // one clock later: the reader has stored its data
    always @(posedge clk) begin ok1 <= seen1; ok2 <= seen2; end

    assign p1_key   = ok1 ? k1 : 16'h0000;
    assign p2_key   = ok2 ? k2 : 16'h0000;
    assign p1_stick = ok1 ? j1[15:0] : 16'h8080;
    assign p2_stick = ok2 ? j2[15:0] : 16'h8080;

    wire [7:0] ry = ok1 ? j1[31:24] : 8'h80;            // 0 up, 255 down
    wire [8:0] up = 9'h080 - {1'b0, ry}, dn = {1'b0, ry} - 9'h080;
    wire [7:0] gas   = ry < 8'h70 ? (up >= 9'h080 ? 8'hff : {up[6:0], 1'b0}) : 8'h00;
    wire [7:0] brake = ry > 8'h90 ? {dn[6:0], 1'b0} : 8'h00;
    always @(posedge clk)
        p1_trig <= {p1_key[11] ? 8'hff : gas, p1_key[10] ? 8'hff : brake};
endmodule

// The pad together with the Pocket's / Dock's own controls, as one docked controller.
// The pad's left stick wins while it is out of the middle; a pad at rest changes nothing.
module m1_psx_merge (
    input  wire [15:0] key,           // PSX pad
    input  wire [15:0] stick,
    input  wire [15:0] trig,
    input  wire [31:0] cont_key,      // Pocket / Dock
    input  wire [31:0] cont_joy,
    input  wire [15:0] cont_trig,
    output wire [31:0] o_key,
    output wire [31:0] o_joy,
    output wire [15:0] o_trig
);
    wire dock = cont_key[31:28] == 4'h3;
    wire moved = !(stick[7:0] > 8'h70 && stick[7:0] < 8'h90) || !(stick[15:8] > 8'h70 && stick[15:8] < 8'h90);
    wire pad = moved || trig != 16'h0000;
    wire [7:0] dl = dock ? cont_trig[7:0] : 8'h00, dr = dock ? cont_trig[15:8] : 8'h00;

    assign o_key  = {(pad || dock) ? 4'h3 : cont_key[31:28], cont_key[27:16], cont_key[15:0] | key};
    assign o_joy  = {cont_joy[31:16], moved ? stick : dock ? cont_joy[15:0] : 16'h8080};
    assign o_trig = {trig[15:8] > dr ? trig[15:8] : dr, trig[7:0] > dl ? trig[7:0] : dl};
endmodule
`default_nettype wire
