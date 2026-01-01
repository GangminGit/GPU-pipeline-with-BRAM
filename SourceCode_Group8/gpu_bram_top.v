`timescale 1ns/1ns
`default_nettype none

// gpu_bram_top
// GPU 파이프라인 상위 통합
// 회전 제어 입력 연결
// 모드 선택 입력 연결
// 프레임 시작 펄스 생성
// 프레임 완료 기반 재렌더 반복
// 프레임 카운터 텍스트 출력 연결
// 프레임버퍼 스캔아웃 연결
// LCD 출력 신호 생성

module gpu_bram_top (
    // 시스템 클럭 입력
    // 시스템 리셋 입력

    input  wire        clk_sys,
    input  wire        reset_btn,

    // 회전 버튼 입력
    // 회전 방향 제어 입력

    input  wire        btn_left,
    input  wire        btn_right,
    input  wire        btn_up,
    input  wire        btn_down,

    // 모드 스위치 입력
    // 렌더링 경로 선택 입력

    input  wire [2:0]  sw_mode,

    // TFT LCD 출력 포트
    // 타이밍 및 RGB 출력

    output wire        LCD_PCLK,
    output wire        LCD_HSYNC,
    output wire        LCD_VSYNC,
    output wire        LCD_DE,
    output wire [7:0]  LCD_R,
    output wire [7:0]  LCD_G,
    output wire [7:0]  LCD_B,
    output wire        LCD_DISP,

    // Text LCD 문자열 출력
    // 모드 및 카운터 표시 데이터

    output wire [127:0] text_line1,
    output wire [127:0] text_line2
);

    // 픽셀 클럭 선택
    // LCD 출력 클럭 경로

    wire clk_pix = clk_sys;

    // 리셋 신호 정리
    // 내부 리셋 신호

    wire reset   = reset_btn;

    // 모드 선택 신호
    // 외부 스위치 전달

    wire [2:0] mode_sel = sw_mode;

    // 회전 파라미터 신호
    // sin/cos 출력 연결

    wire signed [15:0] cos_x, sin_x;
    wire signed [15:0] cos_y, sin_y;

    // GPU 프레임 완료 신호
    // 회전 업데이트 트리거

    wire gpu_frame_done;

    // 회전 제어 모듈
    // 버튼 입력 기반 회전 값 생성

    rot_ctrl u_rot (
        .clk        (clk_sys),
        .reset      (reset),
        .frame_done (gpu_frame_done),

        .btn_left   (btn_left),
        .btn_right  (btn_right),
        .btn_up     (btn_up),
        .btn_down   (btn_down),

        .cos_x      (cos_x),
        .sin_x      (sin_x),
        .cos_y      (cos_y),
        .sin_y      (sin_y)
    );

    // 내부 해상도 파라미터
    // 프레임버퍼 크기 정의

    localparam H_RES = 160;
    localparam V_RES = 120;

    // 프레임버퍼 읽기 인터페이스
    // 스캔아웃 모듈 연결

    wire        fb_rd_en_core;
    wire [31:0] fb_rd_addr_core;
    wire [23:0] fb_rd_data_core;

    // 프레임 시작 상태기계 레지스터
    // start_frame 펄스 생성용

    reg  [1:0] sf_state;
    reg        start_frame_reg;

    // 프레임 카운터
    // 텍스트 출력용 카운터

    wire [31:0] frame_counter_raw;

    // GPU 코어 모듈
    // 정점 처리 및 래스터 처리 및 프래그먼트 처리 연결
    // 프레임버퍼 읽기 포트 제공

    gpu_core_bram #(
        .H_RES(H_RES),
        .V_RES(V_RES)
    ) u_gpu (
        .clk         (clk_sys),
        .reset       (reset),

        .cos_x       (cos_x),
        .sin_x       (sin_x),
        .cos_y       (cos_y),
        .sin_y       (sin_y),

        .start_frame (start_frame_reg),
        .frame_done  (gpu_frame_done),

        .frame_counter_raw(frame_counter_raw),

        .mode_sel    (mode_sel),

        .fb_rd_en    (fb_rd_en_core),
        .fb_rd_addr  (fb_rd_addr_core),
        .fb_rd_data  (fb_rd_data_core)
    );

    // 프레임 시작 상태기계
    // 1클럭 start_frame 펄스 생성
    // frame_done 대기 후 반복

    localparam SF_IDLE      = 2'd0;
    localparam SF_PULSE     = 2'd1;
    localparam SF_WAIT_DONE = 2'd2;

    always @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            sf_state        <= SF_IDLE;
            start_frame_reg <= 1'b0;
        end else begin
            case (sf_state)
                SF_IDLE: begin
                    start_frame_reg <= 1'b1;
                    sf_state        <= SF_PULSE;
                end
                SF_PULSE: begin
                    start_frame_reg <= 1'b0;
                    sf_state        <= SF_WAIT_DONE;
                end
                SF_WAIT_DONE: begin
                    if (gpu_frame_done)
                        sf_state <= SF_IDLE;
                end
            endcase
        end
    end

    // 텍스트 문자열 생성 모듈
    // 모드 및 프레임 카운터 문자열 생성

    mode_text_gen u_text (
        .mode_sel         (mode_sel),
        .frame_counter_raw(frame_counter_raw),
        .line1_out        (text_line1),
        .line2_out        (text_line2)
    );

    // 프레임버퍼 스캔아웃 모듈
    // BRAM 프레임버퍼 기반 LCD 출력

    framebuffer_scanout_bram #(
        .H_RES (H_RES),
        .V_RES (V_RES)
    ) u_scan (
        .clk_pix    (clk_pix),
        .reset      (reset),
        .frame_done (gpu_frame_done),

        .fb_rd_en   (fb_rd_en_core),
        .fb_rd_addr (fb_rd_addr_core),
        .fb_rd_data (fb_rd_data_core),

        .LCD_PCLK   (LCD_PCLK),
        .LCD_HSYNC  (LCD_HSYNC),
        .LCD_VSYNC  (LCD_VSYNC),
        .LCD_DE     (LCD_DE),
        .LCD_R      (LCD_R),
        .LCD_G      (LCD_G),
        .LCD_B      (LCD_B),
        .LCD_DISP   (LCD_DISP)
    );

endmodule

`default_nettype wire
