`timescale 1ns/1ps
// One bounded burst pair in flight. Read and write channels may overlap.
// A failed burst is drained, never aborted on AXI. Corrupt/stale data is masked
// with WSTRB=0. Earlier writes can remain committed; this is not rollback.
module dma_burst_worker #(
    parameter int FIFO_DEPTH=32,
    parameter bit ECC_ENABLE=1, OVERLAP_ENABLE=1, FAULT_INJECT_ENABLE=0
)(
    input logic clk,rst_n,
    input logic job_valid, output logic job_ready,
    input logic [31:0] job_src_addr,job_dst_addr,job_length_bytes,
    output logic job_done,job_error,
    output logic [3:0] job_error_flags,
    output logic [31:0] job_corrected_count,job_uncorrectable_count,
    input logic fault_enable,
    input logic [31:0] fault_src_addr,
    input logic [8:0] fault_beat,
    input logic [71:0] fault_mask,
    output logic [31:0] m_axi_araddr, output logic [7:0] m_axi_arlen,
    output logic [2:0] m_axi_arsize, output logic [1:0] m_axi_arburst,
    output logic m_axi_arvalid, input logic m_axi_arready,
    input logic [63:0] m_axi_rdata, input logic [1:0] m_axi_rresp,
    input logic m_axi_rlast,m_axi_rvalid, output logic m_axi_rready,
    output logic [31:0] m_axi_awaddr, output logic [7:0] m_axi_awlen,
    output logic [2:0] m_axi_awsize, output logic [1:0] m_axi_awburst,
    output logic m_axi_awvalid, input logic m_axi_awready,
    output logic [63:0] m_axi_wdata, output logic [7:0] m_axi_wstrb,
    output logic m_axi_wlast,m_axi_wvalid, input logic m_axi_wready,
    input logic [1:0] m_axi_bresp, input logic m_axi_bvalid,
    output logic m_axi_bready
);
    logic active,read_open,read_end,aw_started,aw_accepted,write_end;
    logic [8:0] beats,received,sent;
    logic [3:0] flags;
    logic [31:0] corrected_count,uncorrectable_count;
    logic fi_enable;
    logic [8:0] fi_beat;
    logic [71:0] fi_mask;
    logic fifo_full,fifo_empty,fifo_push,fifo_pop;
    logic [72:0] fifo_in,fifo_out;
    logic [71:0] encoded;
    logic [63:0] encode_data,decoded;
    logic ecc_corrected,ecc_uncorrectable;
    logic stage_valid;
    logic [63:0] stage_data;
    logic [7:0] stage_strb;
    logic read_fire,write_fire,pad;
    assign job_ready=rst_n && !active;
    assign m_axi_arsize=3; assign m_axi_awsize=3;
    assign m_axi_arburst=1; assign m_axi_awburst=1;
    assign m_axi_rready=rst_n && active && read_open && (received>=beats || !fifo_full);
    assign read_fire=m_axi_rvalid && m_axi_rready;
    assign pad=active && read_end && received<beats && !fifo_full;
    assign encode_data=pad ? 64'b0 : m_axi_rdata;
    secded_64_encode u_encode(.data_in(encode_data),.code_out(encoded));
    secded_64_decode u_decode(.code_in(fifo_out[71:0]),.data_out(decoded),
        .corrected(ecc_corrected),.uncorrectable(ecc_uncorrectable),.syndrome());
    // ECC-disabled control uses a raw 64-bit payload in the same buffer width.
    assign fifo_in[71:0]=(ECC_ENABLE ? encoded : {8'b0,encode_data}) ^
        ((fi_enable && !pad && received==fi_beat) ? fi_mask : 72'b0);
    assign fifo_in[72]=pad || (m_axi_rresp!=0);
    assign fifo_push=pad || (read_fire && received<beats);
    assign fifo_pop=active && aw_accepted && !fifo_empty && (!stage_valid || write_fire);
    dma_fifo #(.DATA_WIDTH(73),.DEPTH(FIFO_DEPTH)) u_fifo(
        .clk,.rst_n,.flush(1'b0),.wr_en(fifo_push),.wr_data(fifo_in),.full(fifo_full),
        .rd_en(fifo_pop),.rd_data(fifo_out),.empty(fifo_empty),.count());
    assign m_axi_wvalid=rst_n && stage_valid && aw_accepted;
    assign m_axi_wdata=stage_data; assign m_axi_wstrb=stage_strb;
    assign m_axi_wlast=(sent==beats-1'b1);
    assign write_fire=m_axi_wvalid && m_axi_wready;
    assign m_axi_bready=rst_n && active && aw_accepted && sent==beats && !write_end;
    always_ff @(posedge clk) begin
        if(!rst_n) begin
            active<=0;read_open<=0;read_end<=0;aw_started<=0;aw_accepted<=0;write_end<=0;
            beats<=0;received<=0;sent<=0;flags<=0;corrected_count<=0;uncorrectable_count<=0;
            fi_enable<=0;fi_beat<=0;fi_mask<=0;
            stage_valid<=0;stage_data<=0;stage_strb<=0;
            m_axi_arvalid<=0;m_axi_awvalid<=0;m_axi_araddr<=0;m_axi_awaddr<=0;
            m_axi_arlen<=0;m_axi_awlen<=0;
            job_done<=0;job_error<=0;job_error_flags<=0;job_corrected_count<=0;job_uncorrectable_count<=0;
        end else begin
            job_done<=0; job_error<=0;
            if(job_valid && job_ready) begin
                active<=1;read_open<=0;read_end<=0;aw_started<=0;aw_accepted<=0;write_end<=0;
                beats<=9'(job_length_bytes>>3);received<=0;sent<=0;flags<=0;
                corrected_count<=0;uncorrectable_count<=0;
                m_axi_araddr<=job_src_addr;m_axi_awaddr<=job_dst_addr;
                m_axi_arlen<=8'((job_length_bytes>>3)-1);m_axi_awlen<=8'((job_length_bytes>>3)-1);
                m_axi_arvalid<=1;
                fi_enable<=FAULT_INJECT_ENABLE && fault_enable && fault_src_addr==job_src_addr;
                fi_beat<=fault_beat;fi_mask<=fault_mask;
            end
            if(m_axi_arvalid && m_axi_arready) begin m_axi_arvalid<=0;read_open<=1;end
            if(read_fire) begin
                if(received<beats) received<=received+1'b1;
                if(m_axi_rresp!=0 || m_axi_rlast!=(received==beats-1'b1)) flags[1]<=1;
                if(m_axi_rlast) begin read_open<=0;read_end<=1;end
            end
            // An early RLAST is a slave protocol fault: finish any promised write
            // burst with poison padding. A late RLAST is drained without enqueue.
            if(pad) received<=received+1'b1;
            if(active && !aw_started && !fifo_empty && (OVERLAP_ENABLE || read_end)) begin
                m_axi_awvalid<=1;aw_started<=1;
            end
            if(m_axi_awvalid && m_axi_awready) begin m_axi_awvalid<=0;aw_accepted<=1;end
            if(write_fire) begin sent<=sent+1'b1;stage_valid<=0;end
            if(fifo_pop) begin
                stage_valid<=1;
                stage_data<=ECC_ENABLE ? decoded : fifo_out[63:0];
                stage_strb<=(fifo_out[72] || flags!=0 || (ECC_ENABLE && ecc_uncorrectable)) ? 8'h00 : 8'hff;
                if(ECC_ENABLE && ecc_corrected) corrected_count<=corrected_count+1;
                if(ECC_ENABLE && ecc_uncorrectable) begin
                    flags[3]<=1;uncorrectable_count<=uncorrectable_count+1;
                end
            end
            if(m_axi_bvalid && m_axi_bready) begin
                write_end<=1;
                if(m_axi_bresp!=0) flags[2]<=1;
            end
            if(active && read_end && received==beats && write_end && fifo_empty && !stage_valid) begin
                active<=0;job_done<=1;job_error<=|flags;
                job_error_flags<=flags;job_corrected_count<=corrected_count;
                job_uncorrectable_count<=uncorrectable_count;
            end
        end
    end
    // synthesis translate_off
    always @(posedge clk) if(rst_n) begin
        if(job_valid && job_ready && (job_length_bytes==0 || job_length_bytes>FIFO_DEPTH*8 ||
             job_length_bytes>2048 || job_length_bytes[2:0]!=0 || !fifo_empty || stage_valid))
            $fatal(1,"Worker received unsafe job / stale buffer");
        if(write_fire && sent>=beats) $fatal(1,"Extra W beat");
    end
    // synthesis translate_on
endmodule
