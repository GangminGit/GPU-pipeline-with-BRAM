`timescale 1ns/1ns
`default_nettype none

// vertex_core
// 3D 삼각형 입력 분해
// Q1.15 고정소수점 곱셈 제공
// Y축 회전 좌표 변환
// X축 회전 좌표 변환
// 화면 좌표 변환 및 중심 이동
// 삼각형 평균 Z 계산
// 2D 삼각형 및 속성 출력 생성
// vertex 변환 단계 담당

module vertex_core #(
    // 정점 데이터 폭 파라미터
    // 속성 데이터 폭 파라미터
    // 화면 해상도 파라미터
    // 스케일 시프트 파라미터

    parameter integer VERT3D_W    = 48,
    parameter integer VERT2D_W    = 32,
    parameter integer ATTR_W      = 32,
    parameter integer SCREEN_W    = 160,
    parameter integer SCREEN_H    = 120,
    parameter integer SCALE_SHIFT = 3
)(
    // 클럭 입력
    // 리셋 입력

    input  wire clk,
    input  wire reset,

    // 호환용 입력
    input  wire        start,
    input  wire [2:0]  mode_sel,

    // 회전 파라미터 입력
    // Q1.15 sin/cos 입력

    input  wire signed [15:0] cos_x,
    input  wire signed [15:0] sin_x,
    input  wire signed [15:0] cos_y,
    input  wire signed [15:0] sin_y,

    // 3D 삼각형 입력
    // 정점 및 속성 입력

    input  wire                  tri_vert3d_valid,
    input  wire [3*VERT3D_W-1:0] tri_vert3d,
    input  wire                  attr_in_valid,
    input  wire [ATTR_W-1:0]     attr_in,

    // 2D 삼각형 출력
    // 정점 및 속성 출력
    // 평균 Z 출력

    output reg                  tri_vert2d_valid,
    output reg [3*VERT2D_W-1:0] tri_vert2d,
    output reg                  attr_out_valid,
    output reg [ATTR_W-1:0]     attr_out,
    output reg  signed [15:0]   tri_z_flat,
    output reg                  busy
);

    // 입력 정점 분해
    // {z,y,x} 추출

    wire signed [15:0] x0 = tri_vert3d[0*VERT3D_W +: 16];
    wire signed [15:0] y0 = tri_vert3d[0*VERT3D_W +16 +: 16];
    wire signed [15:0] z0 = tri_vert3d[0*VERT3D_W +32 +: 16];

    wire signed [15:0] x1 = tri_vert3d[1*VERT3D_W +: 16];
    wire signed [15:0] y1 = tri_vert3d[1*VERT3D_W +16 +: 16];
    wire signed [15:0] z1 = tri_vert3d[1*VERT3D_W +32 +: 16];

    wire signed [15:0] x2 = tri_vert3d[2*VERT3D_W +: 16];
    wire signed [15:0] y2 = tri_vert3d[2*VERT3D_W +16 +: 16];
    wire signed [15:0] z2 = tri_vert3d[2*VERT3D_W +32 +: 16];

    // 고정소수점 곱셈 함수
    // Q1.15 곱셈 결과 생성

    function signed [15:0] qmul;
        input signed [15:0] a, b;
        reg   signed [31:0] m;
        begin
            m    = a * b;
            qmul = m >>> 15;
        end
    endfunction

    // Y축 회전 계산
    // x/z 성분 변환

    wire signed [15:0] x0y = qmul(x0, cos_y) + qmul(z0, sin_y);
    wire signed [15:0] z0y = qmul(z0, cos_y) - qmul(x0, sin_y);

    wire signed [15:0] x1y = qmul(x1, cos_y) + qmul(z1, sin_y);
    wire signed [15:0] z1y = qmul(z1, cos_y) - qmul(x1, sin_y);

    wire signed [15:0] x2y = qmul(x2, cos_y) + qmul(z2, sin_y);
    wire signed [15:0] z2y = qmul(z2, cos_y) - qmul(x2, sin_y);

    // X축 회전 계산
    // y/z 성분 변환

    wire signed [15:0] y0x = qmul(y0, cos_x) - qmul(z0y, sin_x);
    wire signed [15:0] z0x = qmul(y0, sin_x) + qmul(z0y, cos_x);

    wire signed [15:0] y1x = qmul(y1, cos_x) - qmul(z1y, sin_x);
    wire signed [15:0] z1x = qmul(y1, sin_x) + qmul(z1y, cos_x);

    wire signed [15:0] y2x = qmul(y2, cos_x) - qmul(z2y, sin_x);
    wire signed [15:0] z2x = qmul(y2, sin_x) + qmul(z2y, cos_x);

    // 화면 중심 상수
    // 출력 중심 이동 기준

    localparam signed [15:0] CX = SCREEN_W/2;
    localparam signed [15:0] CY = SCREEN_H/2;

    // 화면 X 변환 함수
    // 스케일 및 중심 이동

    function signed [15:0] to_screen_x;
        input signed [15:0] x;
        begin
            to_screen_x = (x >>> SCALE_SHIFT) + CX;
        end
    endfunction

    // 화면 Y 변환 함수
    // 스케일 및 중심 이동

    function signed [15:0] to_screen_y;
        input signed [15:0] y;
        begin
            to_screen_y = (y >>> SCALE_SHIFT) + CY;
        end
    endfunction

    // 화면 좌표 생성
    // 2D 정점 좌표 생성

    wire signed [15:0] sx0 = to_screen_x(x0y);
    wire signed [15:0] sy0 = to_screen_y(y0x);

    wire signed [15:0] sx1 = to_screen_x(x1y);
    wire signed [15:0] sy1 = to_screen_y(y1x);

    wire signed [15:0] sx2 = to_screen_x(x2y);
    wire signed [15:0] sy2 = to_screen_y(y2x);

    // 평균 Z 계산
    // depth 입력 생성

    wire signed [15:0] z_avg = (z0x + z1x + z2x) / 3;

    // 출력 레지스터 로직
    // valid 펄스 출력
    // 속성 전달
    // debug 출력 포함

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            tri_vert2d_valid <= 1'b0;
            tri_vert2d       <= {3*VERT2D_W{1'b0}};
            attr_out_valid   <= 1'b0;
            attr_out         <= {ATTR_W{1'b0}};
            tri_z_flat       <= 16'sd0;
            busy             <= 1'b0;
        end else begin
            tri_vert2d_valid <= 1'b0;
            attr_out_valid   <= 1'b0;

            if (tri_vert3d_valid) begin
                busy <= 1'b1;

                tri_vert2d <= {
                    sy2, sx2,
                    sy1, sx1,
                    sy0, sx0
                };
                tri_vert2d_valid <= 1'b1;

                attr_out       <= attr_in;
                attr_out_valid <= attr_in_valid;

                tri_z_flat <= z_avg;

                $display("tri3d: v0=(%0d,%0d,%0d) v1=(%0d,%0d,%0d) v2=(%0d,%0d,%0d)",
                         x0, y0, z0,
                         x1, y1, z1,
                         x2, y2, z2);

                $display("tri2d: v0=(%0d,%0d) v1=(%0d,%0d) v2=(%0d,%0d)",
                         sx0, sy0,
                         sx1, sy1,
                         sx2, sy2);
            end else begin
                busy <= 1'b0;
            end
        end
    end

endmodule

`default_nettype wire
