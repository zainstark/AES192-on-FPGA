module SubBytes (
    input [127:0] in,
    output  [127:0] sub_out
);
    genvar i;
    generate
        for (i = 0; i < 16; i = i + 1) begin : gen_sbox
            sbox u_sbox (
                .in       (in[8*i +: 8]),
                .sbox_out (sub_out[8*i +: 8])
            );
        end
    endgenerate
endmodule