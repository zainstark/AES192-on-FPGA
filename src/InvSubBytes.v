module InvSubBytes (
    input [127:0] in,
    output  [127:0] isub_out
);
    genvar i;
    generate
        for (i = 0; i < 16; i = i + 1) begin : gen_isbox
            isbox u_sbox (
                .in       (in[8*i +: 8]),
                .isb_out (isub_out[8*i +: 8])
            );
        end
    endgenerate
endmodule
    