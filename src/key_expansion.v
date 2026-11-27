module key_expansion (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start,        // pulse high for 1 cycle to load key and begin
    input  wire [191:0] key,
    output reg          done,         // high when all round keys are valid
    input  wire [3:0]   round_sel,    // 0..12
    output wire [127:0] round_key
);
    reg [31:0] w [0:51];
    reg [5:0]  i;                     // index of the word being generated (6..51)
    reg [2:0]  j;                     // i mod 6
    reg [7:0]  rcon;
    reg        busy;

    function [7:0] xtime(input [7:0] b);
        xtime = {b[6:0], 1'b0} ^ (8'h1b & {8{b[7]}});
    endfunction

    // ---- Combinational word generation ----
    wire [31:0] prev = w[i - 6'd1];
    wire [31:0] back = w[i - 6'd6];
    wire [31:0] rot  = {prev[23:0], prev[31:24]};   // RotWord
    wire [31:0] sub;                                // SubWord

    sbox sb0 (.in(rot[31:24]), .sbox_out(sub[31:24]));
    sbox sb1 (.in(rot[23:16]), .sbox_out(sub[23:16]));
    sbox sb2 (.in(rot[15:8]),  .sbox_out(sub[15:8]));
    sbox sb3 (.in(rot[7:0]),   .sbox_out(sub[7:0]));

    // Every 6th word gets RotWord + SubWord + Rcon; others use prev unchanged
    wire [31:0] temp  = (j == 3'd0) ? (sub ^ {rcon, 24'h000000}) : prev;
    wire [31:0] w_new = back ^ temp;

    // ---- Sequencing ----
    integer k;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy <= 1'b0;
            done <= 1'b0;
            i    <= 6'd6;
            j    <= 3'd0;
            rcon <= 8'h01;
        end else if (start) begin
            for (k = 0; k < 6; k = k + 1)
                w[k] <= key[191 - 32*k -: 32];
            i    <= 6'd6;
            j    <= 3'd0;
            rcon <= 8'h01;
            busy <= 1'b1;
            done <= 1'b0;
        end else if (busy) begin
            w[i] <= w_new;
            if (j == 3'd0) rcon <= xtime(rcon);
            j <= (j == 3'd5) ? 3'd0 : j + 3'd1;
            i <= i + 6'd1;
            if (i == 6'd51) begin
                busy <= 1'b0;
                done <= 1'b1;
            end
        end
    end

    // ---- Round key read (combinational) ----
    assign round_key = {w[4*round_sel],     w[4*round_sel + 1],
                        w[4*round_sel + 2], w[4*round_sel + 3]};
endmodule