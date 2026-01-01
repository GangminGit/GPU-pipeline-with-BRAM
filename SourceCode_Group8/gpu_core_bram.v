`timescale 1ns/1ns
`default_nettype none

// gpu_core_bram
// GPU 파이프라인 코어 통합
// 프레임 간격 제어 로직 포함
// 프레임 클리어 및 렌더 순서 제어
// cube → vertex → buffer → raster → fragment → BRAM 연결
// scanout 읽기 포트 제공
// frame_done 및 프레임 카운터 출력

module gpu_core_bram #(
    // 데이터 폭 파라미터
    // 해상도 파라미터
    // 프레임 간격 파라미터

    parameter integer VERT3D_W = 48,
    parameter integer VERT2D_W = 32,
    parameter integer ATTR_W   = 32,

    parameter integer H_RES    = 160,
    parameter integer V_RES    = 120,

    parameter integer X_W      = 8,
    parameter integer Y_W      = 7,

    parameter integer FRAME_GAP_CYCLES = 100_000
)(
    // 시스템 클럭 입력
    // 시스템 리셋 입력

    input  wire                 clk,
    input  wire                 reset,

    // 회전 파라미터 입력
    // vertex 변환 입력

    input  wire signed [15:0]   cos_x,
    input  wire signed [15:0]   sin_x,
    input  wire signed [15:0]   cos_y,
    input  wire signed [15:0]   sin_y,

    // 외부 프레임 시작 입력
    // 1클럭 시작 펄스

    input  wire                 start_frame,

    // 프레임 완료 출력
    // 프레임 처리 종료 펄스

    output reg                  frame_done,

    // 프레임 카운터 출력
    // 텍스트 출력용 카운터

    output reg  [31:0]          frame_counter_raw,

    // 모드 입력
    // 처리 경로 선택

    input  wire [2:0]           mode_sel,

    // 스캔아웃 읽기 포트
    // 프레임버퍼 데이터 제공

    input  wire                 fb_rd_en,
    input  wire [31:0]          fb_rd_addr,
    output wire [23:0]          fb_rd_data
);

    // 프레임 간격 카운터
    // 내부 프레임 시작 펄스 생성

    reg [31:0] gap_cnt;
    reg        start_frame_int;

    // 프레임 상태 정의
    // IDLE/CLEAR/DRAW 구성

    localparam [1:0] F_IDLE  = 2'd0;
    localparam [1:0] F_CLEAR = 2'd1;
    localparam [1:0] F_DRAW  = 2'd2;

    reg [1:0] frame_state;

    // 내부 프레임 시작 생성 로직
    // FRAME_GAP_CYCLES 기반 시작 펄스

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            gap_cnt         <= 32'd0;
            start_frame_int <= 1'b0;
        end else begin
            start_frame_int <= 1'b0;

            if (frame_done) begin
                gap_cnt <= 32'd0;
            end else if (frame_state == F_IDLE) begin
                if (gap_cnt < FRAME_GAP_CYCLES) begin
                    gap_cnt <= gap_cnt + 1'b1;
                end else begin
                    start_frame_int <= 1'b1;
                end
            end
        end
    end

    // 프레임 시작 펄스 결합
    // 외부 시작 및 내부 시작 OR 결합

    wire start_pulse = start_frame | start_frame_int;

    // 삼각형 생성 출력 신호
    // cube_tri_gen 출력 연결

    wire tri3d_valid;
    wire [3*VERT3D_W-1:0] tri3d;
    wire attr3d_valid;
    wire [ATTR_W-1:0] attr3d;
    wire cube_frame_done;
    wire cube_busy;

    // 렌더 시작 펄스
    // 파이프라인 start 신호

    reg  start_render;

    // 입력 준비 신호
    // cube 출력 진행 허용

    wire tri_in_ready;

    // cube_tri_gen 인스턴스
    // 3D 삼각형 및 색상 속성 생성

    cube_tri_gen #(
        .VERT3D_W(VERT3D_W),
        .ATTR_W  (ATTR_W),
        .NUM_TRIS(12)
    ) u_cube (
        .clk              (clk),
        .reset            (reset),
        .start            (start_render),
        .mode_sel         (mode_sel),
        .tri_ready        (tri_in_ready),
        .tri_vert3d_valid (tri3d_valid),
        .tri_vert3d       (tri3d),
        .attr_valid       (attr3d_valid),
        .attr_out         (attr3d),
        .frame_done       (cube_frame_done),
        .busy             (cube_busy)
    );

    // vertex_core 출력 신호
    // 2D 삼각형 및 깊이 연결

    wire tri2d_valid;
    wire [3*VERT2D_W-1:0] tri2d;
    wire attr2d_valid;
    wire [ATTR_W-1:0] attr2d;
    wire signed [15:0] tri_z_flat;
    wire vtx_busy;

    // vertex_core 인스턴스
    // 회전 및 투영 변환 수행

    vertex_core #(
        .VERT3D_W   (VERT3D_W),
        .VERT2D_W   (VERT2D_W),
        .ATTR_W     (ATTR_W),
        .SCREEN_W   (H_RES),
        .SCREEN_H   (V_RES),
        .SCALE_SHIFT(3)
    ) u_vtx (
        .clk              (clk),
        .reset            (reset),
        .start            (start_render),
        .mode_sel         (mode_sel),
        .cos_x            (cos_x),
        .sin_x            (sin_x),
        .cos_y            (cos_y),
        .sin_y            (sin_y),
        .tri_vert3d_valid (tri3d_valid),
        .tri_vert3d       (tri3d),
        .attr_in_valid    (attr3d_valid),
        .attr_in          (attr3d),
        .tri_vert2d_valid (tri2d_valid),
        .tri_vert2d       (tri2d),
        .attr_out_valid   (attr2d_valid),
        .attr_out         (attr2d),
        .tri_z_flat       (tri_z_flat),
        .busy             (vtx_busy)
    );

    // 삼각형 버퍼 레지스터
    // 1개 삼각형 임시 저장

    reg tri_buf_valid;
    reg [3*VERT2D_W-1:0] tri_buf;

    // 속성 및 깊이 버퍼
    // tri_buf 동기 저장

    reg [ATTR_W-1:0] attr_buf;
    reg signed [15:0] z_buf;

    // in-flight 보호 플래그
    // 3D 입력과 2D 출력 동기 보호

    reg pending_3d;

    // rasterizer 수신 가능 신호
    // tri_buf pop 조건

    wire rast_can_take_tri;

    // 버퍼 pop/push 신호
    // tri_buf 갱신 제어

    wire pop  = rast_can_take_tri && tri_buf_valid;
    wire push = tri2d_valid && (~tri_buf_valid || pop);

    // cube 입력 진행 허용 신호
    // pending 및 버퍼 상태 기반 허용

    assign tri_in_ready = (~pending_3d) && (~tri_buf_valid || pop);

    // 1-entry 버퍼 동작 로직
    // tri2d, attr, z 저장

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            tri_buf_valid <= 1'b0;
            tri_buf       <= {3*VERT2D_W{1'b0}};
            attr_buf      <= {ATTR_W{1'b0}};
            z_buf         <= 16'sd0;
            pending_3d    <= 1'b0;
        end else begin
            if (tri3d_valid) pending_3d <= 1'b1;
            if (tri2d_valid) pending_3d <= 1'b0;

            case ({push,pop})
                2'b01: begin
                    tri_buf_valid <= 1'b0;
                end
                2'b10,
                2'b11: begin
                    tri_buf_valid <= 1'b1;
                    tri_buf       <= tri2d;
                    attr_buf      <= attr2d;
                    z_buf         <= tri_z_flat;
                end
                default: begin
                    // 유지 동작
                end
            endcase
        end
    end

    // rasterizer 출력 신호
    // 프래그먼트 스트림 출력

    wire               frag_valid;
    wire [X_W-1:0]     frag_x;
    wire [Y_W-1:0]     frag_y;
    wire [ATTR_W-1:0]  frag_attr;
    wire signed [15:0] frag_z;
    wire               rast_busy;

    // fragment 처리 상태 신호
    // rasterizer 흐름 제어

    wire frag_busy;
    wire frag_ready = ~frag_busy;

    // rasterizer 인스턴스
    // 삼각형 픽셀 분해 수행

    rasterizer #(
        .VERT_W    (VERT2D_W),
        .ATTR_W    (ATTR_W),
        .X_W       (X_W),
        .Y_W       (Y_W),
        .H_RES     (H_RES),
        .V_RES     (V_RES),
        .FRAC_BITS (0)
    ) u_rast (
        .clk_sys        (clk),
        .reset          (reset),
        .start          (start_render),
        .mode_sel       (mode_sel),

        .tri_vert_valid (tri_buf_valid),
        .tri_vert       (tri_buf),

        .attr_in_valid  (tri_buf_valid),
        .attr_in        (attr_buf),

        .tri_z_flat     (z_buf),

        .frag_ready     (frag_ready),

        .frag_valid     (frag_valid),
        .frag_x         (frag_x),
        .frag_y         (frag_y),
        .frag_attr      (frag_attr),
        .frag_z         (frag_z),
        .busy           (rast_busy),

        .tri_ready      (rast_can_take_tri)
    );

    // 깊이/색상 버퍼 인터페이스
    // fragment_core 및 mem_backend 연결

    wire             depth_read_valid;
    wire [31:0]      depth_read_addr;
    wire [15:0]      depth_read_data;
    wire             depth_read_ready;

    wire             depth_write_valid;
    wire [31:0]      depth_write_addr;
    wire [15:0]      depth_write_data;
    wire             depth_write_ready;

    wire             color_write_valid;
    wire [31:0]      color_write_addr;
    wire [23:0]      color_write_data;
    wire             color_write_ready;

    wire frag_busy_wire;

    // fragment_core_bram 인스턴스
    // Z 비교 및 버퍼 갱신 제어

    fragment_core_bram #(
        .ATTR_W (ATTR_W),
        .X_W    (X_W),
        .Y_W    (Y_W),
        .H_RES  (H_RES)
    ) u_frag (
        .clk              (clk),
        .reset            (reset),
        .mode_sel         (mode_sel),

        .frag_in_valid    (frag_valid),
        .frag_x           (frag_x),
        .frag_y           (frag_y),
        .frag_attr        (frag_attr),
        .frag_z           (frag_z),

        .depth_read_valid (depth_read_valid),
        .depth_read_addr  (depth_read_addr),
        .depth_read_data  (depth_read_data),
        .depth_read_ready (depth_read_ready),

        .depth_write_valid(depth_write_valid),
        .depth_write_addr (depth_write_addr),
        .depth_write_data (depth_write_data),
        .depth_write_ready(depth_write_ready),

        .color_write_valid(color_write_valid),
        .color_write_addr (color_write_addr),
        .color_write_data (color_write_data),
        .color_write_ready(color_write_ready),

        .busy             (frag_busy_wire)
    );

    // fragment busy 연결
    // rasterizer 흐름 제어 입력

    assign frag_busy = frag_busy_wire;

    // clear 제어 신호
    // 프레임 시작 시 버퍼 초기화

    wire clear_busy;
    wire clear_done;
    reg  clear_start;

    // BRAM 메모리 백엔드
    // 깊이버퍼 및 컬러버퍼 저장
    // clear 동작 수행
    // scanout 읽기 제공

    mem_backend_bram #(
        .H_RES     (H_RES),
        .V_RES     (V_RES),
        .ADDR_W    (15),
        .INIT_DEPTH(16'h7FFF)
    ) u_mem (
        .clk              (clk),
        .reset            (reset),

        .clear_start      (clear_start),
        .clear_busy       (clear_busy),
        .clear_done       (clear_done),

        .depth_read_valid (depth_read_valid),
        .depth_read_addr  (depth_read_addr),
        .depth_read_data  (depth_read_data),
        .depth_read_ready (depth_read_ready),

        .depth_write_valid(depth_write_valid),
        .depth_write_addr (depth_write_addr),
        .depth_write_data (depth_write_data),
        .depth_write_ready(depth_write_ready),

        .color_write_valid(color_write_valid),
        .color_write_addr (color_write_addr),
        .color_write_data (color_write_data),
        .color_write_ready(color_write_ready),

        .fb_rd_en         (fb_rd_en),
        .fb_rd_addr       (fb_rd_addr),
        .fb_rd_data       (fb_rd_data)
    );

    // 프레임 busy 종합 신호
    // 파이프라인 동작 여부 판단

    wire any_busy = cube_busy | vtx_busy | rast_busy | frag_busy;

    // cube 완료 래치
    // 파이프라인 배출 완료 확인

    reg  cube_done_seen;

    // 프레임 상태
    // IDLE → CLEAR → DRAW 순서 제어
    // clear_start 및 start_render 생성
    // frame_done 생성
    // frame_counter 증가

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            frame_state       <= F_IDLE;
            clear_start       <= 1'b0;
            start_render      <= 1'b0;
            frame_done        <= 1'b0;
            frame_counter_raw <= 32'd0;
            cube_done_seen    <= 1'b0;
        end else begin
            clear_start  <= 1'b0;
            start_render <= 1'b0;
            frame_done   <= 1'b0;

            if (any_busy)
                frame_counter_raw <= frame_counter_raw + 1'b1;

            case (frame_state)
                F_IDLE:  cube_done_seen <= 1'b0;
                F_CLEAR: if (clear_done && !clear_busy) cube_done_seen <= 1'b0;
                F_DRAW:  if (cube_frame_done) cube_done_seen <= 1'b1;
                default: cube_done_seen <= 1'b0;
            endcase

            case (frame_state)
                F_IDLE: begin
                    if (start_pulse) begin
                        clear_start <= 1'b1;
                        frame_state <= F_CLEAR;
                    end
                end

                F_CLEAR: begin
                    if (clear_done && !clear_busy) begin
                        start_render <= 1'b1;
                        frame_state  <= F_DRAW;
                    end
                end

                F_DRAW: begin
                    if (cube_done_seen && !any_busy) begin
                        frame_done  <= 1'b1;
                        frame_state <= F_IDLE;
                    end
                end

                default: frame_state <= F_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
