`timescale 1ns/1ns
`default_nettype none

// cube_tri_gen
// 큐브 삼각형 데이터 생성
// 12개 삼각형 순차 출력
// tri_ready 기반 출력 진행 제어
// 프레임 시작 및 완료 신호 생성
// 파이프라인 입력 데이터 공급 담당

module cube_tri_gen #(
    // 정점 데이터 폭 정의
    // 속성 데이터 폭 정의
    // 삼각형 개수 정의

    parameter integer VERT3D_W = 48,
    parameter integer ATTR_W   = 32,
    parameter integer NUM_TRIS = 12
)(
    // 클럭 입력
    // 동기 동작 기준

    input  wire clk,
    input  wire reset,

    // 시작 신호 입력
    // 출력 시퀀스 시작

    input  wire        start,
    input  wire [2:0]  mode_sel,

    // 준비 신호 입력
    // 다음 삼각형 출력 허용

    input  wire        tri_ready,

    // 삼각형 정점 출력 유효 신호
    // 1클럭 펄스 출력

    output reg                  tri_vert3d_valid,
    output reg [3*VERT3D_W-1:0] tri_vert3d,

    // 속성 출력 유효 신호
    // 1클럭 펄스 출력

    output reg                  attr_valid,
    output reg [ATTR_W-1:0]     attr_out,

    // 프레임 완료 신호
    // 삼각형 출력 종료 표시

    output reg                  frame_done,

    // 동작 상태 신호
    // 처리 중 표시

    output reg                  busy
);

    // 큐브 크기 상수
    // 좌표 스케일 기준

    localparam signed [15:0] S = 16'sd256;

    // 정점 테이블
    // 고정 좌표 정의

    localparam [VERT3D_W-1:0]
        V0 = { -S, -S, -S },
        V1 = { -S, -S,  S },
        V2 = { -S,  S, -S },
        V3 = { -S,  S,  S },
        V4 = {  S, -S, -S },
        V5 = {  S, -S,  S },
        V6 = {  S,  S, -S },
        V7 = {  S,  S,  S };

    // 상태 정의
    // IDLE/RUN/DONE 구성

    localparam ST_IDLE = 2'd0,
               ST_RUN  = 2'd1,
               ST_DONE = 2'd2;

    // 상태 레지스터
    // 출력 진행 상태 저장

    reg [1:0] state;

    // 삼각형 인덱스
    // 0..11 순차 진행

    reg [3:0] tri_idx;

    // 현재 삼각형 정점
    // 선택 결과 보관

    reg [VERT3D_W-1:0] a_cur, b_cur, c_cur;

    // 현재 색상 속성
    // 선택 결과 보관

    reg [ATTR_W-1:0]   attr_cur;

    // 삼각형 선택 로직
    // tri_idx 기반 정점 및 속성 선택

    always @* begin
        a_cur    = V0;
        b_cur    = V1;
        c_cur    = V2;
        attr_cur = 32'h00000000;

        case (tri_idx)
            0:  begin a_cur=V1; b_cur=V5; c_cur=V7; attr_cur=32'h00FF0000; end
            1:  begin a_cur=V1; b_cur=V7; c_cur=V3; attr_cur=32'h00FF0000; end
            2:  begin a_cur=V0; b_cur=V2; c_cur=V6; attr_cur=32'h0000FF00; end
            3:  begin a_cur=V0; b_cur=V6; c_cur=V4; attr_cur=32'h0000FF00; end
            4:  begin a_cur=V4; b_cur=V6; c_cur=V7; attr_cur=32'h000000FF; end
            5:  begin a_cur=V4; b_cur=V7; c_cur=V5; attr_cur=32'h000000FF; end
            6:  begin a_cur=V0; b_cur=V1; c_cur=V3; attr_cur=32'h00FFFF00; end
            7:  begin a_cur=V0; b_cur=V3; c_cur=V2; attr_cur=32'h00FFFF00; end
            8:  begin a_cur=V2; b_cur=V3; c_cur=V7; attr_cur=32'h00FF00FF; end
            9:  begin a_cur=V2; b_cur=V7; c_cur=V6; attr_cur=32'h00FF00FF; end
            10: begin a_cur=V0; b_cur=V4; c_cur=V5; attr_cur=32'h0000FFFF; end
            11: begin a_cur=V0; b_cur=V5; c_cur=V1; attr_cur=32'h0000FFFF; end
            default: begin
                a_cur    = V0;
                b_cur    = V1;
                c_cur    = V2;
                attr_cur = 32'h00FFFFFF;
            end
        endcase
    end

    // 출력 상태기계
    // start 기반 시작
    // tri_ready 기반 출력
    // valid 1클럭 펄스 출력
    // 마지막 이후 frame_done 출력

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state            <= ST_IDLE;
            tri_idx          <= 4'd0;
            busy             <= 1'b0;
            frame_done       <= 1'b0;

            tri_vert3d_valid <= 1'b0;
            attr_valid       <= 1'b0;
            tri_vert3d       <= {3*VERT3D_W{1'b0}};
            attr_out         <= {ATTR_W{1'b0}};
        end else begin
            tri_vert3d_valid <= 1'b0;
            attr_valid       <= 1'b0;
            frame_done       <= 1'b0;

            case (state)
                ST_IDLE: begin
                    busy    <= 1'b0;
                    tri_idx <= 4'd0;
                    if (start) begin
                        busy  <= 1'b1;
                        state <= ST_RUN;
                    end
                end

                ST_RUN: begin
                    busy <= 1'b1;
                    if (tri_ready) begin
                        tri_vert3d       <= {c_cur, b_cur, a_cur};
                        attr_out         <= attr_cur;
                        tri_vert3d_valid <= 1'b1;
                        attr_valid       <= 1'b1;

                        if (tri_idx == NUM_TRIS-1)
                            state <= ST_DONE;
                        else
                            tri_idx <= tri_idx + 1'b1;
                    end
                end

                ST_DONE: begin
                    busy       <= 1'b0;
                    frame_done <= 1'b1;
                    state      <= ST_IDLE;
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
