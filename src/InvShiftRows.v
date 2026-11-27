module InvShiftRows (
    input  wire [127:0] state_in,
    output wire [127:0] state_out
);
    genvar c, r;
    generate
        for (c = 0; c < 4; c = c + 1) begin : gen_col
            for (r = 0; r < 4; r = r + 1) begin : gen_row
                // out[r][c] = in[r][(c - r) mod 4]
                assign state_out[127 - 8*(4*c + r) -: 8] =
                       state_in [127 - 8*(4*((c + 4 - r) % 4) + r) -: 8];
            end
        end
    endgenerate
endmodule