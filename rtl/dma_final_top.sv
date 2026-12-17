`timescale 1ns/1ps
module dma_final_top #(
    parameter bit ECC_ENABLE=1, OVERLAP_ENABLE=1, FAULT_INJECT_ENABLE=0,
    parameter int QUEUE_DEPTH=4, TAG_WIDTH=8, FIFO_DEPTH=32,
    parameter int SCHED_MODE=2, PERIOD_CYCLES=512,
    parameter int HIGH_BUDGET_BYTES=128, NORMAL_BUDGET_BYTES=256
)(
    input logic clk, rst_n,
    input logic fault_enable,
    input logic [31:0] fault_src_addr,
    input logic [8:0] fault_beat,
    input logic [71:0] fault_mask,
    output logic [3:0] completion_error_flags,
    output logic [31:0] completion_corrected_count,completion_uncorrectable_count,
    input logic desc_valid,
    output logic desc_ready,
    input logic [31:0] desc_src_addr, desc_dst_addr, desc_length_bytes,
    input logic desc_priority_high,
    input logic [TAG_WIDTH-1:0] desc_tag,
    input logic enable_adaptive_burst, enable_fast_path,
    input logic [1:0] system_load,
    output logic busy, completion_valid, completion_error,
    output logic [TAG_WIDTH-1:0] completion_tag,
    output logic completion_priority_high,
    output logic [31:0] completion_bytes, completion_bursts,
    output logic [63:0] completion_latency, completion_first_wait,
    output logic [63:0] completion_service_cycles, completion_wait_cycles,
    output logic [31:0] high_budget_remaining, normal_budget_remaining,
    output logic [31:0] high_queue_count, normal_queue_count,
    output logic dispatch_valid, dispatch_priority_high,
    output logic [TAG_WIDTH-1:0] dispatch_tag,
    output logic [31:0] dispatch_bytes,
    output logic period_tick,
    output logic [63:0] cycle_count,
    output logic [31:0]       m_axi_araddr,
    output logic [7:0]                  m_axi_arlen,
    output logic [2:0]                  m_axi_arsize,
    output logic [1:0]                  m_axi_arburst,
    output logic                        m_axi_arvalid,
    input  logic                        m_axi_arready,
    input  logic [63:0]       m_axi_rdata,
    input  logic [1:0]                  m_axi_rresp,
    input  logic                        m_axi_rlast,
    input  logic                        m_axi_rvalid,
    output logic                        m_axi_rready,

    output logic [31:0]       m_axi_awaddr,
    output logic [7:0]                  m_axi_awlen,
    output logic [2:0]                  m_axi_awsize,
    output logic [1:0]                  m_axi_awburst,
    output logic                        m_axi_awvalid,
    input  logic                        m_axi_awready,
    output logic [63:0]       m_axi_wdata,
    output logic [7:0]     m_axi_wstrb,
    output logic                        m_axi_wlast,
    output logic                        m_axi_wvalid,
    input  logic                        m_axi_wready,
    input  logic [1:0]                  m_axi_bresp,
    input  logic                        m_axi_bvalid,
    output logic                        m_axi_bready
);
    logic [8:0] policy_beats;
    logic ingress_fast_allowed;
    fast_path_controller u_fast (
        .enable_fast_path,.priority_high(desc_priority_high),
        .transfer_length_bytes(desc_length_bytes),.small_packet(),
        .fast_path_active(ingress_fast_allowed)
    );
    logic job_valid,job_ready,job_done,job_error,job_priority_high;
    logic [31:0] job_src_addr,job_dst_addr,job_length_bytes;
    logic [3:0] job_error_flags;
    logic [31:0] job_corrected_count,job_uncorrectable_count;
    adaptive_burst_controller u_policy (
        .enable_adaptive_burst, .system_load, .selected_burst_size(policy_beats)
    );
    dma_budget_scheduler #(
        .QUEUE_DEPTH(QUEUE_DEPTH),.TAG_WIDTH(TAG_WIDTH),.FIFO_DEPTH(FIFO_DEPTH),
        .SCHED_MODE(SCHED_MODE),.PERIOD_CYCLES(PERIOD_CYCLES),
        .HIGH_BUDGET_BYTES(HIGH_BUDGET_BYTES),.NORMAL_BUDGET_BYTES(NORMAL_BUDGET_BYTES)
    ) u_scheduler (
        .clk,.rst_n,.desc_valid,.desc_ready,.desc_src_addr,.desc_dst_addr,
        .desc_length_bytes,.desc_priority_high,.desc_tag,.policy_beats,.ingress_fast_allowed,
        .job_valid,.job_ready,.job_src_addr,.job_dst_addr,.job_length_bytes,
        .job_priority_high,.job_done,.job_error,.busy,
        .job_error_flags,.job_corrected_count,.job_uncorrectable_count,
        .completion_error_flags,.completion_corrected_count,.completion_uncorrectable_count,
        .completion_valid,.completion_error,.completion_tag,.completion_priority_high,
        .completion_bytes,.completion_bursts,.completion_latency,.completion_first_wait,
        .completion_service_cycles,.completion_wait_cycles,
        .high_budget_remaining,.normal_budget_remaining,.high_queue_count,.normal_queue_count,
        .dispatch_valid,.dispatch_priority_high,.dispatch_tag,.dispatch_bytes,.period_tick,.cycle_count
    );
    dma_burst_worker #(.FIFO_DEPTH(FIFO_DEPTH),.ECC_ENABLE(ECC_ENABLE),
        .OVERLAP_ENABLE(OVERLAP_ENABLE),.FAULT_INJECT_ENABLE(FAULT_INJECT_ENABLE)) u_worker (
        .clk,.rst_n,.job_valid,.job_ready,.job_src_addr,.job_dst_addr,.job_length_bytes,
        .job_done,.job_error,.job_error_flags,.job_corrected_count,.job_uncorrectable_count,
        .fault_enable,.fault_src_addr,.fault_beat,.fault_mask,
        .m_axi_araddr,
        .m_axi_arlen,
        .m_axi_arsize,
        .m_axi_arburst,
        .m_axi_arvalid,
        .m_axi_arready,
        .m_axi_rdata,
        .m_axi_rresp,
        .m_axi_rlast,
        .m_axi_rvalid,
        .m_axi_rready,
        .m_axi_awaddr,
        .m_axi_awlen,
        .m_axi_awsize,
        .m_axi_awburst,
        .m_axi_awvalid,
        .m_axi_awready,
        .m_axi_wdata,
        .m_axi_wstrb,
        .m_axi_wlast,
        .m_axi_wvalid,
        .m_axi_wready,
        .m_axi_bresp,
        .m_axi_bvalid,
        .m_axi_bready
    );
endmodule
