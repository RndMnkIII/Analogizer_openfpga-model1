// SPDX-License-Identifier: GPL-3.0-or-later
//
// Analogizer output for openfpga-model1: RGBS, 15 kHz interlaced (test build).
// Fixed output: no analogizer.bin, no SNAC yet.
//
//   RING = 16  262/263 lines a field, 15.12 kHz   (16 M10K)
//   RING = 24  268/269 lines a field, 15.46 kHz
//   RING = 32  273/274 lines a field, 15.75 kHz   (32 M10K)
`default_nettype none

module m1_analogizer #(parameter int unsigned RING = 16) (
    input  wire        clk,            // 74.25 MHz
    input  wire        rst_n,

    input  wire        ce_pix,         // the core's native dot (496 x 384)
    input  wire        de,
    input  wire        vblank,
    input  wire [23:0] rgb,

    output wire [7:0]  bank1,
    output wire [7:0]  bank2,
    output wire [7:0]  bank3
);
    // Output dot enable: (2*N0-1) lines x 656 dots per two native frames (2 x 1,289,280 clocks)
    localparam bit NL = RING < 24;
    localparam bit ML = RING >= 24 && RING < 32;
    localparam [18:0] NUM = NL ? 19'd21525 : ML ? 19'd22017 : 19'd22427;
    localparam [18:0] DEN = 19'd161160;

    reg [18:0] acc = 19'd0;
    reg        ce_out = 1'b0;
    always @(posedge clk) begin
        if (acc + NUM >= DEN) begin acc <= acc + NUM - DEN; ce_out <= 1'b1; end
        else                  begin acc <= acc + NUM;       ce_out <= 1'b0; end
    end

    wire        hs, vs, ode;
    wire [23:0] orgb;
    m1_scan15_pocket #(.RING(RING)) scan (
        .clk(clk), .rst_n(rst_n), .en(1'b1), .img_tag(4'd0), .pair_en(1'b0),
        .ce_in(ce_pix), .de_in(de), .vb_in(vblank), .rgb_in(rgb),
        .ce_out(ce_out), .nl(NL), .ml(ML),
        .o_hs(hs), .o_vs(vs), .o_de(ode), .o_field(), .o_rgb(orgb));

    // DAC clock: low when the data changes, rising 3 clocks later (a dot lasts 7 or 8 clocks)
    reg [2:0] ph = 3'd0;
    reg       dac_clk = 1'b0;
    reg [5:0] r = 6'd0, g = 6'd0, b = 6'd0;
    reg       cs = 1'b1, blank_n = 1'b0;
    always @(posedge clk) begin
        if (ce_out) begin
            ph <= 3'd0; dac_clk <= 1'b0;
            r <= orgb[23:18]; g <= orgb[15:10]; b <= orgb[7:2];
            cs <= ~(hs ^ vs); blank_n <= ode;
        end else if (ph != 3'd7) begin
            ph <= ph + 3'd1;
            if (ph == 3'd2) dac_clk <= 1'b1;
        end
    end

    assign bank3 = {r, cs, 1'b1};                  // R, composite sync, -
    assign bank2 = {b[0], blank_n, g};
    assign bank1 = {2'b00, dac_clk, b[5:1]};       // [7:6] SNAC outputs, idle
endmodule
`default_nettype wire
