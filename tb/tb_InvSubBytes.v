`timescale 1ns/1ps
module tb_InvSubBytes;
    `include "aes_ref.vh"
    reg  [127:0] in;
    wire [127:0] isub_out;
    integer v, i, errors;

    InvSubBytes dut (.in(in), .isub_out(isub_out));

    initial begin
        errors = 0;

        in = 128'h0f0e0d0c0b0a09080706050403020100; #1;
        if (isub_out !== 128'hfbd7f3819ea340bf38a53630d56a0952) begin
            $display("FAIL known vector: got %h", isub_out);
            errors = errors + 1;
        end

        for (v = 0; v < 256; v = v + 1) begin
            for (i = 0; i < 16; i = i + 1) in[8*i +: 8] = v[7:0] + 8'd17 * i[7:0];
            #1;
            for (i = 0; i < 16; i = i + 1)
                if (isub_out[8*i +: 8] !== ref_isbox(in[8*i +: 8])) begin
                    $display("FAIL lane %0d: in=%h out=%h", i, in[8*i +: 8], isub_out[8*i +: 8]);
                    errors = errors + 1;
                end
        end
        if (errors == 0) $display("tb_InvSubBytes: PASS"); else $display("tb_InvSubBytes: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule