module InvMixColumns (
    input  wire [127:0] state_in,
    output wire [127:0] state_out
);
    function [7:0] xtime(input [7:0] b);
        xtime = {b[6:0], 1'b0} ^ (8'h1b & {8{b[7]}});
    endfunction

    // x9 = 8+1, x11 = 8+2+1, x13 = 8+4+1, x14 = 8+4+2
    function [7:0] mul9 (input [7:0] b);
        mul9  = xtime(xtime(xtime(b))) ^ b;
    endfunction
    function [7:0] mul11(input [7:0] b);
        mul11 = xtime(xtime(xtime(b))) ^ xtime(b) ^ b;
    endfunction
    function [7:0] mul13(input [7:0] b);
        mul13 = xtime(xtime(xtime(b))) ^ xtime(xtime(b)) ^ b;
    endfunction
    function [7:0] mul14(input [7:0] b);
        mul14 = xtime(xtime(xtime(b))) ^ xtime(xtime(b)) ^ xtime(b);
    endfunction

    function [31:0] inv_mix_col(input [31:0] c);
        reg [7:0] a0, a1, a2, a3;
        begin
            {a0, a1, a2, a3} = c;
            inv_mix_col = {mul14(a0) ^ mul11(a1) ^ mul13(a2) ^ mul9(a3),
                           mul9(a0)  ^ mul14(a1) ^ mul11(a2) ^ mul13(a3),
                           mul13(a0) ^ mul9(a1)  ^ mul14(a2) ^ mul11(a3),
                           mul11(a0) ^ mul13(a1) ^ mul9(a2)  ^ mul14(a3)};
        end
    endfunction

    genvar c;
    generate
        for (c = 0; c < 4; c = c + 1) begin : gen_col
            assign state_out[127 - 32*c -: 32] = inv_mix_col(state_in[127 - 32*c -: 32]);
        end
    endgenerate
endmodule