`timescale 1ns/1ns
`default_nettype none

// rot_ctrl
// 버튼 입력 기반 회전 각도 갱신
// frame_done 기준 각도 업데이트
// X/Y 축 각도 레지스터 관리
// sincos LUT 구동 및 Q1.15 출력 생성
// 회전 파라미터 생성 담당

module rot_ctrl (
    // 클럭 입력
    // 리셋 입력
    // 프레임 완료 입력

    input  wire clk,
    input  wire reset,
    input  wire frame_done,

    // 방향 버튼 입력
    // 각도 증감 제어

    input  wire btn_left,
    input  wire btn_right,
    input  wire btn_up,
    input  wire btn_down,

    // 회전 값 출력
    // Q1.15 sin/cos 출력

    output wire signed [15:0] cos_x,
    output wire signed [15:0] sin_x,
    output wire signed [15:0] cos_y,
    output wire signed [15:0] sin_y
);

    // 각도 레지스터
    // X/Y 축 각도 저장

    reg [5:0] ang_x;
    reg [5:0] ang_y;

    // 각도 증감 스텝
    // 버튼 입력 변화량

    localparam [5:0] STEP = 6'd1;

    // 각도 업데이트 로직
    // frame_done 동기 업데이트
    // 상반 버튼 동시 입력 배제

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            ang_x <= 6'd0;
            ang_y <= 6'd0;
        end else if (frame_done) begin
            if (btn_left  && !btn_right) ang_y <= ang_y + STEP;
            else if (btn_right && !btn_left) ang_y <= ang_y - STEP;

            if (btn_up && !btn_down) ang_x <= ang_x + STEP;
            else if (btn_down && !btn_up) ang_x <= ang_x - STEP;
        end
    end

    // sin/cos LUT 인스턴스
    // 각도 기반 Q1.15 변환

    sincos_lut_6bit u_lut_x(.angle(ang_x), .cos_q15(cos_x), .sin_q15(sin_x));
    sincos_lut_6bit u_lut_y(.angle(ang_y), .cos_q15(cos_y), .sin_q15(sin_y));

endmodule

`default_nettype wire
