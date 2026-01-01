`timescale 1ns/1ns
`default_nettype none

// tft_timing_800x480
// 800x480 타이밍 생성
// 수평/수직 카운터 생성
// HSYNC/VSYNC 신호 생성
// DE 유효 구간 생성
// PCLK 및 표시 enable 출력
// 패널 구동 타이밍 담당

module tft_timing_800x480 (
    // 픽셀 클럭 입력
    // 리셋 입력

    input  wire        clk_pix,
    input  wire        reset,

    // 카운터 출력
    // 현재 픽셀 위치 출력

    output reg  [10:0] h_cnt,
    output reg  [9:0]  v_cnt,

    // 타이밍 신호 출력
    // DE/HS/VS/PCLK 출력

    output wire        tft_de,
    output wire        tft_hsync,
    output wire        tft_vsync,
    output wire        tft_pclk,
    output wire        tft_disp_en
);

    // 수평 파라미터
    // sync/back/active/front 정의

    localparam integer H_SYNC   = 128;
    localparam integer H_BACK   = 82;
    localparam integer H_ACTIVE = 800;
    localparam integer H_FRONT  = 46;
    localparam integer H_TOTAL  = H_SYNC + H_BACK + H_ACTIVE + H_FRONT;

    // 수직 파라미터
    // sync/back/active/front 정의

    localparam integer V_SYNC   = 2;
    localparam integer V_BACK   = 20;
    localparam integer V_ACTIVE = 480;
    localparam integer V_FRONT  = 23;
    localparam integer V_TOTAL  = V_SYNC + V_BACK + V_ACTIVE + V_FRONT;

    // 액티브 시작 위치
    // DE 기준 시작 위치

    localparam integer H_ACT_START = H_SYNC + H_BACK;
    localparam integer V_ACT_START = V_SYNC + V_BACK;

    // 카운터 로직
    // h_cnt 증가 및 롤오버
    // v_cnt 라인 증가

    always @(posedge clk_pix or posedge reset) begin
        if (reset) begin
            h_cnt <= 11'd0;
            v_cnt <= 10'd0;
        end else begin
            if (h_cnt == H_TOTAL-1) begin
                h_cnt <= 11'd0;
                if (v_cnt == V_TOTAL-1)
                    v_cnt <= 10'd0;
                else
                    v_cnt <= v_cnt + 10'd1;
            end else begin
                h_cnt <= h_cnt + 11'd1;
            end
        end
    end

    // HSYNC 생성
    // active-low 구간 생성

    assign tft_hsync = ~((h_cnt < H_SYNC));

    // VSYNC 생성
    // active-low 구간 생성

    assign tft_vsync = ~((v_cnt < V_SYNC));

    // DE 생성
    // 액티브 구간 판정

    wire h_active = (h_cnt >= H_ACT_START) &&
                    (h_cnt <  H_ACT_START + H_ACTIVE);
    wire v_active = (v_cnt >= V_ACT_START) &&
                    (v_cnt <  V_ACT_START + V_ACTIVE);

    assign tft_de = h_active & v_active;

    // PCLK 출력
    // 입력 클럭 전달

    assign tft_pclk    = clk_pix;

    // 표시 enable 출력
    // 상시 enable 출력

    assign tft_disp_en = 1'b1;

endmodule

`default_nettype wire
