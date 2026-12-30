`timescale 1ns/1ps
module tb_controls;
    reg clk=0,rst_n=0,tick=0;
    reg [3:0] keys=15;
    always #5 clk=~clk;
    wire [2:0] mode;
    wire [1:0] level;
    wire split,badge;
    wire [7:0] phase;
    fx_controls dut(clk,rst_n,tick,keys,mode,level,split,badge,phase);
    task automatic step;
        input [2:0] m;
        input [1:0] l;
        input s;
        begin
            tick=1;
            @(negedge clk);
            tick=0;
            if ({mode,level,split} !== {m,l,s}) $fatal(1,"unexpected state %d %d %d",mode,level,split);
        end
    endtask
    initial begin
        repeat(5) @(negedge clk);
        rst_n=1;
        keys=14;
        repeat(179999) @(negedge clk);
        keys=15;
        repeat(10) @(negedge clk);
        step(0,1,0);
        if (badge) $fatal(1,"short press");
        keys=14;
        repeat(180010) @(negedge clk);
        if (mode!==0) $fatal(1,"midframe switch");
        step(1,1,0);
        repeat(200000) @(negedge clk);
        repeat(71) begin
            if(!badge) $fatal(1,"early timeout");
            step(1,1,0);
        end
        if (!badge) $fatal(1,"badge missing");
        step(1,1,0);
        if (badge) $fatal(1,"late timeout");
        keys=15;
        repeat(1000) @(negedge clk);
        keys=14;
        repeat(180010) @(negedge clk);
        step(1,1,0);
        keys=15;
        repeat(180010) @(negedge clk);
        keys=1; // previous, sensitivity and split together
        repeat(180010) @(negedge clk);
        step(0,2,1);
        $display("PASS key debounce, hold, badge timeout and frame commit");
        $finish;
    end
endmodule
