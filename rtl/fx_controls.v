// Sample active-low buttons in the 9 MHz TFT domain. Both transitions
// must remain stable for 20 ms. A held button produces exactly one event.
module fx_controls #(
    parameter integer FILTER_CYCLES = 180000,
    parameter integer BADGE_FRAMES = 72
)(
    input wire clk, rst_n, frame_tick,
    input wire [3:0] key_n,
    output reg [2:0] mode,
    output reg [1:0] sensitivity,
    output reg split,
    output wire show_badge,
    output reg [7:0] phase
);
    reg [3:0] meta, sync, down, press;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            meta <= 0;
            sync <= 0;
        end else begin
            meta <= ~key_n;
            sync <= meta;
        end

    genvar k;
    generate for (k=0; k<4; k=k+1) begin : filter
        reg [17:0] count;
        always @(posedge clk or negedge rst_n)
            if (!rst_n) begin
                count <= 0;
                down[k] <= 0;
                press[k] <= 0;
            end else begin
                press[k] <= 0;
                if (sync[k] == down[k])
                    count <= 0;
                else if (count == FILTER_CYCLES-1) begin
                    count <= 0;
                    down[k] <= sync[k];
                    press[k] <= sync[k];
                end else
                    count <= count + 1'b1;
            end
    end endgenerate

    reg [2:0] requested;
    reg [1:0] level;
    reg compare;
    reg [7:0] timer;
    assign show_badge = (timer != 0);

    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            requested <= 0;
            mode <= 0;
            compare <= 0;
            split <= 0;
            level <= 1;
            sensitivity <= 1;
            phase <= 0;
            timer <= 0;
        end else begin
            case (press[1:0])
                2'b01: requested <= (requested == 5) ? 3'd0 : requested + 1'b1;
                2'b10: requested <= (requested == 0) ? 3'd5 : requested - 1'b1;
                default: requested <= requested;
            endcase
            if (press[2]) level <= (level == 2) ? 2'd0 : level + 1'b1;
            if (press[3]) compare <= ~compare;
            if (frame_tick) begin
                mode <= requested;
                split <= compare;
                sensitivity <= level;
                phase <= phase + 8'd1;
                if ({mode,split,sensitivity} != {requested,compare,level})
                    timer <= BADGE_FRAMES[7:0];
                else if (timer != 0)
                    timer <= timer - 1'b1;
            end
        end
endmodule
