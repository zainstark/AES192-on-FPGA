module aes192_core (
    input  wire         clk,
    input  wire         rst_n,

    // Key interface
    input  wire         key_load,     // pulse 1 cycle to load key (starts expansion)
    input  wire [191:0] key,

    // Block interface
    input  wire         start,        // pulse 1 cycle when ready=1
    input  wire         decrypt,      // 0 = encrypt, 1 = decrypt (sampled at start)
    input  wire [127:0] din,
    output reg  [127:0] dout,
    output reg          valid,        // 1-cycle pulse when dout is ready
    output wire         ready         // key schedule done and core idle
);
    localparam IDLE = 1'b0, RUN = 1'b1;

    reg          fsm;
    reg          dec_r;               // latched mode
    reg  [127:0] st;                  // state register
    reg  [3:0]   rnd;                 // round whose key is used this cycle

    // ---------------- Key schedule ----------------
    wire         key_done;
    wire [127:0] rk;
    wire [3:0]   rnd_sel = (fsm == IDLE) ? (decrypt ? 4'd12 : 4'd0) : rnd;

    key_expansion ke (
        .clk       (clk),
        .rst_n     (rst_n),
        .start     (key_load),
        .key       (key),
        .done      (key_done),
        .round_sel (rnd_sel),
        .round_key (rk)
    );

    // ---------------- Encrypt datapath ----------------
    wire [127:0] e_sr, e_sb, e_mc;
    ShiftRows  u_esr (.state_in(st),   .state_out(e_sr));
    SubBytes   u_esb (.in(e_sr), .sub_out(e_sb));
    MixColumns u_emc (.state_in(e_sb), .state_out(e_mc));

    wire [127:0] e_round = e_mc ^ rk;     // rounds 1..11
    wire [127:0] e_final = e_sb ^ rk;     // round 12 (no MixColumns)

    // ---------------- Decrypt datapath ----------------
    wire [127:0] d_isr, d_isb, d_imc;
    InvShiftRows  u_dsr (.state_in(st),    .state_out(d_isr));
    InvSubBytes   u_dsb (.in(d_isr), .isub_out(d_isb));

    wire [127:0] d_mid = d_isb ^ rk;      // AddRoundKey before InvMixColumns
    InvMixColumns u_dmc (.state_in(d_mid), .state_out(d_imc));

    wire [127:0] d_round = d_imc;         // rounds 11..1
    wire [127:0] d_final = d_mid;         // round 0 (no InvMixColumns)

    // ---------------- Control ----------------
    assign ready = (fsm == IDLE) && key_done;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fsm   <= IDLE;
            valid <= 1'b0;
            dec_r <= 1'b0;
            rnd   <= 4'd0;
            st    <= 128'h0;
            dout  <= 128'h0;
        end else begin
            valid <= 1'b0;

            case (fsm)
                IDLE: begin
                    if (start && ready) begin
                        dec_r <= decrypt;
                        st    <= din ^ rk;                    // initial AddRoundKey
                        rnd   <= decrypt ? 4'd11 : 4'd1;      // next round to run
                        fsm   <= RUN;
                    end
                end

                RUN: begin
                    if (!dec_r) begin
                        if (rnd == 4'd12) begin
                            dout  <= e_final;
                            valid <= 1'b1;
                            fsm   <= IDLE;
                        end else begin
                            st  <= e_round;
                            rnd <= rnd + 4'd1;
                        end
                    end else begin
                        if (rnd == 4'd0) begin
                            dout  <= d_final;
                            valid <= 1'b1;
                            fsm   <= IDLE;
                        end else begin
                            st  <= d_round;
                            rnd <= rnd - 4'd1;
                        end
                    end
                end
            endcase
        end
    end
endmodule