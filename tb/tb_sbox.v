`timescale 1ns/1ps
module tb_sbox;
    `include "aes_ref.vh"
    reg  [7:0] in;
    wire [7:0] sbox_out;
    integer i, errors;

    sbox dut (.in(in), .sbox_out(sbox_out));

    task spot(input [7:0] a, input [7:0] e);
        begin
            in = a; #1;
            if (sbox_out !== e) begin
                $display("FAIL spot: sbox(%h)=%h expected %h", a, sbox_out, e);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        errors = 0;
        spot(8'h00, 8'h63); spot(8'h01, 8'h7c);
        spot(8'h53, 8'hed); spot(8'hff, 8'h16);
        for (i = 0; i < 256; i = i + 1) begin
            in = i[7:0]; #1;
            if (sbox_out !== ref_sbox(in)) begin
                $display("FAIL: sbox(%h)=%h expected %h", in, sbox_out, ref_sbox(in));
                errors = errors + 1;
            end
        end
        if (errors == 0) $display("tb_sbox: PASS"); else $display("tb_sbox: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule