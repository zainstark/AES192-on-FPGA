// Independent software reference for AES primitives. `include inside a module.
function [7:0] gmul(input [7:0] a, input [7:0] b);
    reg [7:0] p, aa;
    integer i;
    begin
        p = 8'h00; aa = a;
        for (i = 0; i < 8; i = i + 1) begin
            if (b[i]) p = p ^ aa;
            aa = {aa[6:0], 1'b0} ^ (8'h1b & {8{aa[7]}});
        end
        gmul = p;
    end
endfunction

// Multiplicative inverse in GF(2^8) via a^254 (0 maps to 0)
function [7:0] ginv(input [7:0] a);
    reg [7:0] r;
    integer i;
    begin
        r = 8'h01;
        for (i = 7; i >= 0; i = i - 1) begin
            r = gmul(r, r);
            if ((8'd254 >> i) & 1) r = gmul(r, a);
        end
        ginv = r;
    end
endfunction

function [7:0] ref_sbox(input [7:0] a);
    reg [7:0] b;
    begin
        b = ginv(a);
        ref_sbox = b ^ {b[6:0],b[7]} ^ {b[5:0],b[7:6]} ^ {b[4:0],b[7:5]}
                     ^ {b[3:0],b[7:4]} ^ 8'h63;
    end
endfunction

// Inverse affine transform, then field inverse
function [7:0] ref_isbox(input [7:0] s);
    reg [7:0] t;
    begin
        t = {s[6:0],s[7]} ^ {s[4:0],s[7:5]} ^ {s[1:0],s[7:2]} ^ 8'h05;
        ref_isbox = ginv(t);
    end
endfunction

// Byte n = 4*col + row lives at [127-8n -: 8]
function [127:0] ref_sr(input [127:0] s, input inv);
    integer r, c, src;
    reg [127:0] o;
    begin
        o = 128'h0;
        for (c = 0; c < 4; c = c + 1)
            for (r = 0; r < 4; r = r + 1) begin
                src = inv ? ((c + 4 - r) % 4) : ((c + r) % 4);
                o[127 - 8*(4*c + r) -: 8] = s[127 - 8*(4*src + r) -: 8];
            end
        ref_sr = o;
    end
endfunction

function [7:0] coef(input inv, input [1:0] k);
    begin
        if (!inv) case (k) 0: coef = 8'd2;  1: coef = 8'd3;  default: coef = 8'd1; endcase
        else      case (k) 0: coef = 8'd14; 1: coef = 8'd11; 2: coef = 8'd13; default: coef = 8'd9; endcase
    end
endfunction

function [127:0] ref_mc(input [127:0] s, input inv);
    integer c, i, j;
    reg [7:0] acc;
    reg [127:0] o;
    begin
        o = 128'h0;
        for (c = 0; c < 4; c = c + 1)
            for (i = 0; i < 4; i = i + 1) begin
                acc = 8'h00;
                for (j = 0; j < 4; j = j + 1)
                    acc = acc ^ gmul(coef(inv, (j - i + 4) % 4), s[127 - 32*c - 8*j -: 8]);
                o[127 - 32*c - 8*i -: 8] = acc;
            end
        ref_mc = o;
    end
endfunction