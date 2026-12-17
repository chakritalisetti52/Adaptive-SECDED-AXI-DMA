`timescale 1ns/1ps
// Optional Basys 3 self-test. Press center reset after selecting SW[1:0].
// 00 clean; 01 one buffer bit flip; 10/11 two buffer bit flips.
module dma_basys3_demo(input logic clk,btnC,input logic [1:0] sw,output logic [7:0] led);
    (* ASYNC_REG="TRUE" *) logic [1:0] reset_pipe=2'b11;
    (* ASYNC_REG="TRUE" *) logic [1:0] sw_meta=0,sw_sync=0;
    always_ff @(posedge clk or posedge btnC)
        if(btnC) reset_pipe<=2'b11;else reset_pipe<={reset_pipe[0],1'b0};
    always_ff @(posedge clk) begin sw_meta<=sw;sw_sync<=sw_meta;end
    wire rst_n=~reset_pipe[1];
    typedef enum logic [3:0] {INIT,SEND_NORMAL,WAIT_START,SEND_HIGH,WAIT_DONE,
        CHECK_ADDR,CHECK_WAIT,CHECK_DATA,FINISHED} state_t;
    state_t state;
    logic [10:0] init_index,probe_addr;
    logic [7:0] check_index;
    logic check_high;
    logic [63:0] probe_data;
    logic [1:0] mode;
    logic normal_done,high_done,bad,sec_seen,ded_seen;
    logic [25:0] heartbeat;
    logic init_we;
    function automatic logic [63:0] pattern(input logic [10:0] index);
        pattern=64'hC0DE123400000000 ^ {53'b0,index};
    endfunction
    assign init_we=rst_n && state==INIT;
    logic desc_valid,desc_ready,desc_priority_high;
    logic [31:0] desc_src_addr,desc_dst_addr,desc_length_bytes;
    logic [7:0] desc_tag;
    (* mark_debug="true" *) logic completion_valid,completion_error;
    (* mark_debug="true" *) logic [7:0] completion_tag;
    (* mark_debug="true" *) logic [3:0] completion_error_flags;
    (* mark_debug="true" *) logic [31:0] completion_corrected_count,completion_uncorrectable_count;
    (* mark_debug="true" *) logic [63:0] completion_latency;
    logic dispatch_valid;
    logic [31:0] araddr,awaddr;
    logic [7:0] arlen,awlen;
    logic arvalid,arready,rvalid,rready,rlast,awvalid,awready,wvalid,wready,wlast,bvalid,bready;
    logic [63:0] rdata,wdata;
    logic [7:0] wstrb;
    logic [1:0] rresp,bresp;
    assign desc_valid=state==SEND_NORMAL || state==SEND_HIGH;
    assign desc_priority_high=state==SEND_HIGH;
    assign desc_src_addr=desc_priority_high ? 32'h800 : 32'h0;
    assign desc_dst_addr=desc_priority_high ? 32'h2800 : 32'h2000;
    assign desc_length_bytes=desc_priority_high ? 32'd32 : 32'd1024;
    assign desc_tag=desc_priority_high ? 8'd2 : 8'd1;
    dma_final_top #(.FAULT_INJECT_ENABLE(1)) u_dma(
        .clk,.rst_n,.desc_valid,.desc_ready,.desc_priority_high,.desc_src_addr,.desc_dst_addr,
        .desc_length_bytes,.desc_tag,.enable_adaptive_burst(1'b1),.enable_fast_path(1'b1),.system_load(2'b0),
        .fault_enable(mode!=0),.fault_src_addr(32'h800),.fault_beat(9'd0),
        .fault_mask(mode[1] ? 72'h14 : 72'h4),
        .busy(),.completion_valid,.completion_error,.completion_tag,.completion_error_flags,
        .completion_corrected_count,.completion_uncorrectable_count,.completion_latency,
        .completion_priority_high(),.completion_bytes(),.completion_bursts(),.completion_first_wait(),
        .completion_service_cycles(),.completion_wait_cycles(),.high_budget_remaining(),.normal_budget_remaining(),
        .high_queue_count(),.normal_queue_count(),.dispatch_valid,.dispatch_priority_high(),
        .dispatch_tag(),.dispatch_bytes(),.period_tick(),.cycle_count(),
        .m_axi_araddr(araddr),
        .m_axi_arlen(arlen),
        .m_axi_arvalid(arvalid),
        .m_axi_arready(arready),
        .m_axi_rdata(rdata),
        .m_axi_rresp(rresp),
        .m_axi_rlast(rlast),
        .m_axi_rvalid(rvalid),
        .m_axi_rready(rready),
        .m_axi_awaddr(awaddr),
        .m_axi_awlen(awlen),
        .m_axi_awvalid(awvalid),
        .m_axi_awready(awready),
        .m_axi_wdata(wdata),
        .m_axi_wstrb(wstrb),
        .m_axi_wlast(wlast),
        .m_axi_wvalid(wvalid),
        .m_axi_wready(wready),
        .m_axi_bresp(bresp),
        .m_axi_bvalid(bvalid),
        .m_axi_bready(bready),
        .m_axi_arsize(),.m_axi_arburst(),.m_axi_awsize(),.m_axi_awburst()
    );
    axi_demo_ram u_ram(.clk,.rst_n,.init_we,.init_addr(init_index),.init_data(pattern(init_index)),
        .probe_addr,.probe_data,
        .araddr,.arlen,.arvalid,.arready,.rdata,.rresp,.rlast,.rvalid,.rready,.awaddr,.awlen,.awvalid,.awready,.wdata,.wstrb,.wlast,.wvalid,.wready,.bresp,.bvalid,.bready);
    assign probe_addr=check_high ? 11'd1280+11'(check_index) : 11'd1024+11'(check_index);
    assign led[0]=state!=FINISHED;
    assign led[1]=state==FINISHED && !bad;
    assign led[2]=bad;
    assign led[3]=sec_seen;
    assign led[4]=ded_seen;
    assign led[5]=normal_done;
    assign led[6]=high_done;
    assign led[7]=heartbeat[25];
    always_ff @(posedge clk) begin
        if(!rst_n) begin
            state<=INIT;init_index<=0;check_index<=0;check_high<=0;mode<=0;
            normal_done<=0;high_done<=0;bad<=0;sec_seen<=0;ded_seen<=0;heartbeat<=0;
        end else begin
            heartbeat<=heartbeat+1'b1;
            if(completion_valid) begin
                if(completion_tag==1) begin
                    normal_done<=1;
                    if(completion_error || completion_corrected_count!=0 || completion_uncorrectable_count!=0) bad<=1;
                end else if(completion_tag==2) begin
                    high_done<=1;
                    if(completion_error!=mode[1] || completion_error_flags!=(mode[1] ? 4'd8 : 4'd0) ||
                        completion_corrected_count!=(mode==1 ? 32'd1 : 32'd0) ||
                        completion_uncorrectable_count!=(mode[1] ? 32'd1 : 32'd0)) bad<=1;
                end else bad<=1;
                if(completion_corrected_count!=0) sec_seen<=1;
                if(completion_uncorrectable_count!=0) ded_seen<=1;
            end
            case(state)
                INIT: if(init_index==2047) begin state<=SEND_NORMAL;mode<=sw_sync;end
                      else init_index<=init_index+1'b1;
                SEND_NORMAL: if(desc_ready) state<=WAIT_START;
                WAIT_START: if(dispatch_valid) state<=SEND_HIGH;
                SEND_HIGH: if(desc_ready) state<=WAIT_DONE;
                WAIT_DONE: if(normal_done && high_done) state<=CHECK_ADDR;
                CHECK_ADDR: state<=CHECK_WAIT;
                CHECK_WAIT: state<=CHECK_DATA;
                CHECK_DATA: begin
                    if(!check_high) begin
                        if(probe_data!=pattern(11'(check_index))) bad<=1;
                        if(check_index==127) begin check_high<=1;check_index<=0;end
                        else check_index<=check_index+1'b1;
                        state<=CHECK_ADDR;
                    end else begin
                        if(!mode[1]) begin
                            if(probe_data!=pattern(11'd256+11'(check_index))) bad<=1;
                        end else begin
                            // All words of this failed burst must remain original
                            // or equal clean source data; its corrupt word must not write.
                            if(check_index==0 && probe_data!=pattern(11'd1280)) bad<=1;
                            if(probe_data!=pattern(11'd1280+11'(check_index)) &&
                               probe_data!=pattern(11'd256+11'(check_index))) bad<=1;
                        end
                        if(check_index==3) state<=FINISHED;
                        else begin check_index<=check_index+1'b1;state<=CHECK_ADDR;end
                    end
                end
                FINISHED: ;
                default: state<=INIT;
            endcase
        end
    end
endmodule
