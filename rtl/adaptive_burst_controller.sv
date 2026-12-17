`timescale 1ns/1ps
module adaptive_burst_controller #(
    parameter int BASELINE_BURST = 8,
    parameter int BURST_LOAD_00  = 16,
    parameter int BURST_LOAD_01  = 8,
    parameter int BURST_LOAD_10  = 4,
    parameter int BURST_LOAD_11  = 2
)(
    input  logic       enable_adaptive_burst,
    input  logic [1:0] system_load,
    output logic [8:0] selected_burst_size
);
    always_comb begin
        if (!enable_adaptive_burst) begin
            selected_burst_size = 9'(BASELINE_BURST);
        end else begin
            case (system_load)
                2'b00: selected_burst_size = 9'(BURST_LOAD_00);
                2'b01: selected_burst_size = 9'(BURST_LOAD_01);
                2'b10: selected_burst_size = 9'(BURST_LOAD_10);
                2'b11: selected_burst_size = 9'(BURST_LOAD_11);
                default: selected_burst_size = 9'(BASELINE_BURST);
            endcase
        end
    end
endmodule
