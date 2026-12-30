// 480x272 RGB565. One input pixel per clock, one line plus four pixel
// periods of latency from input center to output. DE follows the data.
module fx_pipeline (
    input wire clk, rst_n, in_de, window_de,
    input wire [8:0] x, y,
    input wire [15:0] rgb,
    input wire [2:0] mode,
    input wire [1:0] sensitivity,
    input wire split, show_badge,
    input wire [7:0] phase,
    output reg out_de,
    output reg [15:0] out_rgb
);
    function [7:0] luma;
        input [15:0] p;
        reg [10:0] r,g,b,sum;
        begin
            r = {3'b0,p[15:11],p[15:13]};
            g = {3'b0,p[10:5],p[10:9]};
            b = {3'b0,p[4:0],p[4:2]};
            sum = (r << 1) + (g << 2) + g + b;
            luma = sum[10:3];
        end
    endfunction

    // Rotate three banks. Never depend on a same-address read during
    // write. Leave M9K contents unreset and mask the one-pixel border.
    reg [15:0] line0 [0:479];
    reg [15:0] line1 [0:479];
    reg [15:0] line2 [0:479];
    reg [1:0] bank, bank_q;
    reg [15:0] q0,q1,q2;
    reg [7:0] bottom;
    reg [8:0] xq,yq;
    reg valid_q, valid_w, valid_g;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) bank <= 0;
        else if (in_de && x == 479) bank <= (bank == 2) ? 2'd0 : bank + 1'b1;

    always @(posedge clk) begin
        if (in_de && bank == 0) line0[x] <= rgb;
        if (in_de && bank == 1) line1[x] <= rgb;
        if (in_de && bank == 2) line2[x] <= rgb;
        if (x < 480) begin
            if (bank != 0) q0 <= line0[x];
            if (bank != 1) q1 <= line1[x];
            if (bank != 2) q2 <= line2[x];
        end
        bank_q <= bank;
        bottom <= luma(rgb);
        xq <= x;
        yq <= y;
    end
    wire [15:0] middle = (bank_q == 0) ? q2 : (bank_q == 1) ? q0 : q1;
    wire [15:0] top    = (bank_q == 0) ? q1 : (bank_q == 1) ? q2 : q0;

    // Window at (xq-1,yq-1). Shift through blanking as well. The
    // first two samples of a line refill it before any interior result.
    reg [7:0] a,b,c,d,e,f,g,h,i;
    reg [15:0] mid_q, center;
    reg [8:0] wx,wy;
    always @(posedge clk) begin
        a <= b; b <= c; c <= luma(top);
        d <= e; e <= f; f <= luma(middle);
        g <= h; h <= i; i <= bottom;
        mid_q <= middle;
        center <= mid_q;
        wx <= xq - 1'b1;
        wy <= yq - 1'b1;
    end

    function [9:0] diff;
        input [9:0] u,v;
        begin diff = (u >= v) ? u-v : v-u; end
    endfunction
    wire [9:0] left   = a + {d,1'b0} + g;
    wire [9:0] right  = c + {f,1'b0} + i;
    wire [9:0] above  = a + {b,1'b0} + c;
    wire [9:0] below  = g + {h,1'b0} + i;
    wire border = wx == 0 || wx == 479 || wy == 0 || wy == 271;
    reg [10:0] mag;
    reg [7:0] gray;
    reg [15:0] raw;
    reg [8:0] px,py;
    always @(posedge clk) begin
        mag <= border ? 11'd0 : {1'b0,diff(left,right)} + {1'b0,diff(above,below)};
        gray <= e;
        raw <= center;
        px <= wx;
        py <= wy;
    end

    // Three noise floors and a continuous halo below the binary contour.
    wire [10:0] threshold = sensitivity == 0 ? 11'd192 :
                            sensitivity == 1 ? 11'd112 : 11'd64;
    wire contour = mag >= threshold;
    wire halo = mag >= (threshold >> 1);
    wire [7:0] sweep = px[8:1] + py[7:0] + phase;
    wire [4:0] hue = sweep[7] ? ~sweep[6:2] : sweep[6:2];
    wire [15:0] neon = {hue, ~hue, 1'b1, 5'd31};
    wire [15:0] glow = {1'b0,hue[4:1], 2'b00,~hue[4:1], 5'd27};
    wire [4:0] violet = 5'd5 + gray[7:4];
    wire [15:0] base = {gray[7:3] >> 1, 2'b00,gray[7:4], violet};
    wire [15:0] cyber = contour ? neon : halo ? glow :
                         (py[1:0] == 3) ? ((base >> 1) & 16'h7bef) : base;

    // Pseudo-thermal gradient: navy, violet, hot pink, orange, ivory.
    function [15:0] heat;
        input [7:0] l;
        reg [4:0] t;
        begin
            t = l[5:1];
            case (l[7:6])
                0: heat = {1'b0,t[4:1],6'd0,1'b0,t[4:1]} + 16'h0006;
                1: heat = {1'b1,t[4:1],3'b000,t[4:2],5'd22 - {1'b0,t[4:1]}};
                2: heat = {5'd31,6'd8 + {1'b0,t},3'b001,~t[4:3]};
                3: heat = {5'd31,6'd40 + {2'b00,t[4:1]} + {3'b000,t[4:2]},t};
            endcase
        end
    endfunction
    wire [7:0] shade = 8'd192 + {2'b00,gray[7:2]};
    wire [7:0] pencil = (mag >= {3'b0,shade}) ? 8'd0 : shade - mag[7:0];
    wire [15:0] sketch = {pencil[7:3],pencil[7:2],pencil[7:3]};
    wire [15:0] poster = {raw[15:13],2'b10,raw[10:8],3'b100,raw[4:2],2'b10};

    reg [15:0] effect;
    always @* begin
        case (mode)
            1: effect = contour ? 16'hffff : 16'h0000;
            2: effect = cyber;
            3: effect = heat(gray);
            4: effect = sketch;
            5: effect = contour ? 16'h1084 : poster;
            default: effect = raw;
        endcase
        if (split && mode != 0) begin
            if (px < 239) effect = raw;
            else if (px == 239) effect = 16'hffff;
            else if (px == 240) effect = 16'h0000;
        end
    end
    wire [15:0] labeled;
    fx_badge badge(.x(px), .y(py), .mode(mode), .enable(show_badge),
                   .sensitivity(sensitivity), .split(split), .pixel(effect), .result(labeled));

    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            valid_q <= 0;
            valid_w <= 0;
            valid_g <= 0;
            out_de <= 0;
            out_rgb <= 0;
        end else begin
            valid_q <= window_de;
            valid_w <= valid_q;
            valid_g <= valid_w;
            out_de <= valid_g;
            out_rgb <= valid_g ? labeled : 16'd0;
        end
endmodule
