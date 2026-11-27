`timescale 1ns/1ps
module tb_SubBytes;
    `include "aes_ref.vh"
    reg  [127:0] in;
    wire [127:0] sub_out;
    integer v, i, errors;

    SubBytes dut (.in(in), .sub_out(sub_out));

    initial begin
        errors = 0;

        // Known answer: bytes 00..0f
        in = 128'h0f0e0d0c0b0a09080706050403020100; #1;
        if (sub_out !== 128'h76abd7fe2b670130c56f6bf27b777c63) begin
            $display("FAIL known vector: got %h", sub_out);
            errors = errors + 1;
        end

        // Sweep all byte values across all 16 lanes
        for (v = 0; v < 256; v = v + 1) begin
            for (i = 0; i < 16; i = i + 1) in[8*i +: 8] = v[7:0] + 8'd17 * i[7:0];
            #1;
            for (i = 0; i < 16; i = i + 1)
                if (sub_out[8*i +: 8] !== ref_sbox(in[8*i +: 8])) begin
                    $display("FAIL lane %0d: in=%h out=%h", i, in[8*i +: 8], sub_out[8*i +: 8]);
                    errors = errors + 1;
                end
        end
        if (errors == 0) $display("tb_SubBytes: PASS"); else $display("tb_SubBytes: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule