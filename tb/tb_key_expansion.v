`timescale 1ns/1ps
module tb_key_expansion;
    reg          clk = 0, rst_n = 0, start = 0;
    reg  [191:0] key = 192'h0;
    reg  [3:0]   round_sel = 4'd0;
    wire         done;
    wire [127:0] round_key;
    integer errors = 0;

    key_expansion dut (.clk(clk), .rst_n(rst_n), .start(start), .key(key),
                       .done(done), .round_sel(round_sel), .round_key(round_key));

    always #5 clk = ~clk;

    task load_key(input [191:0] k);
        integer t;
        begin
            @(negedge clk); key = k; start = 1;
            @(negedge clk); start = 0;
            if (done !== 1'b0) begin
                $display("FAIL: done should be low right after start");
                errors = errors + 1;
            end
            t = 0;
            while (done !== 1'b1 && t < 100) begin @(negedge clk); t = t + 1; end
            if (done !== 1'b1) begin
                $display("FAIL: done never asserted (timeout)");
                errors = errors + 1;
            end else
                $display("INFO: key schedule finished %0d cycles after start", t + 1);
        end
    endtask

    task check_rk(input [3:0] sel, input [127:0] exp);
        begin
            round_sel = sel; #1;
            if (round_key !== exp) begin
                $display("FAIL: round_key[%0d]=%h expected %h", sel, round_key, exp);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        rst_n = 1;
        @(negedge clk);
        if (done !== 1'b0) begin $display("FAIL: done should be 0 after reset"); errors = errors + 1; end

        // FIPS-197 A.2 AES-192 key
        load_key(192'h8e73b0f7da0e6452c810f32b809079e562f8ead2522c6b7b);
        check_rk(4'd0,  128'h8e73b0f7da0e6452c810f32b809079e5);
        check_rk(4'd1,  128'h62f8ead2522c6b7bfe0c91f72402f5a5);
        check_rk(4'd12, 128'he98ba06f448c773c8ecc720401002202);

        // FIPS-197 C.2 key: reload must restart the schedule
        load_key(192'h000102030405060708090a0b0c0d0e0f1011121314151617);
        check_rk(4'd0, 128'h000102030405060708090a0b0c0d0e0f);

        // Async reset clears done
        rst_n = 0; #1;
        if (done !== 1'b0) begin $display("FAIL: reset did not clear done"); errors = errors + 1; end

        if (errors == 0) $display("tb_key_expansion: PASS"); else $display("tb_key_expansion: FAIL (%0d errors)", errors);
        $finish;
    end
endmodule