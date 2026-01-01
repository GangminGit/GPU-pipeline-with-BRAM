`timescale 1ns/1ns
`default_nettype none

// text_lcd_ctrl
// HD44780 16x2 문자 LCD 제어
// line1, line2 문자열 출력
// 초기화 시퀀스 및 주기적 갱신 담당

module text_lcd_ctrl (
    // 시스템 클럭 입력
    // 1 MHz 기준 타이밍

    input  wire        clk,
    input  wire        reset,

    // 표시 문자열 입력
    // 16문자 x 2라인 데이터

    input  wire [127:0] line1,
    input  wire [127:0] line2,

    // LCD 제어 신호 출력
    // RS/RW/E 및 데이터 버스 출력

    output reg         LCD_RS,
    output reg         LCD_RW,
    output reg         LCD_E,
    output reg  [7:0]  LCD_DB
);

    // 타이밍 상수 정의
    // 명령 실행 및 초기 대기 시간 정의

    localparam integer T_POWERON = 50000;
    localparam integer T_EXEC    = 50;
    localparam integer T_CLEAR   = 2000;
    localparam integer T_E_PULSE = 1;

    // FSM 상태 정의
    // 초기화 및 라인 출력 순서 정의

    localparam [3:0]
        S_POWERON   = 0,
        S_FUNCSET   = 1,
        S_DISPCTRL  = 2,
        S_ENTRYMODE = 3,
        S_CLEAR     = 4,
        S_SET_L1    = 5,
        S_WRITE_L1  = 6,
        S_SET_L2    = 7,
        S_WRITE_L2  = 8;

    // 상태 레지스터
    // LCD 동작 단계 저장

    reg [3:0] state;

    // 대기 카운터
    // 명령 처리 시간 보장

    reg [15:0] wait_cnt;

    // 문자 인덱스
    // 16문자 순차 출력 제어

    reg [4:0]  idx;

    // E 펄스 요청 플래그
    // 데이터/명령 래치 트리거

    reg e_req;

    // E 펄스 상태
    // E high/low 시퀀스 생성

    reg [1:0] e_state;

    // E 펄스 생성 로직
    // LCD_E 토글 제어

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            LCD_E   <= 1'b0;
            e_state <= 2'd0;
        end else begin
            case (e_state)
                2'd0: begin
                    if (e_req) begin
                        LCD_E   <= 1'b1;
                        e_state <= 2'd1;
                    end
                end
                2'd1: begin
                    LCD_E   <= 1'b1;
                    e_state <= 2'd2;
                end
                2'd2: begin
                    LCD_E   <= 1'b0;
                    e_state <= 2'd0;
                end
            endcase
        end
    end

    // 메인 FSM 로직
    // 초기화 명령 전송 및 문자열 반복 출력

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state    <= S_POWERON;
            wait_cnt <= T_POWERON;
            LCD_RS   <= 1'b0;
            LCD_RW   <= 1'b0;
            LCD_DB   <= 8'h00;
            e_req    <= 1'b0;
            idx      <= 5'd0;
        end else begin
            e_req <= 1'b0;

            // 명령 실행 대기 처리
            if (wait_cnt != 0) begin
                wait_cnt <= wait_cnt - 1;
            end else begin
                case (state)

                    // 초기 대기 완료 상태
                    // 초기화 시퀀스 시작

                    S_POWERON: begin
                        LCD_RS   <= 1'b0;
                        LCD_RW   <= 1'b0;
                        LCD_DB   <= 8'h38;
                        e_req    <= 1'b1;
                        wait_cnt <= T_EXEC;
                        state    <= S_DISPCTRL;
                    end

                    // 디스플레이 제어 명령 상태
                    // 표시 ON 설정

                    S_DISPCTRL: begin
                        LCD_RS   <= 1'b0;
                        LCD_RW   <= 1'b0;
                        LCD_DB   <= 8'h0C;
                        e_req    <= 1'b1;
                        wait_cnt <= T_EXEC;
                        state    <= S_ENTRYMODE;
                    end

                    // 엔트리 모드 설정 상태
                    // 커서 이동 방향 설정

                    S_ENTRYMODE: begin
                        LCD_RS   <= 1'b0;
                        LCD_RW   <= 1'b0;
                        LCD_DB   <= 8'h06;
                        e_req    <= 1'b1;
                        wait_cnt <= T_EXEC;
                        state    <= S_CLEAR;
                    end

                    // 화면 초기화 상태
                    // DDRAM 클리어 수행

                    S_CLEAR: begin
                        LCD_RS   <= 1'b0;
                        LCD_RW   <= 1'b0;
                        LCD_DB   <= 8'h01;
                        e_req    <= 1'b1;
                        wait_cnt <= T_CLEAR;
                        state    <= S_SET_L1;
                    end

                    // 라인1 주소 설정 상태
                    // DDRAM 라인1 시작 주소 설정

                    S_SET_L1: begin
                        LCD_RS   <= 1'b0;
                        LCD_RW   <= 1'b0;
                        LCD_DB   <= 8'h80;
                        e_req    <= 1'b1;
                        wait_cnt <= T_EXEC;
                        idx      <= 5'd0;
                        state    <= S_WRITE_L1;
                    end

                    // 라인1 문자 출력 상태
                    // line1 16문자 순차 전송

                    S_WRITE_L1: begin
                        LCD_RS   <= 1'b1;
                        LCD_RW   <= 1'b0;
                        LCD_DB   <= line1[idx*8 +: 8];
                        e_req    <= 1'b1;
                        wait_cnt <= T_EXEC;
                        idx      <= idx + 1;
                        if (idx == 5'd15)
                            state <= S_SET_L2;
                        else
                            state <= S_WRITE_L1;
                    end

                    // 라인2 주소 설정 상태
                    // DDRAM 라인2 시작 주소 설정

                    S_SET_L2: begin
                        LCD_RS   <= 1'b0;
                        LCD_RW   <= 1'b0;
                        LCD_DB   <= 8'hC0;
                        e_req    <= 1'b1;
                        wait_cnt <= T_EXEC;
                        idx      <= 5'd0;
                        state    <= S_WRITE_L2;
                    end

                    // 라인2 문자 출력 상태
                    // line2 16문자 순차 전송

                    S_WRITE_L2: begin
                        LCD_RS   <= 1'b1;
                        LCD_RW   <= 1'b0;
                        LCD_DB   <= line2[idx*8 +: 8];
                        e_req    <= 1'b1;
                        wait_cnt <= T_EXEC;
                        idx      <= idx + 1;
                        if (idx == 5'd15)
                            state <= S_SET_L1;
                        else
                            state <= S_WRITE_L2;
                    end

                    // 예외 상태 처리
                    // 초기 상태 복귀

                    default: begin
                        state    <= S_POWERON;
                        wait_cnt <= T_POWERON;
                    end
                endcase
            end
        end
    end

endmodule

`default_nettype wire
