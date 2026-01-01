`timescale 1ns/1ns
`default_nettype none

// cube_attr_lut
// 삼각형 인덱스 기반 색상 속성 LUT
// tri_idx에 따른 RGB 속성 출력
// 파이프라인 색상 입력 생성 담당

module cube_attr_lut #(
    // 속성 비트폭 정의
    parameter integer ATTR_W = 32
)(
    // 삼각형 인덱스 입력
    input  wire [3:0]          tri_idx,   // 0 ~ 11

    // 색상 속성 출력
    output reg  [ATTR_W-1:0]   attr_out
);

    // 삼각형 인덱스별 색상 매핑
    // 고정 색상 테이블 구현

    always @* begin
        case (tri_idx)
            4'd0, 4'd1:   attr_out = 32'h00_FF0000;
            4'd2, 4'd3:   attr_out = 32'h00_00FF00;
            4'd4, 4'd5:   attr_out = 32'h00_0000FF;
            4'd6, 4'd7:   attr_out = 32'h00_FFFF00;
            4'd8, 4'd9:   attr_out = 32'h00_00FFFF;
            4'd10, 4'd11: attr_out = 32'h00_FF00FF;
            default:      attr_out = 32'h00_FF0000;
        endcase
    end

endmodule

`default_nettype wire
