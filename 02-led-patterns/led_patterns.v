// =============================================================================
// Step 02: LED パターン
//
// 0.1 秒ごとに LED を更新する。2 つのパターンを交互に表示する。
//   モード 0: 2 進カウンタ   (000000 → 000001 → ... → 111111)
//   モード 1: 流れる LED     (1 個の光が端から端へ往復する)
// =============================================================================
`timescale 1ns / 1ps
`default_nettype none

module led_patterns #(
    parameter integer STEP_PERIOD = 2_700_000,  // 0.1 秒 (27MHz × 0.1)
    parameter integer BOUNCES     = 4           // 流れる LED を何往復したら切り替えるか
) (
    input  wire       clk,
    output wire [5:0] led_n
);
    wire step;
    tick #(.PERIOD(STEP_PERIOD)) u_tick (.clk(clk), .tick(step));

    reg       mode = 1'b0;     // 0: カウンタ, 1: 流れる LED
    reg [5:0] count = 6'd0;    // モード 0 用
    reg [5:0] shift = 6'b000001;  // モード 1 用 (1 ビットだけ 1 = one-hot)
    reg       dir_left = 1'b1;    // 1: 左へ, 0: 右へ
    reg [3:0] bounce = 4'd0;      // 何回折り返したか

    always @(posedge clk) begin
        if (step) begin                   // 0.1 秒に 1 回だけ動く
            if (mode == 1'b0) begin
                count <= count + 1'b1;
                if (count == 6'b111111) begin   // 一周したら次のモードへ
                    mode     <= 1'b1;
                    shift    <= 6'b000001;
                    dir_left <= 1'b1;
                    bounce   <= 4'd0;
                end
            end else begin
                // 端に「着いてから」折り返す (着く前に判定すると端の LED を飛ばしてしまう)
                if (dir_left) begin
                    if (shift[5]) begin          // 左端にいる
                        dir_left <= 1'b0;
                        shift    <= shift >> 1;
                    end else begin
                        shift    <= shift << 1;  // 左シフト
                    end
                end else begin
                    if (shift[0]) begin          // 右端にいる = 1 往復した
                        if (bounce == BOUNCES - 1) begin
                            mode  <= 1'b0;       // カウンタモードへ戻る
                            count <= 6'd0;
                        end else begin
                            dir_left <= 1'b1;
                            shift    <= shift << 1;
                            bounce   <= bounce + 1'b1;
                        end
                    end else begin
                        shift    <= shift >> 1;  // 右シフト
                    end
                end
            end
        end
    end

    // 組み合わせ回路: 今のモードに応じて表示する値を選ぶ (マルチプレクサ)
    wire [5:0] pattern = (mode == 1'b0) ? count : shift;
    assign led_n = ~pattern;   // 負論理
endmodule

`default_nettype wire
