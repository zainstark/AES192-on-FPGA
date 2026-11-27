`timescale 1ns/1ps
module tb_MixColumns;
    `include "aes_ref.vh"
    reg  [127:0] state_in;
    wire [127:0] state_out, back;
    integer n, errors;

    MixColumns    dut (.state_in(state_in), .state_out(state_out));
    InvMixColumns inv (.state_in(state_out), .state_out(back));   // round-trip partner

    initial begin
        errors = 0;

        // Classic MixColumns test columns
        state_in = {32'hdb135345, 32'hf20a225c, 32'h01010101, 32'hc6c6c6c6}; #1;
        if (state_out !== {32'h8e4da1bc, 32'h9fdc589d, 32'h01010101, 32'hc6c6c6c6}) begin
            $display("FAIL vector 1: got %h", state_out);
            errors = errors + 1;
        end
        state_in = {32'hd4d4d4d5, 32'h2d26314c, 32'h00000000, 32'hffffffff}; #1;
        if (state_out[127:64] !== {32'hd5d5d7d6, 32'h4d7ebdf8}) begin
            $display("FAIL vector 2: got %h", state_out);
            errors = errors + 1;
        end

        for (n = 0; n < 500; n = n + 1) begin
            state_in = {$random, $random, $random, $random}; #1;
            if (state_out !== ref_mc(state_in, 1'b0)) begin
                $display("FAIL random: in=%h out=%h exp=%h", state_in, state_out, ref_mc(state_in, 1'b0));
                errors = errors + 1;
            end
            if (back !== state_in) begin
                $display("FAIL round trip: in=%h back=%h", state_in, back);
                errors = errors + 1;
            end
        end
        if (errors == 0) $display("tb_MixColumns: PASS"); else $display("tb_MixColumns: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule