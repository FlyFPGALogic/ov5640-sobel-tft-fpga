// A short-lived status label. Five 5x7 glyphs, 2x scale, RGB565.
module fx_badge(
    input wire [8:0] x,y,
    input wire [2:0] mode,
    input wire enable,split,
    input wire [1:0] sensitivity,
    input wire [15:0] pixel,
    output reg [15:0] result
);
    reg [39:0] label;
    reg [15:0] accent;
    always @* begin
        case (mode)
            1: begin label = "SOBEL"; accent = 16'hffff; end
            2: begin label = "CYBER"; accent = 16'h07ff; end
            3: begin label = "HEAT "; accent = 16'hfd80; end
            4: begin label = "INK  "; accent = 16'hf734; end
            5: begin label = "COMIC"; accent = 16'hf97a; end
            default: begin label = "RAW  "; accent = 16'h57ef; end
        endcase
    end
    function [34:0] glyph;
        input [7:0] code;
        begin
            case (code)
                "A": glyph = {5'h0e,5'h11,5'h11,5'h1f,5'h11,5'h11,5'h11};
                "B": glyph = {5'h1e,5'h11,5'h11,5'h1e,5'h11,5'h11,5'h1e};
                "C": glyph = {5'h0f,5'h10,5'h10,5'h10,5'h10,5'h10,5'h0f};
                "E": glyph = {5'h1f,5'h10,5'h10,5'h1e,5'h10,5'h10,5'h1f};
                "H": glyph = {5'h11,5'h11,5'h11,5'h1f,5'h11,5'h11,5'h11};
                "I": glyph = {5'h1f,5'h04,5'h04,5'h04,5'h04,5'h04,5'h1f};
                "K": glyph = {5'h11,5'h12,5'h14,5'h18,5'h14,5'h12,5'h11};
                "L": glyph = {5'h10,5'h10,5'h10,5'h10,5'h10,5'h10,5'h1f};
                "M": glyph = {5'h11,5'h1b,5'h15,5'h15,5'h11,5'h11,5'h11};
                "N": glyph = {5'h11,5'h19,5'h19,5'h15,5'h13,5'h13,5'h11};
                "O": glyph = {5'h0e,5'h11,5'h11,5'h11,5'h11,5'h11,5'h0e};
                "R": glyph = {5'h1e,5'h11,5'h11,5'h1e,5'h14,5'h12,5'h11};
                "S": glyph = {5'h0f,5'h10,5'h10,5'h0e,5'h01,5'h01,5'h1e};
                "T": glyph = {5'h1f,5'h04,5'h04,5'h04,5'h04,5'h04,5'h04};
                "W": glyph = {5'h11,5'h11,5'h11,5'h15,5'h15,5'h1b,5'h11};
                "Y": glyph = {5'h11,5'h11,5'h0a,5'h04,5'h04,5'h04,5'h04};
                default: glyph = 0;
            endcase
        end
    endfunction

    wire [5:0] u = x[6:1] - 6'd10;
    wire [2:0] v = y[3:1]; // text starts at y=16
    reg [34:0] bits;
    reg [5:0] col;
    always @* begin
        if (u < 6) begin bits = glyph(label[39:32]); col = u; end
        else if (u < 12) begin bits = glyph(label[31:24]); col = u-6'd6; end
        else if (u < 18) begin bits = glyph(label[23:16]); col = u-6'd12; end
        else if (u < 24) begin bits = glyph(label[15:8]); col = u-6'd18; end
        else begin bits = glyph(label[7:0]); col = u-6'd24; end
    end
    always @* begin
        result = pixel;
        if (enable && x >= 10 && x < 124 && y >= 10 && y < 36) begin
            result = 16'h0864;
            if (x < 14) result = accent;
            if (x >= 20 && x < 78 && y >= 16 && y < 30 && col < 5 &&
                bits[34 - v*5 - col]) result = 16'hffff;
            if (y < 30) begin
                if (x >= 84 && x < 88 && y >= 24) result = accent;
                if (x >= 90 && x < 94 && y >= 20) result = sensitivity >= 1 ? accent : 16'h320a;
                if (x >= 96 && x < 100 && y >= 16) result = sensitivity == 2 ? accent : 16'h320a;
            end
            if (x >= 106 && x < 118 && y >= 17 && y < 29) begin
                if (x == 106 || x == 117 || y == 17 || y == 28) result = 16'hffff;
                else if (split && x >= 112) result = accent;
            end
        end
    end
endmodule
