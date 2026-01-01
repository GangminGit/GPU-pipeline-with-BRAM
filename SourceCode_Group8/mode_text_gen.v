`timescale 1ns/1ns
`default_nettype none

// mode_text_gen
// 모드 문자열 생성
// 프레임 카운터 10진수 변환
// Text LCD 2라인 출력 데이터 생성
// 표시 데이터 전용 조합 로직

module mode_text_gen (
    // 모드 선택 입력
    input  wire  [2:0]   mode_sel,

    // 프레임 카운터 입력
    input  wire  [31:0]  frame_counter_raw,

    // 라인 출력 버스
    output reg  [127:0]  line1_out,
    output reg  [127:0]  line2_out
);

    // 내부 라인 버퍼
    reg [127:0] l1;
    reg [127:0] l2;

    // 숫자 ASCII 변환 함수
    function [7:0] to_ascii;
        input [3:0] nib;
        begin
            to_ascii = "0" + nib;
        end
    endfunction

    // 10진 자리수 추출 함수
    function [7:0] dec_digit;
        input [31:0] value;
        input integer place;
        integer i;
        reg [31:0] tmp;
        begin
            tmp = value;
            for (i = 0; i < place; i = i + 1)
                tmp = tmp / 10;
            dec_digit = to_ascii(tmp % 10);
        end
    endfunction

    integer i;

    always @* begin
        // 라인 초기화
        l1 = {16{8'h20}};
        l2 = {16{8'h20}};

        // 모드 문자열 선택
        case (mode_sel)
            3'd0: begin
                l1[ 7: 0]="M"; l1[15: 8]="O"; l1[23:16]="D"; l1[31:24]="E";
                l1[39:32]="0"; l1[47:40]=":"; l1[55:48]=" ";
                l1[63:56]="W"; l1[71:64]="I"; l1[79:72]="R"; l1[87:80]="E";
                l1[95:88]="F"; l1[103:96]="R"; l1[111:104]="A"; l1[119:112]="M";
                l1[127:120]="E";
            end
            3'd1: begin
                l1[ 7: 0]="M"; l1[15: 8]="O"; l1[23:16]="D"; l1[31:24]="E";
                l1[39:32]="1"; l1[47:40]=":"; l1[55:48]=" ";
                l1[63:56]="S"; l1[71:64]="O"; l1[79:72]="L"; l1[87:80]="I";
                l1[95:88]="D"; l1[103:96]=" "; l1[111:104]="N"; l1[119:112]="O";
                l1[127:120]="Z";
            end
            3'd2: begin
                l1[ 7: 0]="M"; l1[15: 8]="O"; l1[23:16]="D"; l1[31:24]="E";
                l1[39:32]="2"; l1[47:40]=":"; l1[55:48]=" ";
                l1[63:56]="S"; l1[71:64]="O"; l1[79:72]="L"; l1[87:80]="I";
                l1[95:88]="D"; l1[103:96]=" "; l1[111:104]="+"; l1[119:112]=" ";
                l1[127:120]="Z";
            end
            3'd3: begin
                l1[ 7: 0]="M"; l1[15: 8]="O"; l1[23:16]="D"; l1[31:24]="E";
                l1[39:32]="3"; l1[47:40]=":"; l1[55:48]=" ";
                l1[63:56]="B"; l1[71:64]="B"; l1[79:72]="O"; l1[87:80]="X";
            end
            3'd4: begin
                l1[ 7: 0]="M"; l1[15: 8]="O"; l1[23:16]="D"; l1[31:24]="E";
                l1[39:32]="4"; l1[47:40]=":"; l1[55:48]=" ";
                l1[63:56]="Z"; l1[71:64]=" "; l1[79:72]="D"; l1[87:80]="E";
                l1[95:88]="P"; l1[103:96]="T"; l1[111:104]="H";
            end
            default: begin
                l1[ 7: 0]="M"; l1[15: 8]="O"; l1[23:16]="D"; l1[31:24]="E";
                l1[39:32]="?";
            end
        endcase

        // 카운터 문자열 구성
        l2[ 7: 0]="F"; l2[15: 8]="R"; l2[23:16]="A";
        l2[31:24]="M"; l2[39:32]="E"; l2[47:40]=" ";

        for (i = 0; i < 10; i = i + 1)
            l2[8*(6+i) +: 8] = dec_digit(frame_counter_raw, 9 - i);
    end

    // 출력 버스 연결
    always @* begin
        line1_out = l1;
        line2_out = l2;
    end

endmodule

`default_nettype wire
