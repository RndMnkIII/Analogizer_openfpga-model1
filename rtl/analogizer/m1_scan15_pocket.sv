// SPDX-License-Identifier: GPL-3.0-or-later
//
// 15 kHz interlaced scan converter, Analogue Pocket port for openfpga-model1.
// Copyright (C) 2026 alphanu1; design by retrorepair (see THIRD_PARTY_ANALOGIZER.md).
// From sega-model1-mister rtl/video/m1_scan15.sv. Changes for the Pocket (2026-12-29):
//   * ring stored as RGB666 (the Analogizer DAC is 18 bit);
//   * RING may be up to 32 lines (the Pocket raster has less vertical blank, 632 x 408);
//   * clocked at 74.25 MHz, native dot every 5 clocks.
// The comments below about ring size, D_PX and margins describe the MiSTer timing;
// the values measured for the Pocket are in docs/ANALOGIZER.md.

`timescale 1ns/1ps

module m1_scan15_pocket #(
  parameter int unsigned W     = 496,   // visible pixels per line
  parameter int unsigned HT    = 656,   // line length in output pixels
  parameter int unsigned HSS   = 520,   // hsync start
  parameter int unsigned HSE   = 584,   // hsync end (exclusive)
  parameter int unsigned VIS   = 240,   // visible lines per output field
  parameter int unsigned RING  = 16,    // ring lines, at most 16 (see above: 15 is the least 273/274 can use)
  // output pixels from the native frame's first visible pixel to the first visible output line, per line count,
  // each in the middle of its window (the bench's margins both ways): at RING 16, 273/274 works from 5430 to 6260
  parameter int unsigned DPX_I = 12750, // 273/274 (Pocket: needs RING 32)
  parameter int unsigned DPX_M = 9250,  // 268/269 (Pocket: needs RING 24)
  parameter int unsigned DPX_N = 5750,  // 262/263 (Pocket: fits RING 16)
  parameter int unsigned PAIR_N = 8     // wrong-frame image changes running before the fields are swapped (1..8)
) (
  input  logic        clk,             // the video clock (clk_mem)
  input  logic        rst_n,
  input  logic        en,              // converter selected
  input  logic  [3:0] img_tag,         // names the image on show (the renderer's show_tag); asynchronous, changes in vertical blank
  input  logic        pair_en,         // swap the fields to a 2-frame image cadence (R939); 0 keeps the pairing as it is

  // the native picture, sampled on ce_in
  input  logic        ce_in,
  input  logic        de_in,           // picture sample is inside the 496 x 384 window
  input  logic        vb_in,           // the native vertical blank
  input  logic [23:0] rgb_in,

  // the 15 kHz output
  input  logic        ce_out,
  input  logic        nl,              // 262/263 lines a field
  input  logic        ml,              // 268/269 (else 273/274)
  output logic        o_hs,
  output logic        o_vs,
  output logic        o_de,
  output logic        o_field,
  output logic [23:0] o_rgb
);

  localparam int unsigned DEPTH = RING * 512;
  localparam int unsigned SW    = $clog2(RING);   // slot bits

  // Every ring address is {slot, x}: slots are counters that wrap at RING - 1 (up1 below, reset to 0) and x is at
  // most 495, so no address passes DEPTH - 1 (at RING 16 the array is the whole 13-bit range).
  // ------------------------------------------------------------ the ring
  (* ramstyle = "M10K" *) logic [17:0] ram [0:DEPTH-1];
  logic        we_w;
  logic [SW+8:0] wa_w;
  logic [17:0] wd_w;
  always_ff @(posedge clk) if (we_w) ram[wa_w] <= wd_w;

  wire  [SW+8:0] ra;
  logic [17:0] rd;
  always_ff @(posedge clk) rd <= ram[ra];

  function automatic logic [SW-1:0] up1(input logic [SW-1:0] a);
    return (a == SW'(RING - 1)) ? '0 : a + 1'b1;
  endfunction

  // ------------------------------------------------------------ source side
  logic        vb_d, de_d;
  logic [8:0]  wx;
  logic [SW-1:0] wslot;                  // ring slot of the line being written
  logic        par;                    // 1: the next native frame is an even one (E), 0: odd (O); never re-phased (R939)
  logic        fs_even;                // an even native frame has just started: the output is re-aligned to it

  // PAIRING (retrorepair; R939). Two output fields are two native frames, an even and an odd one (E, O). A game that shows
  // a new image every second frame (Virtua Cop, Desert Tank: 28.8 Hz) has every output frame made of two DIFFERENT images
  // if its images change on the frame that field 1 shows, and everything that moves is combed by a deinterlacer that
  // weaves field 0 then field 1 (the HDMI scaler does). So watch the image change: if for PAIR_N changes running each
  // fell on the frame field 1 shows, swap the fields -- `s`: 0 = the E frames are field 0, 1 = the O frames are.
  //
  // retrorepair re-paired by re-aligning the output to the other native frame: the output counters reloaded, the line
  // timing moved half a line in one step (a native frame is N0 - 1/2 lines). A CRT's line oscillator loses lock at that,
  // and the top of the picture tears for a few lines (GitHub #24, a 15 kHz CRT, Virtua Cop and Desert Tank only: their
  // cadence slips a frame now and then, and every slip re-paired). Now nothing ever moves the output's lines: a swap
  // only changes which field is which, one field repeated (field 0 twice, or field 1 twice) and its vsync half a line
  // off -- the field after it is half a line shorter or longer than the 1/2-line-offset fields around it. The O field
  // then starts one line earlier (field 0, D_PX - HT/2 behind its frame) or later (field 1, D_PX + HT/2) than a fixed E
  // field (D_PX); all three are inside the ring's window at every line count (the bench measures the margins).
  //
  // The swap is made at an O frame's start (the O field has not started; its label is set at the E field's start, and
  // the vsync before the next E field is placed for the E field's new label). A change seen on an E frame waits a frame.
  // The tag changes in the vertical blank, 1.6 ms before the frame start it is compared at, so one register is
  // synchroniser enough.
  logic [3:0]  tg_s, tg_p;
  logic [2:0]  bad;                    // wrong-frame changes running
  logic        s;                      // the pairing: which native frame is field 0
  logic        flip;                   // a swap decided on an E frame, made at the next frame start (an O frame)
  always_ff @(posedge clk) tg_s <= img_tag;

  wire         fs_now  = vb_d && !vb_in;                   // the vertical blank ended on this sample
  wire         rise    = de_in && !de_d;                   // first pixel of a line
  wire [SW-1:0] ws_base = fs_now ? SW'(RING - 1) : wslot;
  wire [SW-1:0] ws_n    = rise ? up1(ws_base) : ws_base;
  wire [8:0]   wx_n    = rise ? 9'd0 : wx;
  assign we_w = ce_in && de_in;
  assign wa_w = {ws_n, wx_n};
  assign wd_w = {rgb_in[23:18], rgb_in[15:10], rgb_in[7:2]};
  // 6 -> 8 bits by repeating the top bits, for the blend
  wire [7:0] rd_r = {rd[17:12], rd[17:16]};
  wire [7:0] rd_g = {rd[11:6],  rd[11:10]};
  wire [7:0] rd_b = {rd[5:0],   rd[5:4]};

  wire         chg     = tg_s != tg_p;
  wire         good    = par ^ s;                          // this frame is field 0's: E with s = 0, O with s = 1
  wire         trip    = chg && !good && (bad == 3'(PAIR_N - 1));

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      vb_d <= 1'b1; de_d <= 1'b0; wx <= '0; wslot <= '0; par <= 1'b0; fs_even <= 1'b0; tg_p <= '0; bad <= '0;
      s <= 1'b0; flip <= 1'b0;
    end else begin
      fs_even <= 1'b0;
      if (ce_in) begin
        vb_d <= vb_in;
        de_d <= de_in;
        wslot <= ws_n;
        if (fs_now) begin
          tg_p    <= tg_s;
          par     <= ~par;
          fs_even <= par;              // par was 1: this frame is an even one
          if (chg) bad <= (good || trip) ? 3'd0 : bad + 3'd1;
          // a swap is made at an O frame's start: this one if the evidence completed on it, else the next
          if (!par && (flip || (trip && pair_en))) begin
            s    <= ~s;
            flip <= 1'b0;
          end else if (par && trip && pair_en) flip <= 1'b1;
        end
        wx <= de_in ? wx_n + 9'd1 : 9'd0;
      end
    end
  end

  // ------------------------------------------------------------ output timing
  // `field` is the label of the field being counted (0: rows 0, 2, 4.., N0 lines; 1: rows 1, 3.., N0 - 1 lines),
  // `nxt` the label of the one after it, `ise` that this one shows an E frame. Labels alternate but at a swap (R939),
  // where one repeats: E's label is s and O's ~s, each taken at the start of the field before it.
  logic [9:0] hcnt, vcnt;
  logic       field, nxt, ise, s_e;

  wire [9:0] n0  = nl ? 10'd263 : ml ? 10'd269 : 10'd274;
  wire [9:0] vt  = field ? n0 - 10'd1 : n0;
  wire [9:0] vss = nl ? 10'd247 : ml ? 10'd250 : 10'd253;   // field 0's vsync start (3 lines), before a field 1
  wire [9:0] vse = vss + 10'd3;

  // The align loads the counters the free-running output holds D_PX pixels before an E field's first line: DL lines
  // before the end of the O field (N0 - 1 lines if it is field 1, N0 if field 0), DL * HT - D_PX pixels into that line.
  localparam int unsigned DL_I = (DPX_I + HT - 1) / HT;
  localparam int unsigned DL_M = (DPX_M + HT - 1) / HT;
  localparam int unsigned DL_N = (DPX_N + HT - 1) / HT;
  wire [9:0] v_ld = nl ? 10'(262 - DL_N) : ml ? 10'(268 - DL_M) : 10'(273 - DL_I);
  wire [9:0] h_ld = nl ? 10'(DL_N * HT - DPX_N) : ml ? 10'(DL_M * HT - DPX_M) : 10'(DL_I * HT - DPX_I);

  // The vsync is placed for the field after it: 1/2 line nearer that field's first line when it is field 0. A field 1
  // (one line shorter) holds its vsync a line earlier. Alternating labels give field 0's at vss and field 1's at
  // vss - 1/2, as before; a repeated label puts it on a whole line (two 1s) or a half line (two 0s).
  wire        hs_c  = (hcnt >= 10'(HSS)) && (hcnt < 10'(HSE));
  wire [19:0] vpos  = {vcnt, hcnt};
  wire [9:0]  vs_h  = nxt ? 10'd0 : 10'(HT >> 1);
  wire        vs_c  = (vpos >= {vss - 10'(field), vs_h}) && (vpos < {vse - 10'(field), vs_h});
  wire        de_c  = (hcnt < 10'(W)) && (vcnt < 10'(VIS));

  // The line on show is frame row m = 2 * vcnt + field: source rows s = floor(4m/5) and s + 1, fraction r = 4m mod 5.
  // Only the slot of row s, p, is tracked: one line on, m grows by 2, s by 1 + c (c = the carry of r + 3 past 5), and p
  // with it. Each field starts at s = 0 (m = 0, r = 0; m = 1, r = 4). Row s + 1 is past the picture only on the last line
  // of field 1 (m = 479, s = 383); it is then row s again.
  logic [SW-1:0] p;
  logic [2:0] r_c;
  wire        lastb = (vcnt == 10'(VIS - 1)) && field;   // s = 383
  wire  [3:0] r3    = {1'b0, r_c} + 4'd3;
  wire        rc    = (r3 >= 4'd5);
  wire  [2:0] r_n   = rc ? 3'(r3 - 4'd5) : 3'(r3);
  wire  [SW-1:0] p1  = up1(p);
  wire  [SW-1:0] p_n   = rc ? up1(p1) : p1;

  wire        align = fs_even && en;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      hcnt <= '0; vcnt <= '0; field <= 1'b0; nxt <= 1'b1; ise <= 1'b1; s_e <= 1'b0; p <= '0; r_c <= '0;
    end else if (align) begin
      // in the O field: its label was taken at the last E frame's start (s_e); the E field's is s
      field <= ~s_e;
      nxt   <= s;
      ise   <= 1'b0;
      s_e   <= s;
      vcnt  <= v_ld + 10'(s_e);
      hcnt  <= h_ld;
    end else if (ce_out) begin
      if (hcnt == 10'(HT - 1)) begin
        hcnt <= '0;
        if (vcnt == vt - 10'd1) begin
          vcnt  <= '0;
          field <= nxt;
          nxt   <= ise ? s : ~s;          // after an O field comes E (label s), after an E field O (~s)
          ise   <= ~ise;
          p     <= '0;
          r_c   <= nxt ? 3'd4 : 3'd0;     // the field about to start: field 1 starts on frame row 1 (4 mod 5)
        end else begin
          vcnt <= vcnt + 10'd1;
          if (vcnt < 10'(VIS) - 10'd1) begin
            p   <= p_n;
            r_c <= r_n;
          end
        end
      end else begin
        hcnt <= hcnt + 10'd1;
      end
    end
  end

  // ------------------------------------------------------------ read, blend, output
  // After each output pixel enable the next pixel's two source words are read on consecutive cycles (enables are at
  // least 9 cycles apart), weighted and summed as they arrive: in twentieths, (20 - 4r) and 4r, plus 10 to round, then
  // x 3277 / 65536 = / 20 (exact for every value up to 20 * 255 + 10). The output register takes it at the next enable.
  logic [3:0]  ph;
  logic [12:0] acc_r, acc_g, acc_b;       // at most 20 * 255 + 10
  wire  [4:0]  w0   = 5'd20 - {r_c, 2'b00};
  wire  [4:0]  w1   = {r_c, 2'b00};
  wire  [4:0]  wcur = (ph == 4'd2) ? w0 : w1;

  (* multstyle = "dsp" *) wire [24:0] mul_r = acc_r * 12'd3277;
  (* multstyle = "dsp" *) wire [24:0] mul_g = acc_g * 12'd3277;
  (* multstyle = "dsp" *) wire [24:0] mul_b = acc_b * 12'd3277;
  wire [23:0] blend = {mul_r[23:16], mul_g[23:16], mul_b[23:16]};

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) ph <= 4'd0;
    else if (ce_out) ph <= 4'd1;
    else if (ph != 4'd0 && ph != 4'd15) ph <= ph + 4'd1;
  end

  // The ring address is not a register of its own (the M10K registers it): row s is read at the edge where ph is 1,
  // row s + 1 (row s again past the picture) where ph is 2, so the words are on rd in ph 2 and 3.
  assign ra = {(ph == 4'd2 && !lastb) ? p1 : p, hcnt[8:0]};

  // the datapath has no reset: it holds nothing that matters until the first line is read
  always_ff @(posedge clk) begin
    if (ph == 4'd2 || ph == 4'd3) begin
      acc_r <= ((ph == 4'd2) ? 13'd10 : acc_r) + 13'(rd_r * wcur);
      acc_g <= ((ph == 4'd2) ? 13'd10 : acc_g) + 13'(rd_g * wcur);
      acc_b <= ((ph == 4'd2) ? 13'd10 : acc_b) + 13'(rd_b * wcur);
    end
  end

  // Not gated with `en`: at 24 kHz Model2.sv takes the native picture, and these are not looked at.
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      o_hs <= 1'b0; o_vs <= 1'b0; o_de <= 1'b0; o_field <= 1'b0; o_rgb <= '0;
    end else if (ce_out) begin
      o_hs    <= hs_c;
      o_vs    <= vs_c;
      o_de    <= de_c;
      o_field <= field;
      o_rgb   <= de_c ? blend : 24'd0;
    end
  end

endmodule
