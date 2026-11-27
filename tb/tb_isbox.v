`timescale 1ns/1ps
module tb_isbox;
    `include "aes_ref.vh"
    reg  [7:0] in;
    wire [7:0] isb_out;
    integer i, errors;

    isbox dut (.in(in), .isb_out(isb_out));

    task spot(input [7:0] a, input [7:0] e);
        begin
            in = a; #1;
            if (isb_out !== e) begin
                $display("FAIL spot: isbox(%h)=%h expected %h", a, isb_out, e);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        errors = 0;
        spot(8'h00, 8'h52); spot(8'h63, 8'h00);
        spot(8'hed, 8'h53); spot(8'h16, 8'hff);
        for (i = 0; i < 256; i = i + 1) begin
            in = i[7:0]; #1;
            if (isb_out !== ref_isbox(in)) begin
                $display("FAIL: isbox(%h)=%h expected %h", in, isb_out, ref_isbox(in));
                errors = errors + 1;
            end
        end
        if (errors == 0) $display("tb_isbox: PASS"); else $display("tb_isbox: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule