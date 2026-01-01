`timescale 1ns/1ns
`default_nettype none

// mem_backend_bram
// BRAM 컬러버퍼 및 깊이버퍼 저장
// fragment 쓰기 및 읽기 인터페이스 제공
// scanout 읽기 인터페이스 제공
// 프레임 단위 버퍼 초기화 지원
// BRAM 접근 규칙 맞춘 동기 읽기 구조

module mem_backend_bram #(
    // 해상도 파라미터
    // 주소 폭 파라미터
    // 깊이 초기값 파라미터

    parameter integer H_RES      = 160,
    parameter integer V_RES      = 120,
    parameter integer ADDR_W     = 15,
    parameter [15:0] INIT_DEPTH  = 16'h7FFF
)(
    input  wire                 clk,
    input  wire                 reset,

    // 클리어 제어 입력
    // 클리어 상태 출력

    input  wire                 clear_start,
    output reg                  clear_busy,
    output reg                  clear_done,

    // 깊이 읽기 포트
    // depth_read_data 동기 출력

    input  wire                 depth_read_valid,
    input  wire [31:0]          depth_read_addr,
    output reg  [15:0]          depth_read_data,
    output wire                 depth_read_ready,

    // 깊이 쓰기 포트
    // depth_mem 갱신 입력

    input  wire                 depth_write_valid,
    input  wire [31:0]          depth_write_addr,
    input  wire [15:0]          depth_write_data,
    output wire                 depth_write_ready,

    // 색상 쓰기 포트
    // color_mem 갱신 입력

    input  wire                 color_write_valid,
    input  wire [31:0]          color_write_addr,
    input  wire [23:0]          color_write_data,
    output wire                 color_write_ready,

    // 스캔아웃 읽기 포트
    // color_mem 동기 읽기

    input  wire                 fb_rd_en,
    input  wire [31:0]          fb_rd_addr,
    output reg  [23:0]          fb_rd_data
);

    // 픽셀 수 계산
    // 메모리 깊이 계산

    localparam integer N_PIXELS  = H_RES * V_RES;
    localparam integer MEM_DEPTH = (1 << ADDR_W);

    // 주소 축소 신호
    // BRAM 주소 범위 매핑

    wire [ADDR_W-1:0] depth_raddr = depth_read_addr [ADDR_W-1:0];
    wire [ADDR_W-1:0] depth_waddr = depth_write_addr[ADDR_W-1:0];
    wire [ADDR_W-1:0] color_waddr = color_write_addr[ADDR_W-1:0];
    wire [ADDR_W-1:0] fb_raddr    = fb_rd_addr      [ADDR_W-1:0];

    // BRAM 배열 선언
    // 깊이버퍼 및 컬러버퍼 저장소

    (* ram_style = "block" *)
    reg [15:0] depth_mem [0:MEM_DEPTH-1];

    (* ram_style = "block" *)
    reg [23:0] color_mem [0:MEM_DEPTH-1];

    // ready 고정 신호
    // 1클럭 지연 모델 전제

    assign depth_read_ready  = 1'b1;
    assign depth_write_ready = 1'b1;
    assign color_write_ready = 1'b1;

    // 클리어 상태 정의
    // IDLE/RUN 구성

    localparam [1:0]
        CLR_IDLE = 2'd0,
        CLR_RUN  = 2'd1;

    // 클리어 상태 레지스터
    // 클리어 주소 카운터

    reg [1:0]        clr_state;
    reg [ADDR_W-1:0] clr_addr;

    // 클리어 범위 판정
    // 유효 픽셀 주소 범위

    wire clr_addr_in_range = (clr_addr < N_PIXELS[ADDR_W-1:0]);
    wire clr_active        = (clr_state == CLR_RUN) && clr_addr_in_range;

    // 클리어 상태기계
    // 주소 증가 및 완료 플래그 생성

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            clr_state  <= CLR_IDLE;
            clr_addr   <= {ADDR_W{1'b0}};
            clear_busy <= 1'b0;
            clear_done <= 1'b0;
        end else begin
            clear_done <= 1'b0;

            case (clr_state)
                CLR_IDLE: begin
                    clear_busy <= 1'b0;
                    if (clear_start) begin
                        clr_state  <= CLR_RUN;
                        clear_busy <= 1'b1;
                        clr_addr   <= {ADDR_W{1'b0}};
                    end
                end

                CLR_RUN: begin
                    clear_busy <= 1'b1;
                    if (clr_addr_in_range) begin
                        clr_addr <= clr_addr + 1'b1;
                    end else begin
                        clr_state  <= CLR_IDLE;
                        clear_busy <= 1'b0;
                        clear_done <= 1'b1;
                    end
                end

                default: begin
                    clr_state  <= CLR_IDLE;
                    clear_busy <= 1'b0;
                    clear_done <= 1'b0;
                end
            endcase
        end
    end

    // 깊이버퍼 쓰기 선택 신호
    // 클리어 우선 및 fragment 쓰기 선택

    wire              depth_we;
    wire [ADDR_W-1:0] depth_waddr_eff;
    wire [15:0]       depth_wdata_eff;

    assign depth_we        = clr_active | depth_write_valid;
    assign depth_waddr_eff = clr_active ? clr_addr   : depth_waddr;
    assign depth_wdata_eff = clr_active ? INIT_DEPTH : depth_write_data;

    // depth_mem 동기 쓰기 및 동기 읽기
    // fragment 읽기 지원

    always @(posedge clk) begin
        if (depth_we) begin
            depth_mem[depth_waddr_eff] <= depth_wdata_eff;
        end

        if (depth_read_valid) begin
            depth_read_data <= depth_mem[depth_raddr];
        end
    end

    // 컬러버퍼 쓰기 선택 신호
    // 클리어 우선 및 fragment 쓰기 선택

    wire              color_we;
    wire [ADDR_W-1:0] color_waddr_eff;
    wire [23:0]       color_wdata_eff;

    assign color_we        = clr_active | color_write_valid;
    assign color_waddr_eff = clr_active ? clr_addr   : color_waddr;
    assign color_wdata_eff = clr_active ? 24'h000000 : color_write_data;

    // color_mem 쓰기 포트
    // fragment 색상 기록

    always @(posedge clk) begin
        if (color_we) begin
            color_mem[color_waddr_eff] <= color_wdata_eff;
        end
    end

    // color_mem 읽기 포트
    // 스캔아웃 데이터 제공

    always @(posedge clk) begin
        if (fb_rd_en) begin
            fb_rd_data <= color_mem[fb_raddr];
        end
    end

    // 시뮬레이션 로그 출력
    // 픽셀 쓰기 이벤트 출력

`ifndef SYNTHESIS
    integer px, py;
    integer addr_lin;

    always @(posedge clk) begin
        if (color_write_valid) begin
            addr_lin = color_write_addr;
            px      = addr_lin % H_RES;
            py      = addr_lin / H_RES;

            $display("[PIXEL] x=%0d y=%0d RGB=(%0d,%0d,%0d) HEX=%06h @%0t",
                     px, py,
                     color_write_data[23:16],
                     color_write_data[15:8],
                     color_write_data[7:0],
                     color_write_data,
                     $time);
        end
    end
`endif

endmodule

`default_nettype wire
