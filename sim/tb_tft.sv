`timescale 1ns/1ps
module tb_tft;
    localparam N=480*272;
    reg clk=0, rst_n=0;
    always #5 clk=~clk;
    reg [3:0] keys=15;
    reg [15:0] source;
    wire [15:0] rgb;
    wire req,de,hs,vs,pclk,bl;
    tft_ctrl #(.FILTER_CYCLES(8),.BADGE_FRAMES(1))
        dut(keys,clk,rst_n,source,req,rgb,hs,vs,pclk,de,bl);

    reg [15:0] pixels[0:N-1];
    integer h,v,frame,reads,writes,fd;
    // Non-show-ahead FIFO. Poison the bus during blanking.
    always @(posedge clk) begin
        if (req) begin
            source <= pixels[reads];
            reads <= reads+1;
        end else source <= 'x;
    end

    initial begin
        $readmemh("../sim/board.hex",pixels);
        repeat(4) @(negedge clk);
        rst_n=1;
        for (frame=0; frame<=20; frame++) begin
            reads=0; writes=0;
            fd=$fopen($sformatf("../.cache/frame%0d.hex",frame),"w");
            if (!fd) $fatal(1,"cannot open output");
            for (v=0;v<287;v++) for (h=0;h<526;h++) begin
                // Give an event halfway through every other frame.
                if (v==120 && h==10 && frame%2==0) begin
                    case (frame)
                        12: keys=4'b0010; // next, high sensitivity, split
                        14: keys=4'b0011; // low, full screen
                        16,18: keys=4'b1101; // previous
                        default: keys=4'b1110; // next
                    endcase
                end
                if (v==125 && h==10) keys=15;
                if (req !== (v>=12 && v<284 && h>=42 && h<522))
                    $fatal(1,"FIFO request timing %d %d",h,v);
                if (de !== (v>=13 && v<285 && h>=48 && h<528 ||
                            v>=14 && v<286 && h<2))
                    $fatal(1,"DE timing %d %d frame %d",h,v,frame);
                if (de) begin
                    if (^rgb===1'bx) $fatal(1,"unknown RGB %d %d",frame,writes);
                    if (frame==0 && rgb!==pixels[writes]) $fatal(1,"raw mismatch %d",writes);
                    $fdisplay(fd,"%04x",rgb);
                    writes++;
                end else if (rgb!==0) $fatal(1,"visible blanking");
                @(negedge clk);
            end
            $fclose(fd);
            if (reads!=N || writes!=N) $fatal(1,"wrong frame size");
        end
        $display("PASS 21 frames, FIFO requests, DE, blanking, full RGB565 bypass");
        $finish;
    end
endmodule
