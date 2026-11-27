`timescale 1ns/1ps
module tb_InvShiftRows;
    `include "aes_ref.vh"
    reg  [127:0] state_in;
    wire [127:0] state_out;
    wire [127:0] fwd_out;
    integer n, errors;

    InvShiftRows dut (.state_in(state_in), .state_out(state_out));
    ShiftRows    fwd (.state_in(state_out), .state_out(fwd_out));   // round-trip partner

    initial begin
        errors = 0;

        state_in = 128'h00050a0f04090e03080d02070c01060b; #1;
        if (state_out !== 128'h000102030405060708090a0b0c0d0e0f) begin
            $display("FAIL known vector: got %h", state_out);
            errors = errors + 1;
        end

        for (n = 0; n < 500; n = n + 1) begin
            state_in = {$random, $random, $random, $random}; #1;
            if (state_out !== ref_sr(state_in, 1'b1)) begin
                $display("FAIL random: in=%h out=%h", state_in, state_out);
                errors = errors + 1;
            end
            if (fwd_out !== state_in) begin
                $display("FAIL round trip: in=%h back=%h", state_in, fwd_out);
                errors = errors + 1;
            end
        end
        if (errors == 0) $display("tb_InvShiftRows: PASS"); else $display("tb_InvShiftRows: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule