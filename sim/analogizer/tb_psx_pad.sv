// SPDX-License-Identifier: GPL-3.0-or-later
// Self-checking bench of m1_psx_pad and m1_psx_merge with two behavioural DualShock pads.
`timescale 1ns/1ns
module tb_psx_pad;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  wire sck, cmd, att1, att2;
  wire [15:0] k1, k2, s1, s2, t1;
  // per pad: id, button bytes (pressed = 0), sticks rx ry lx ly
  logic [7:0] id1 = 8'h73, id2 = 8'h73, b1a = 8'hff, b1b = 8'hff, b2a = 8'hff, b2b = 8'hff;
  logic [7:0] rx = 8'h80, ry = 8'h80, lx = 8'h80, ly = 8'h80, lx2 = 8'h80, ly2 = 8'h80;
  logic plugged = 1;
  logic bit_out = 1;
  int n = 0;
  wire dat = (plugged && (!att1 || !att2)) ? bit_out : 1'b1;
  m1_psx_pad #(.CLK_HZ(2000), .PSX_HZ(125)) dut (.clk, .rst_n, .dat, .sck, .cmd, .att1, .att2,
      .p1_key(k1), .p2_key(k2), .p1_stick(s1), .p2_stick(s2), .p1_trig(t1));

  // the pad: a new bit on each falling clock, least significant first
  wire idle = att1 && att2;
  always @(negedge sck or posedge idle)
    if (idle) begin n = 0; bit_out <= 1; end
    else begin
      logic [7:0] frame[9];
      if (!att1) frame = '{8'hff, id1, 8'h5a, b1a, b1b, rx, ry, lx, ly};
      else       frame = '{8'hff, id2, 8'h5a, b2a, b2b, 8'h80, 8'h80, lx2, ly2};
      bit_out <= n < 72 ? frame[n / 8][n % 8] : 1'b1;
      n++;
    end

  logic [31:0] ck = {4'h1, 28'h0}, cj = 0, ok, oj;
  logic [15:0] ct = 0, ot;
  m1_psx_merge mg (.key(k1), .stick(s1), .trig(t1), .cont_key(ck), .cont_joy(cj), .cont_trig(ct),
                   .o_key(ok), .o_joy(oj), .o_trig(ot));

  int errors = 0, checks = 0;
  task automatic eq(input string what, input [31:0] got, input [31:0] exp);
    checks++;
    if (got !== exp) begin errors++; $display("MISMATCH %s %h, expected %h", what, got, exp); end
  endtask
  task automatic settle; repeat (3 * 2048 * 8) @(posedge clk); endtask

  initial begin
    repeat (4) @(posedge clk);
    rst_n = 1;
    repeat (4) @(posedge clk);
    eq("stick before first read", s1, 16'h8080);
    settle();
    eq("rest keys", k1, 0); eq("rest stick", s1, 16'h8080); eq("rest trig", t1, 0);
    eq("rest type", ok[31:28], 1);
    // first button byte: Sel L3 R3 Start Up Right Down Left; second: L2 R2 L1 R1 Tri O X Sq
    begin
      const int map1[8] = '{14, 12, 13, 15, 0, 3, 1, 2};
      const int map2[8] = '{10, 11, 8, 9, 6, 4, 5, 7};
      for (int i = 0; i < 8; i++) begin
        b1a = ~8'(1 << i); b1b = 8'hff; b2a = 8'hff; b2b = ~8'(1 << i);
        settle();
        eq("p1 key", k1, 16'd1 << map1[i]); eq("p2 key", k2, 16'd1 << map2[i]);
        b1a = 8'hff; b1b = ~8'(1 << i);
        settle();
        eq("p1 key b", k1, 16'd1 << map2[i]);
      end
    end
    b1b = 8'hff; b2b = 8'hff;
    lx = 8'h00; ly = 8'h80; lx2 = 8'hff; ly2 = 8'h10; settle();
    eq("p1 stick left", s1, 16'h8000); eq("p2 stick", s2, 16'h10ff);
    eq("merged type", ok[31:28], 3); eq("merged joy", oj[15:0], 16'h8000);
    lx = 8'hc3; settle(); eq("p1 stick value", s1, 16'h80c3);
    lx = 8'h80; ry = 8'h00; settle(); eq("gas full", t1, 16'hff00); eq("merged trig", ot, 16'hff00);
    ry = 8'h40; settle(); eq("gas half", t1, 16'h8000);
    ry = 8'hff; settle(); eq("brake full", t1, 16'h00fe);
    ry = 8'h80; b1b = ~8'h02; settle(); eq("R2", t1, 16'hff00);
    b1b = 8'hff; settle();
    // a docked analog controller keeps working while the pad rests
    ck = {4'h3, 28'h0}; cj = 32'h80804020; ct = 16'h5060; #1;
    eq("dock joy", oj[15:0], 16'h4020); eq("dock trig", ot, 16'h5060);
    ck = {4'h1, 28'h0}; cj = 0; ct = 0;
    // a digital pad reads centred sticks
    id1 = 8'h41; lx = 8'h00; settle(); eq("digital stick", s1, 16'h8080);
    plugged = 0; settle();
    eq("unplugged keys", k1, 0); eq("unplugged stick", s1, 16'h8080); eq("unplugged trig", t1, 0);
    $display("%s: %0d checks, %0d errors", errors ? "FAIL" : "PASS", checks, errors);
    $finish;
  end
endmodule
