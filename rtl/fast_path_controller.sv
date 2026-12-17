`timescale 1ns/1ps
module fast_path_controller #(
    parameter int LENGTH_WIDTH           = 32,
    parameter int SMALL_PACKET_THRESHOLD = 64
)(
    input  logic                    enable_fast_path,
    input  logic                    priority_high,
    input  logic [LENGTH_WIDTH-1:0] transfer_length_bytes,
    output logic                    small_packet,
    output logic                    fast_path_active
);
    always_comb begin
        small_packet = (transfer_length_bytes != 0) &&
                       (transfer_length_bytes <= SMALL_PACKET_THRESHOLD);
        fast_path_active = enable_fast_path && priority_high && small_packet;
    end
endmodule
