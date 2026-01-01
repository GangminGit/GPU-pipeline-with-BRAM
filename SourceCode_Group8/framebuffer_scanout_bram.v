`timescale 1ns/1ns
`default_nettype none

// framebuffer_scanout_bram
// BRAM 프레임버퍼 읽기
// 800x480 TFT 타이밍 출력
// 내부 해상도 영상 중앙 배치
// BRAM 1클럭 지연 보정
// 디스플레이 스캔아웃 담당

module framebuffer_scanout_bram #(
    // 내부 해상도 파라미터
    parameter integer H_RES = 160,
    parameter integer V_RES = 120
)(
    // 픽셀 클럭 입력
    // TFT 타이밍 기준

    input  wire        clk_pix,
    input  wire        reset,

    // 프레임 완료 입력
    // 확장용 입력 신호

    input  wire        frame_done,

    // 프레임버퍼 읽기 포트
    // 주소 기반 RGB 데이터 읽기

    output reg         fb_rd_en,
    output reg  [31:0] fb_rd_addr,
    input  wire [23:0] fb_rd_data,

    // TFT 출력 포트
    // 동기 신호 및 RGB 출력

    output wire        LCD_PCLK,
    output wire        LCD_HSYNC,
    output wire        LCD_VSYNC,
    output wire        LCD_DE,
    output wire [7:0]  LCD_R,
    output wire [7:0]  LCD_G,
    output wire [7:0]  LCD_B,
    output wire        LCD_DISP
);

    // TFT 타이밍 카운터
    // 수평 및 수직 위치 카운터

    wire [10:0] h_cnt;
    wire [9:0]  v_cnt;

    // TFT 타이밍 신호
    // DE/HS/VS/PCLK 출력 신호

    wire tft_de;
    wire tft_hsync;
    wire tft_vsync;
    wire tft_pclk;
    wire tft_disp_en;

    // 800x480 타이밍 생성기
    // 동기 신호 생성

    tft_timing_800x480 u_tft_timing (
        .clk_pix    (clk_pix),
        .reset      (reset),

        .h_cnt      (h_cnt),
        .v_cnt      (v_cnt),

        .tft_de     (tft_de),
        .tft_hsync  (tft_hsync),
        .tft_vsync  (tft_vsync),
        .tft_pclk   (tft_pclk),
        .tft_disp_en(tft_disp_en)
    );

    // TFT 신호 연결
    // 보드 출력 포트 매핑

    assign LCD_PCLK  = tft_pclk;
    assign LCD_HSYNC = tft_hsync;
    assign LCD_VSYNC = tft_vsync;
    assign LCD_DE    = tft_de;
    assign LCD_DISP  = tft_disp_en;

    // 액티브 영역 파라미터
    // 활성 구간 기준 좌표 설정

    localparam integer H_ACTIVE     = 800;
    localparam integer V_ACTIVE     = 480;
    localparam integer H_ACT_START  = 210;
    localparam integer V_ACT_START  = 22;

    // 액티브 좌표 계산
    // 카운터 기준 좌표 변환

    wire [10:0] x_act = h_cnt - H_ACT_START;
    wire [9:0]  y_act = v_cnt - V_ACT_START;

    // 중앙 배치 오프셋
    // 내부 해상도 배치 위치 계산

    localparam integer OFF_X = (H_ACTIVE - H_RES) / 2;
    localparam integer OFF_Y = (V_ACTIVE - V_RES) / 2;

    // 표시 영역 판정
    // 내부 해상도 범위 여부 판정

    wire inside_box;

    assign inside_box =
        tft_de &&
        (x_act >= OFF_X) && (x_act < OFF_X + H_RES) &&
        (y_act >= OFF_Y) && (y_act < OFF_Y + V_RES);

    // 내부 좌표 계산
    // 프레임버퍼 인덱스용 좌표

    wire [10:0] x_local_w = x_act - OFF_X;
    wire [9:0]  y_local_w = y_act - OFF_Y;

    // 내부 좌표 사용
    // 주소 계산 입력

    wire [10:0] x_local = x_local_w;
    wire [9:0]  y_local = y_local_w;

    // 파이프라인 레지스터
    // BRAM 1클럭 지연 보정

    reg         inside_box_d;
    reg  [23:0] rgb_d;

    always @(posedge clk_pix or posedge reset) begin
        if (reset) begin
            fb_rd_en     <= 1'b0;
            fb_rd_addr   <= 32'd0;
            inside_box_d <= 1'b0;
            rgb_d        <= 24'h000000;
        end else begin
            // 프레임버퍼 읽기 요청
            // inside_box 조건 기반 enable

            if (inside_box) begin
                fb_rd_en   <= 1'b1;
                fb_rd_addr <= y_local * H_RES + x_local;
            end else begin
                fb_rd_en   <= 1'b0;
                fb_rd_addr <= 32'd0;
            end

            // 영역 판정 지연
            // 데이터 정렬용 지연

            inside_box_d <= inside_box;

            // RGB 데이터 래치
            // 표시 영역 외 검정 출력

            if (inside_box_d) begin
                rgb_d <= fb_rd_data;
            end else begin
                rgb_d <= 24'h000000;
            end
        end
    end

    // 최종 RGB 출력
    // DE 기반 출력 게이트

    assign LCD_R = (tft_de) ? rgb_d[23:16] : 8'h00;
    assign LCD_G = (tft_de) ? rgb_d[15:8]  : 8'h00;
    assign LCD_B = (tft_de) ? rgb_d[7:0]   : 8'h00;

endmodule

`default_nettype wire
