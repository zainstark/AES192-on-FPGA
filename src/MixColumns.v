module MixColumns (
    input  wire [127:0] state_in,
    output wire [127:0] state_out
);
    function [7:0] xtime(input [7:0] b);
        xtime = {b[6:0], 1'b0} ^ (8'h1b & {8{b[7]}});
    endfunction

    function [7:0] mul3(input [7:0] b);
        mul3 = xtime(b) ^ b;
    endfunction

    function [31:0] mix_col(input [31:0] c);
        reg [7:0] a0, a1, a2, a3;
        begin
            {a0, a1, a2, a3} = c;
            mix_col = {xtime(a0) ^ mul3(a1)  ^ a2        ^ a3,
                       a0        ^ xtime(a1) ^ mul3(a2)  ^ a3,
                       a0        ^ a1        ^ xtime(a2) ^ mul3(a3),
                       mul3(a0)  ^ a1        ^ a2        ^ xtime(a3)};
        end
    endfunction

    genvar c;
    generate
        for (c = 0; c < 4; c = c + 1) begin : gen_col
            assign state_out[127 - 32*c -: 32] = mix_col(state_in[127 - 32*c -: 32]);
        end
    endgenerate
endmodule