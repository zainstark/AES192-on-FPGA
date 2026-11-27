`timescale 1ns/1ps
module tb_aes192_core;
    reg          clk = 0, rst_n = 0, key_load = 0, start = 0, decrypt = 0;
    reg  [191:0] key = 192'h0;
    reg  [127:0] din = 128'h0;
    wire [127:0] dout;
    wire         valid, ready;
    integer errors = 0;
    integer n;
    reg [127:0] pt, ct, rt;

    aes192_core dut (.clk(clk), .rst_n(rst_n), .key_load(key_load), .key(key),
                     .start(start), .decrypt(decrypt), .din(din),
                     .dout(dout), .valid(valid), .ready(ready));

    always #5 clk = ~clk;

    task load_key(input [191:0] k);
        integer t;
        begin
            @(negedge clk); key = k; key_load = 1;
            @(negedge clk); key_load = 0;
            t = 0;
            while (ready !== 1'b1 && t < 200) begin @(negedge clk); t = t + 1; end
            if (ready !== 1'b1) begin
                $display("FAIL: core never became ready"); errors = errors + 1;
            end
        end
    endtask

    task run_block(input dec, input [127:0] d, output [127:0] q);
        integer t;
        begin
            @(negedge clk); din = d; decrypt = dec; start = 1;
            @(negedge clk); start = 0;
            if (ready !== 1'b0) begin
                $display("FAIL: ready should drop while busy"); errors = errors + 1;
            end
            t = 0;
            while (valid !== 1'b1 && t < 100) begin @(negedge clk); t = t + 1; end
            if (valid !== 1'b1) begin
                $display("FAIL: valid timeout"); errors = errors + 1; q = 128'hx;
            end else begin
                q = dout;
                @(negedge clk);
                if (valid !== 1'b0) begin
                    $display("FAIL: valid must be a 1-cycle pulse"); errors = errors + 1;
                end
            end
        end
    endtask

    task check(input [127:0] got, input [127:0] exp, input [8*20-1:0] name);
        begin
            if (got !== exp) begin
                $display("FAIL %0s: got %h expected %h", name, got, exp);
                errors = errors + 1;
            end
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        rst_n = 1;
        @(negedge clk);
        if (ready !== 1'b0) begin $display("FAIL: ready must be 0 before key load"); errors = errors + 1; end

        // FIPS-197 Appendix C.2 (AES-192)
        load_key(192'h000102030405060708090a0b0c0d0e0f1011121314151617);
        run_block(1'b0, 128'h00112233445566778899aabbccddeeff, ct);
        check(ct, 128'hdda97ca4864cdfe06eaf70a0ec0d7191, "encrypt C.2");
        run_block(1'b1, 128'hdda97ca4864cdfe06eaf70a0ec0d7191, pt);
        check(pt, 128'h00112233445566778899aabbccddeeff, "decrypt C.2");

        // Random encrypt -> decrypt round trips, two keys
        for (n = 0; n < 20; n = n + 1) begin
            if (n == 0)  load_key({$random, $random, $random, $random, $random, $random});
            if (n == 10) load_key({$random, $random, $random, $random, $random, $random});
            pt = {$random, $random, $random, $random};
            run_block(1'b0, pt, ct);
            run_block(1'b1, ct, rt);
            check(rt, pt, "round trip");
            if (ct === pt) begin $display("FAIL: ciphertext equals plaintext"); errors = errors + 1; end
        end

        if (errors == 0) $display("tb_aes192_core: PASS"); else $display("tb_aes192_core: FAIL (%0d errors)", errors);
        $finish;
    end

    initial begin
        #2000000;
        $display("tb_aes192_core: FAIL (global timeout)");
        $finish;
    end
endmodule