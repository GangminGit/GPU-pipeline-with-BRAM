`timescale 1ns/1ns
`default_nettype none

// fragment_core_bram
// 프래그먼트 입력 수신
// 모드 기반 Z-test 및 색상 결정
// BRAM 깊이버퍼 읽기 및 갱신
// BRAM 컬러버퍼 기록
// Rasterizer 백프레셔 신호 생성

module fragment_core_bram #(
    // 속성 비트폭 정의
    // 좌표 비트폭 정의
    // 내부 해상도 정의

    parameter integer ATTR_W = 32,
    parameter integer X_W    = 8,
    parameter integer Y_W    = 7,
    parameter integer H_RES  = 160
)(
    input  wire                 clk,
    input  wire                 reset,

    // 렌더링 모드 입력
    // 처리 경로 선택

    input  wire [2:0]           mode_sel,

    // 프래그먼트 입력
    // 좌표, 색상, 깊이 전달

    input  wire                 frag_in_valid,
    input  wire [X_W-1:0]       frag_x,
    input  wire [Y_W-1:0]       frag_y,
    input  wire [ATTR_W-1:0]    frag_attr,
    input  wire signed [15:0]   frag_z,

    // 깊이버퍼 인터페이스
    // 깊이 읽기 및 기록 제어

    output reg                  depth_read_valid,
    output reg  [31:0]          depth_read_addr,
    input  wire [15:0]          depth_read_data,
    input  wire                 depth_read_ready,

    output reg                  depth_write_valid,
    output reg  [31:0]          depth_write_addr,
    output reg  [15:0]          depth_write_data,
    input  wire                 depth_write_ready,

    // 컬러버퍼 인터페이스
    // 색상 기록 제어

    output reg                  color_write_valid,
    output reg  [31:0]          color_write_addr,
    output reg  [23:0]          color_write_data,
    input  wire                 color_write_ready,

    // 동작 상태 출력
    // 입력 정지 요청 신호

    output reg                  busy
);

    // 모드 판별 신호
    // 모드별 처리 분기

    wire mode_wire     = (mode_sel == 3'd0);
    wire mode_fill_noz = (mode_sel == 3'd1);
    wire mode_fill_z   = (mode_sel == 3'd2);
    wire mode_bbox     = (mode_sel == 3'd3);
    wire mode_zvis     = (mode_sel == 3'd4);

    // 픽셀 주소 계산
    // (y * H_RES + x) 주소 생성

    wire [31:0] pixel_addr = (frag_y * H_RES) + frag_x;

    // 속성 RGB 추출 함수
    // RGB888 데이터 선택

    function [23:0] attr_to_rgb;
        input [ATTR_W-1:0] attr;
        begin
            attr_to_rgb = attr[23:0];
        end
    endfunction

    // 깊이 그레이 변환 함수
    // Z 시각화용 밝기 생성

    function [7:0] z_to_gray;
        input signed [15:0] z;
        integer g;
        begin
            g = (z + 16'sd256) * 255 / 512;
            if (g < 0)   g = 0;
            if (g > 255) g = 255;
            z_to_gray = g[7:0];
        end
    endfunction

    // 상태 정의
    // IDLE 및 ZREAD 구성

    localparam S_IDLE  = 2'd0;
    localparam S_ZREAD = 2'd1;

    // 상태 레지스터
    // 처리 단계 저장

    reg [1:0] state;

    // 입력 래치 레지스터
    // 주소, 깊이, 속성 보관

    reg [31:0]        latched_addr;
    reg signed [15:0] latched_z;
    reg [ATTR_W-1:0]  latched_attr;

    // 처리 상태기계
    // 입력 래치 및 버퍼 접근 제어
    // Z-test 수행 및 버퍼 갱신 제어

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state             <= S_IDLE;
            depth_read_valid  <= 1'b0;
            depth_write_valid <= 1'b0;
            color_write_valid <= 1'b0;
            busy              <= 1'b0;
        end else begin
            depth_read_valid  <= 1'b0;
            depth_write_valid <= 1'b0;
            color_write_valid <= 1'b0;
            busy              <= (state != S_IDLE);

            case (state)
                // 입력 수신 상태
                // 모드 기반 처리 경로 선택

                S_IDLE: begin
                    if (frag_in_valid) begin
                        latched_addr <= pixel_addr;
                        latched_z    <= frag_z;
                        latched_attr <= frag_attr;

                        if (mode_fill_z || mode_zvis) begin
                            depth_read_valid <= 1'b1;
                            depth_read_addr  <= pixel_addr;
                            state            <= S_ZREAD;
                        end else begin
                            color_write_valid <= 1'b1;
                            color_write_addr  <= pixel_addr;

                            if (mode_zvis) begin
                                color_write_data <= {
                                    z_to_gray(frag_z),
                                    z_to_gray(frag_z),
                                    z_to_gray(frag_z)
                                };
                            end else begin
                                color_write_data <= attr_to_rgb(frag_attr);
                            end
                        end
                    end
                end

                // 깊이 읽기 및 비교 상태
                // 서명 캐스팅 기반 깊이 비교
                // 조건 만족 시 깊이 및 색상 기록

                S_ZREAD: begin
                    if (latched_z < $signed(depth_read_data)) begin
                        depth_write_valid <= 1'b1;
                        depth_write_addr  <= latched_addr;
                        depth_write_data  <= latched_z[15:0];

                        color_write_valid <= 1'b1;
                        color_write_addr  <= latched_addr;

                        if (mode_zvis) begin
                            color_write_data <= {
                                z_to_gray(latched_z),
                                z_to_gray(latched_z),
                                z_to_gray(latched_z)
                            };
                        end else begin
                            color_write_data <= attr_to_rgb(latched_attr);
                        end
                    end
                    state <= S_IDLE;
                end

                // 예외 상태 복귀
                // 초기 상태 복귀

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
