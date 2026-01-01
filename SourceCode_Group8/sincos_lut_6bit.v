`timescale 1ns/1ns
`default_nettype none

// sincos_lut_6bit
// 6비트 각도 입력 처리
// Q1.15 sin/cos 출력 생성
// 0~90도 코사인 LUT 저장
// 사분면 분기 및 부호 처리
// 회전 계산용 sin/cos 공급 담당

module sincos_lut_6bit (
    // 각도 입력
    input  wire [5:0]         angle,

    // cos/sin 출력
    output reg  signed [15:0] cos_q15,
    output reg  signed [15:0] sin_q15
);

    // 코사인 LUT
    // 0~90도 구간 값 저장

    reg signed [15:0] cos_lut [0:15];

    initial begin
        cos_lut[ 0] = 16'sh7FFF;
        cos_lut[ 1] = 16'sh7F62;
        cos_lut[ 2] = 16'sh7D8A;
        cos_lut[ 3] = 16'sh7A7D;
        cos_lut[ 4] = 16'sh7642;
        cos_lut[ 5] = 16'sh70E3;
        cos_lut[ 6] = 16'sh6A6E;
        cos_lut[ 7] = 16'sh62F2;
        cos_lut[ 8] = 16'sh5A82;
        cos_lut[ 9] = 16'sh5134;
        cos_lut[10] = 16'sh471D;
        cos_lut[11] = 16'sh3C57;
        cos_lut[12] = 16'sh30FC;
        cos_lut[13] = 16'sh2528;
        cos_lut[14] = 16'sh18F9;
        cos_lut[15] = 16'sh0C8C;
    end

    // 사분면 추출
    // LUT 인덱스 추출

    wire [1:0] q       = angle[5:4];
    wire [3:0] idx     = angle[3:0];

    // 대칭 인덱스 생성
    // sin 생성용 인덱스

    wire [3:0] idx_mir = 4'd15 - idx;

    // LUT 기본 값 선택
    // cos 기본값 및 sin 기본값 구성

    wire signed [15:0] c_base = cos_lut[idx];
    wire signed [15:0] s_base = cos_lut[idx_mir];

    // 사분면 변환 로직
    // 부호 및 교환 처리

    always @* begin
        case (q)
            2'd0: begin cos_q15 =  c_base; sin_q15 =  s_base; end
            2'd1: begin cos_q15 = -s_base; sin_q15 =  c_base; end
            2'd2: begin cos_q15 = -c_base; sin_q15 = -s_base; end
            2'd3: begin cos_q15 =  s_base; sin_q15 = -c_base; end
            default: begin
                cos_q15 = 16'sh7FFF;
                sin_q15 = 16'sh0000;
            end
        endcase
    end

endmodule

`default_nettype wire
