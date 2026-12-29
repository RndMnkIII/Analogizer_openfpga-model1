// SPDX-License-Identifier: GPL-3.0-or-later
// Self-checking bench of m1_snes_pad with two behavioural pads (4021 shift registers).
`timescale 1ns/1ns
module tb_snes_pad;
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;
  wire lat, sclk;
  wire [15:0] k1, k2;
  logic [11:0] b1 = 0, b2 = 0;        // pressed, in the order the pad sends them
  logic [16:0] r1, r2;
  logic dead = 0;                     // data lines stuck low
  wire d1 = dead ? 1'b0 : r1[0], d2 = dead ? 1'b0 : r2[0];
  m1_snes_pad #(.HALF(8)) dut (.clk, .rst_n, .lat, .sclk, .d1, .d2, .p1_key(k1), .p2_key(k2));
  always @(posedge lat or posedge sclk)
    if (lat) begin r1 <= {1'b0, 4'hF, ~b1}; r2 <= {1'b0, 4'hF, ~b2}; end
    else     begin r1 <= r1 >> 1;          r2 <= r2 >> 1; end

  // Pocket bit of each button the pad sends: B Y Sel Start U D L R A X L R
  const int map[12] = '{5, 7, 14, 15, 0, 1, 2, 3, 4, 6, 8, 9};
  function automatic [15:0] expected(input [11:0] b);
    expected = 0;
    for (int i = 0; i < 12; i++) expected[map[i]] = b[i];
  endfunction

  int errors = 0, n = 0;
  task automatic check(input [15:0] e1, input [15:0] e2);
    repeat (2 * 256 * 8) @(posedge clk);
    n++;
    if (k1 !== e1 || k2 !== e2) begin
      errors++;
      $display("MISMATCH p1 %h/%h p2 %h/%h", k1, e1, k2, e2);
    end
  endtask

  initial begin
    repeat (4) @(posedge clk);
    rst_n = 1;
    for (int i = 0; i < 12; i++) begin
      b1 = 12'(1 << i); b2 = 12'(1 << (11 - i));
      check(expected(b1), expected(b2));
    end
    repeat (40) begin
      b1 = 12'($urandom); b2 = 12'($urandom);
      check(expected(b1), expected(b2));
    end
    dead = 1;
    check(0, 0);
    $display("%s: %0d reads, %0d errors", errors ? "FAIL" : "PASS", n, errors);
    $finish;
  end
endmodule
