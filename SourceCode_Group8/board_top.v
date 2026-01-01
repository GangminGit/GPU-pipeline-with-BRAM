`timescale 1ns/1ns
`default_nettype none

// board_top
// 보드 핀 인터페이스 래핑
// gpu_bram_top 및 text_lcd_ctrl 연결
// 시스템 최상위 통합

module board_top (
    // 클럭 입력
    // 시스템 동기 기준

    input  wire        clk_sys,
    input  wire        reset_btn,

    // 사용자 입력 버튼
    // 회전 및 동작 제어 입력

    input  wire        btn_left,
    input  wire        btn_right,
    input  wire        btn_up,
    input  wire        btn_down,

    // 렌더링 모드 선택 스위치
    // 파이프라인 분기 제어 입력

    input  wire [2:0]  sw_mode,

    // TFT LCD 출력 포트
    // 프레임버퍼 스캔아웃 신호 출력

    output wire        LCD_PCLK,
    output wire        LCD_HSYNC,
    output wire        LCD_VSYNC,
    output wire        LCD_DE,
    output wire [7:0]  LCD_R,
    output wire [7:0]  LCD_G,
    output wire [7:0]  LCD_B,
    output wire        LCD_DISP,

    // Text LCD 출력 포트
    // 상태 문자열 표시 출력

    output wire        LCD_RS,
    output wire        LCD_RW,
    output wire        LCD_E,
    output wire [7:0]  LCD_DB
);

    // Text LCD 라인 버스
    // 모드 및 상태 문자열 전달

    wire [127:0] text_line1;
    wire [127:0] text_line2;

    // GPU 파이프라인 탑 인스턴스
    // 입력 처리 및 LCD 프레임 출력 담당
    // text_line 생성 담당

    gpu_bram_top u_gpu_top (
        .clk_sys   (clk_sys),
        .reset_btn (reset_btn),

        .btn_left  (btn_left),
        .btn_right (btn_right),
        .btn_up    (btn_up),
        .btn_down  (btn_down),

        .sw_mode   (sw_mode),

        .LCD_PCLK  (LCD_PCLK),
        .LCD_HSYNC (LCD_HSYNC),
        .LCD_VSYNC (LCD_VSYNC),
        .LCD_DE    (LCD_DE),
        .LCD_R     (LCD_R),
        .LCD_G     (LCD_G),
        .LCD_B     (LCD_B),
        .LCD_DISP  (LCD_DISP),

        .text_line1(text_line1),
        .text_line2(text_line2)
    );

    // Text LCD 컨트롤러 인스턴스
    // text_line 버스 기반 문자 LCD 구동 담당

    text_lcd_ctrl u_text_lcd (
        .clk     (clk_sys),
        .reset   (reset_btn),

        .line1   (text_line1),
        .line2   (text_line2),

        .LCD_RS  (LCD_RS),
        .LCD_RW  (LCD_RW),
        .LCD_E   (LCD_E),
        .LCD_DB  (LCD_DB)
    );

endmodule

`default_nettype wire
