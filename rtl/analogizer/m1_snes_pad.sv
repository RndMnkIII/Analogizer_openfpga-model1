// SPDX-License-Identifier: GPL-3.0-or-later
// Two SNES pads on the Analogizer SNAC port. Pins as in the Analogizer framework:
// latch = bank1[7], clock = bank1[6] (P1) and pin30 (P2), data = bank0[4] (P1), bank0[5] (P2).
// Keys come out in the Pocket's cont_key order. A read is taken only if the four ID bits
// (13th to 16th) are high, so a data line stuck low presses nothing.
`default_nettype none
module m1_snes_pad #(
    parameter int HALF = 446          // half a clock period, 6 us at 74.25 MHz
) (
    input  wire        clk,
    input  wire        rst_n,
    output reg         lat,
    output reg         sclk,
    input  wire        d1,
    input  wire        d2,
    output reg  [15:0] p1_key,
    output reg  [15:0] p2_key
);
    // one step each HALF clocks: 0-1 latch high, 2 latch low, then 16 bits of two steps
    // (odd step: clock low, data taken; even step: clock high, the pad shifts), then a pause
    reg [$clog2(HALF)-1:0] cnt;
    reg [7:0]  step;                  // 256 steps = 1.5 ms per read
    reg [1:0]  s1, s2;
    reg [15:0] sh1, sh2;              // line levels, first bit ends in [0]

    // B Y Select Start Up Down Left Right A X L R, pressed = low
    function automatic [15:0] keys(input [15:0] s);
        keys = &s[15:12] ? {~s[3], ~s[2], 4'h0, ~s[11], ~s[10],
                            ~s[1], ~s[9], ~s[0], ~s[8],
                            ~s[7], ~s[6], ~s[5], ~s[4]} : 16'h0000;
    endfunction

    wire tick = cnt == HALF - 1;

    always @(posedge clk) begin
        s1 <= {s1[0], d1};
        s2 <= {s2[0], d2};
        if (!rst_n) begin
            cnt <= '0; step <= '0; lat <= 1'b0; sclk <= 1'b1;
            p1_key <= '0; p2_key <= '0;
        end else begin
            cnt <= tick ? '0 : cnt + 1'd1;
            if (tick) begin
                step <= step + 1'd1;
                if (step == 8'd0) lat <= 1'b1;
                if (step == 8'd2) lat <= 1'b0;
                if (step >= 8'd3 && step <= 8'd34) begin
                    if (step[0]) begin
                        sclk <= 1'b0;
                        sh1  <= {s1[1], sh1[15:1]};
                        sh2  <= {s2[1], sh2[15:1]};
                    end else
                        sclk <= 1'b1;
                end
                if (step == 8'd35) begin
                    p1_key <= keys(sh1);
                    p2_key <= keys(sh2);
                end
            end
        end
    end
endmodule
`default_nettype wire
