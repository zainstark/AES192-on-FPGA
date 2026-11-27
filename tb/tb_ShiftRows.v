`timescale 1ns/1ps
module tb_ShiftRows;
    `include "aes_ref.vh"
    reg  [127:0] state_in;
    wire [127:0] state_out;
    integer n, errors;

    ShiftRows dut (.state_in(state_in), .state_out(state_out));

    initial begin
        errors = 0;

        state_in = 128'h000102030405060708090a0b0c0d0e0f; #1;
        if (state_out !== 128'h00050a0f04090e03080d02070c01060b) begin
            $display("FAIL known vector: got %h", state_out);
            errors = errors + 1;
        end

        for (n = 0; n < 500; n = n + 1) begin
            state_in = {$random, $random, $random, $random}; #1;
            if (state_out !== ref_sr(state_in, 1'b0)) begin
                $display("FAIL random: in=%h out=%h exp=%h", state_in, state_out, ref_sr(state_in, 1'b0));
                errors = errors + 1;
            end
        end
        if (errors == 0) $display("tb_ShiftRows: PASS"); else $display("tb_ShiftRows: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule