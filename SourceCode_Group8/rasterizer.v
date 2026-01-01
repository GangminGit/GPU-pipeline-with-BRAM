`timescale 1ns/1ns
`default_nettype none

// rasterizer
// 삼각형 입력 래치
// Bounding Box 계산
// Edge Function 기반 내부 판정
// Wireframe 에지 판정
// 픽셀 좌표 순회 및 프래그먼트 출력
// frag_ready 기반 출력 제어
// tri_ready 기반 입력 수락 제어
// Raster 단계 담당

module rasterizer #(
    // 정점 데이터 폭 파라미터
    // 속성 데이터 폭 파라미터
    // 좌표 비트폭 파라미터
    // 해상도 파라미터

    parameter integer VERT_W    = 32,
    parameter integer ATTR_W    = 32,
    parameter integer X_W       = 8,
    parameter integer Y_W       = 7,
    parameter integer H_RES     = 160,
    parameter integer V_RES     = 120,
    parameter integer FRAC_BITS = 0
)(
    // 시스템 클럭 입력
    // 시스템 리셋 입력

    input  wire clk_sys,
    input  wire reset,

    // 시작 입력
    // 호환용 입력

    input  wire        start,
    input  wire [2:0]  mode_sel,

    // 삼각형 입력
    // 정점 및 속성 입력

    input  wire                  tri_vert_valid,
    input  wire [3*VERT_W-1:0]   tri_vert,
    input  wire                  attr_in_valid,
    input  wire [ATTR_W-1:0]     attr_in,
    input  wire signed [15:0]    tri_z_flat,

    // 프래그먼트 수락 입력
    // backpressure 입력

    input  wire                  frag_ready,

    // 프래그먼트 출력
    // 좌표, 속성, 깊이 출력

    output reg                   frag_valid,
    output reg [X_W-1:0]         frag_x,
    output reg [Y_W-1:0]         frag_y,
    output reg [ATTR_W-1:0]      frag_attr,
    output reg signed [15:0]     frag_z,
    output reg                   busy,

    // 삼각형 수락 출력
    // 입력 준비 상태 출력

    output wire                  tri_ready
);

    // 모드 상수
    // wireframe 및 bbox 모드

    localparam [2:0] MODE_WIREFRAME = 3'd0;
    localparam [2:0] MODE_BBOX_ONLY = 3'd3;

    // 모드 판별 신호
    // 처리 분기 신호

    wire wireframe_mode = (mode_sel == MODE_WIREFRAME);
    wire bbox_mode      = (mode_sel == MODE_BBOX_ONLY);

    // 정점 래치 레지스터
    // 입력 삼각형 저장

    reg signed [15:0] x0,y0,x1,y1,x2,y2;

    // 속성 래치 레지스터
    // 프래그먼트 출력 속성 저장

    reg [ATTR_W-1:0]  attr_latched;

    // 깊이 래치 레지스터
    // 프래그먼트 출력 깊이 저장

    reg signed [15:0] z_latched;

    // Bounding Box 레지스터
    // 탐색 범위 저장

    integer min_x, max_x, min_y, max_y;

    // 현재 스캔 좌표
    // 픽셀 순회 좌표

    integer cur_x, cur_y;

    // 면적 값
    // 퇴화 판정용 값

    reg signed [31:0] area2;
    reg degenerate;

    // 상태 정의
    // IDLE/SETUP/SCAN 구성

    localparam [1:0] S_IDLE  = 2'd0;
    localparam [1:0] S_SETUP = 2'd1;
    localparam [1:0] S_SCAN  = 2'd2;

    reg [1:0] state, next_state;

    // 내부 판정 함수
    // winding 무관 내부 판정

    function automatic inside_tri;
        input integer px, py;
        input signed [15:0] ax,ay,bx,by,cx,cy;
        reg signed [31:0] e0,e1,e2;
    begin
        e0 = (px-ax)*(by-ay) - (py-ay)*(bx-ax);
        e1 = (px-bx)*(cy-by) - (py-by)*(cx-bx);
        e2 = (px-cx)*(ay-cy) - (py-cy)*(ax-cx);

        inside_tri =
            ((e0 >= 0) && (e1 >= 0) && (e2 >= 0)) ||
            ((e0 <= 0) && (e1 <= 0) && (e2 <= 0));
    end
    endfunction

    // 내부 판정 신호
    // 중심 및 주변 판정

    wire inside_center_w;
    wire edge_center_w;

    wire inside_L, inside_R, inside_U, inside_D;

    // 중심 판정 선택
    // degenerate 및 bbox 모드 처리

    assign inside_center_w =
        degenerate ? (wireframe_mode ? 1'b1 : 1'b0) :
        bbox_mode  ? 1'b1 :
        inside_tri(cur_x, cur_y, x0,y0,x1,y1,x2,y2);

    // 주변 판정 신호
    // 에지 판정 보조

    assign inside_L = inside_tri(cur_x-1, cur_y  , x0,y0,x1,y1,x2,y2);
    assign inside_R = inside_tri(cur_x+1, cur_y  , x0,y0,x1,y1,x2,y2);
    assign inside_U = inside_tri(cur_x  , cur_y-1, x0,y0,x1,y1,x2,y2);
    assign inside_D = inside_tri(cur_x  , cur_y+1, x0,y0,x1,y1,x2,y2);

    // 에지 판정 신호
    // wireframe 모드 출력 조건

    assign edge_center_w =
        wireframe_mode &&
        inside_center_w &&
        (!inside_L || !inside_R || !inside_U || !inside_D);

    // 다음 상태 로직
    // tri_vert_valid 및 스캔 종료 조건

    always @* begin
        next_state = state;
        case (state)
            S_IDLE  : if (tri_vert_valid) next_state = S_SETUP;
            S_SETUP :                     next_state = S_SCAN;
            S_SCAN  : if (cur_y > max_y)  next_state = S_IDLE;
            default :                     next_state = S_IDLE;
        endcase
    end

    // 임시 계산 변수
    // bbox 및 면적 계산용

    integer minx_t, maxx_t, miny_t, maxy_t;
    integer area2_t;

    // 메인 상태기계
    // 입력 래치, bbox 계산, 좌표 순회, 프래그먼트 출력

    always @(posedge clk_sys or posedge reset) begin
        if (reset) begin
            state      <= S_IDLE;
            frag_valid <= 1'b0;
            busy       <= 1'b0;

            frag_x     <= {X_W{1'b0}};
            frag_y     <= {Y_W{1'b0}};
            frag_attr  <= {ATTR_W{1'b0}};
            frag_z     <= 16'sd0;

            x0 <= 0; y0 <= 0; x1 <= 0; y1 <= 0; x2 <= 0; y2 <= 0;
            attr_latched <= 0;
            z_latched    <= 0;

            area2      <= 0;
            degenerate <= 1'b0;

            min_x <= 0; max_x <= -1;
            min_y <= 0; max_y <= -1;
            cur_x <= 0; cur_y <= 0;

        end else begin
            state      <= next_state;
            frag_valid <= 1'b0;
            busy       <= (next_state != S_IDLE);

            case (state)
                // 입력 수신 상태
                // 정점 및 속성 래치

                S_IDLE: begin
                    if (tri_vert_valid) begin
                        x0 <= tri_vert[15:0];   y0 <= tri_vert[31:16];
                        x1 <= tri_vert[47:32];  y1 <= tri_vert[63:48];
                        x2 <= tri_vert[79:64];  y2 <= tri_vert[95:80];

                        attr_latched <= attr_in;
                        z_latched    <= tri_z_flat;
                    end
                end

                // 설정 상태
                // 면적 및 bbox 계산
                // 화면 범위 클램프

                S_SETUP: begin
                    area2_t = (x1-x0)*(y2-y0) - (y1-y0)*(x2-x0);
                    degenerate <= (area2_t == 0);
                    area2 <= area2_t;

                    minx_t = x0; maxx_t = x0;
                    if (x1 < minx_t) minx_t = x1;
                    if (x2 < minx_t) minx_t = x2;
                    if (x1 > maxx_t) maxx_t = x1;
                    if (x2 > maxx_t) maxx_t = x2;

                    miny_t = y0; maxy_t = y0;
                    if (y1 < miny_t) miny_t = y1;
                    if (y2 < miny_t) miny_t = y2;
                    if (y1 > maxy_t) maxy_t = y1;
                    if (y2 > maxy_t) maxy_t = y2;

                    if (minx_t < 0)      minx_t = 0;
                    if (miny_t < 0)      miny_t = 0;
                    if (maxx_t >= H_RES) maxx_t = H_RES-1;
                    if (maxy_t >= V_RES) maxy_t = V_RES-1;

                    min_x <= minx_t; max_x <= maxx_t;
                    min_y <= miny_t; max_y <= maxy_t;
                    cur_x <= minx_t; cur_y <= miny_t;
                end

                // 스캔 상태
                // 좌표 순회 및 프래그먼트 출력

                S_SCAN: begin
                    if (cur_y > max_y) begin
                        // 종료 상태
                    end else if (frag_ready) begin
                        if (wireframe_mode) begin
                            if (edge_center_w) begin
                                frag_valid <= 1'b1;
                                frag_x     <= cur_x[X_W-1:0];
                                frag_y     <= cur_y[Y_W-1:0];
                                frag_attr  <= attr_latched;
                                frag_z     <= z_latched;
                            end
                        end else begin
                            if (inside_center_w) begin
                                frag_valid <= 1'b1;
                                frag_x     <= cur_x[X_W-1:0];
                                frag_y     <= cur_y[Y_W-1:0];
                                frag_attr  <= attr_latched;
                                frag_z     <= z_latched;
                            end
                        end

                        if (cur_x >= max_x) begin
                            cur_x <= min_x;
                            cur_y <= cur_y + 1;
                        end else begin
                            cur_x <= cur_x + 1;
                        end
                    end
                end
            endcase
        end
    end

    // 입력 수락 신호
    // IDLE 상태에서만 수락

    assign tri_ready = (state == S_IDLE);

endmodule

`default_nettype wire
