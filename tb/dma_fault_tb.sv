`timescale 1ns/1ps
module dma_fault_tb #(
    parameter bit OVERLAP_ENABLE=1, ECC_ENABLE=1,
    parameter int SCHED_MODE=2,
    parameter int QUEUE_DEPTH=4,
    parameter int PERIOD_CYCLES=512,
    parameter int HIGH_BUDGET_BYTES=128,
    parameter int NORMAL_BUDGET_BYTES=256,
    parameter int FIFO_DEPTH=32
);
    localparam int ADDR_WIDTH=32,DATA_WIDTH=64,MEM_WORDS=8192;
    logic clk=0, rst_n=0;
    always #5 clk=~clk;
    logic fault_enable=0;
    logic [31:0] fault_src_addr=0;
    logic [8:0] fault_beat=0;
    logic [71:0] fault_mask=0;
    logic [3:0] completion_error_flags;
    logic [31:0] completion_corrected_count,completion_uncorrectable_count;
    integer overlap_jobs=0;
    logic desc_valid=0,desc_ready,desc_priority_high=0;
    logic [31:0] desc_src_addr=0,desc_dst_addr=0,desc_length_bytes=0;
    logic [7:0] desc_tag=0;
    logic enable_adaptive_burst=1, enable_fast_path=1;
    logic [1:0] system_load=0;
    logic busy,completion_valid,completion_error,completion_priority_high;
    logic [7:0] completion_tag,dispatch_tag;
    logic [31:0] completion_bytes,completion_bursts;
    logic [63:0] completion_latency,completion_first_wait,completion_service_cycles,completion_wait_cycles;
    logic [31:0] high_budget_remaining,normal_budget_remaining,high_queue_count,normal_queue_count;
    logic dispatch_valid,dispatch_priority_high,period_tick;
    logic [31:0] dispatch_bytes;
    logic [63:0] cycle_count;
    logic stall_enable=0, inject_read_error=0,inject_write_error=0;
    logic [31:0] read_error_addr=0,write_error_addr=0;
    logic [8:0] read_error_beat=0;
    logic [31:0] araddr, awaddr;
    logic [7:0] arlen, awlen;
    logic [2:0] arsize, awsize;
    logic [1:0] arburst, awburst;
    logic arvalid, arready, rlast, rvalid, rready;
    logic [63:0] rdata;
    logic [1:0] rresp;
    logic awvalid, awready;
    logic [63:0] wdata;
    logic [7:0] wstrb;
    logic wlast, wvalid, wready;
    logic [1:0] bresp;
    logic bvalid, bready;

    dma_final_top #(.OVERLAP_ENABLE(OVERLAP_ENABLE),.ECC_ENABLE(ECC_ENABLE),.FAULT_INJECT_ENABLE(1),.SCHED_MODE(SCHED_MODE),.QUEUE_DEPTH(QUEUE_DEPTH),
        .PERIOD_CYCLES(PERIOD_CYCLES),.HIGH_BUDGET_BYTES(HIGH_BUDGET_BYTES),
        .NORMAL_BUDGET_BYTES(NORMAL_BUDGET_BYTES),.FIFO_DEPTH(FIFO_DEPTH)) dut (
        .fault_enable,.fault_src_addr,.fault_beat,.fault_mask,
        .completion_error_flags,.completion_corrected_count,.completion_uncorrectable_count,
        .clk,.rst_n,.desc_valid,.desc_ready,.desc_src_addr,.desc_dst_addr,.desc_length_bytes,
        .desc_priority_high,.desc_tag,.enable_adaptive_burst,.enable_fast_path,.system_load,
        .busy,.completion_valid,.completion_error,.completion_tag,.completion_priority_high,
        .completion_bytes,.completion_bursts,.completion_latency,.completion_first_wait,
        .completion_service_cycles,.completion_wait_cycles,.high_budget_remaining,
        .normal_budget_remaining,.high_queue_count,.normal_queue_count,.dispatch_valid,
        .dispatch_priority_high,.dispatch_tag,.dispatch_bytes,.period_tick,.cycle_count,
        .m_axi_araddr(araddr), .m_axi_arlen(arlen), .m_axi_arsize(arsize),
        .m_axi_arburst(arburst), .m_axi_arvalid(arvalid), .m_axi_arready(arready),
        .m_axi_rdata(rdata), .m_axi_rresp(rresp), .m_axi_rlast(rlast),
        .m_axi_rvalid(rvalid), .m_axi_rready(rready),
        .m_axi_awaddr(awaddr), .m_axi_awlen(awlen), .m_axi_awsize(awsize),
        .m_axi_awburst(awburst), .m_axi_awvalid(awvalid), .m_axi_awready(awready),
        .m_axi_wdata(wdata), .m_axi_wstrb(wstrb), .m_axi_wlast(wlast),
        .m_axi_wvalid(wvalid), .m_axi_wready(wready),
        .m_axi_bresp(bresp), .m_axi_bvalid(bvalid), .m_axi_bready(bready)
    );
    axi_memory_model_stress #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .MEM_WORDS(MEM_WORDS)
    ) mem (
        .clk, .rst_n, .stall_enable, .inject_read_error, .inject_write_error,
        .read_error_addr, .write_error_addr, .read_error_beat,
        .s_axi_araddr(araddr), .s_axi_arlen(arlen), .s_axi_arsize(arsize),
        .s_axi_arburst(arburst), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rlast(rlast),
        .s_axi_rvalid(rvalid), .s_axi_rready(rready),
        .s_axi_awaddr(awaddr), .s_axi_awlen(awlen), .s_axi_awsize(awsize),
        .s_axi_awburst(awburst), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wlast(wlast),
        .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready)
    );

    bit submitted[0:255], seen[0:255], expect_error[0:255], forbidden_axi[0:255];
    logic [63:0] expected_data[0:255][0:511];
    logic [31:0] saved_dst[0:255],saved_len[0:255];
    bit saved_priority[0:255];
    longint unsigned accepted_at[0:255], first_at[0:255], latency[0:255];
    integer issued[0:255], completed_order[0:255];
    integer completed=0,passes=0, accepted_total=0, csv, j, k, t;
    integer period_high_bytes=0,period_normal_bytes=0;
    // Fixed-width text avoids dynamic-string formatting in the XSIM checker.
    // All scenario names below fit in 32 characters; trim padding with %0s.
    logic [8*32-1:0] scenario="init";
    string csv_name;
    bit saw_backpressure=0;
    integer read_beats_left=0,write_beats_left=0;
    bit ar_held=0,aw_held=0,w_held=0;
    logic [31:0] prev_araddr,prev_awaddr;
    logic [7:0] prev_arlen,prev_awlen;
    logic [72:0] prev_w;
    integer prior_high_tag=-1,prior_normal_tag=-1;
    longint unsigned idle_reference;
    // Acceptance/dispatch scoreboard: timestamps are sampled at handshake edges.
    always @(posedge clk) begin
        if (!rst_n) begin
            accepted_total=0; period_high_bytes=0; period_normal_bytes=0;
            read_beats_left=0; write_beats_left=0; ar_held=0; aw_held=0; w_held=0;
            saw_backpressure=0;
            for (j=0;j<256;j=j+1) begin
                submitted[j]=0; issued[j]=0; accepted_at[j]=0; first_at[j]=0;
            end
        end else begin
            if (desc_valid && !desc_ready) saw_backpressure=1;
            if (desc_valid && desc_ready) begin
                if (submitted[desc_tag]) $fatal(1,"Duplicate live test tag %0d",desc_tag);
                submitted[desc_tag]=1; accepted_total=accepted_total+1;
                accepted_at[desc_tag]=cycle_count;
                saved_dst[desc_tag]=desc_dst_addr; saved_len[desc_tag]=desc_length_bytes;
                saved_priority[desc_tag]=desc_priority_high;
                if (!forbidden_axi[desc_tag])
                    for (k=0;k<int'(desc_length_bytes/8);k=k+1)
                        expected_data[desc_tag][k]=mem.mem[int'(desc_src_addr/8)+k];
            end
            if (period_tick) begin period_high_bytes=0;period_normal_bytes=0;end
            if (dispatch_valid) begin
                if (forbidden_axi[dispatch_tag]) $fatal(1,"Rejected descriptor dispatched");
                if (issued[dispatch_tag]==0) first_at[dispatch_tag]=cycle_count;
                issued[dispatch_tag]=issued[dispatch_tag]+1;
                if (!dut.u_worker.fifo_empty) $fatal(1,"Context switch with nonempty FIFO");
                if (dut.u_worker.active || dut.u_worker.stage_valid)
                    $fatal(1,"Dispatch before prior engine retired");
                if (dispatch_priority_high) period_high_bytes+=int'(dispatch_bytes);
                else period_normal_bytes+=int'(dispatch_bytes);
                if (SCHED_MODE==2 && (period_high_bytes>HIGH_BUDGET_BYTES || period_normal_bytes>NORMAL_BUDGET_BYTES))
                    $fatal(1,"Per-period dispatch budget exceeded");
            end
            if (ar_held && (!arvalid || araddr!==prev_araddr || arlen!==prev_arlen))
                $fatal(1,"AR changed under backpressure");
            if (aw_held && (!awvalid || awaddr!==prev_awaddr || awlen!==prev_awlen))
                $fatal(1,"AW changed under backpressure");
            if (w_held && (!wvalid || {wlast,wstrb,wdata}!==prev_w))
                $fatal(1,"W changed under backpressure");
            ar_held=arvalid&&!arready;prev_araddr=araddr;prev_arlen=arlen;
            aw_held=awvalid&&!awready;prev_awaddr=awaddr;prev_awlen=awlen;
            w_held=wvalid&&!wready;prev_w={wlast,wstrb,wdata};
            if (arvalid && arready) begin
                if (read_beats_left!=0) $fatal(1,"Multiple read bursts unexpectedly outstanding");
                if (int'(araddr[11:0])+(int'(arlen)+1)*8>4096 || arsize!=3 || arburst!=1)
                    $fatal(1,"Invalid read burst");
                read_beats_left=int'(arlen)+1;
            end
            if (rvalid && rready) begin
                if (read_beats_left<=0 || rlast!=(read_beats_left==1)) $fatal(1,"Read beat count mismatch");
                read_beats_left--;
            end
            if (awvalid && awready) begin
                if(read_beats_left>0) begin
                    overlap_jobs++;
                    if(!OVERLAP_ENABLE) $fatal(1,"Sequential mode overlapped");
                end
                if (write_beats_left!=0) $fatal(1,"Multiple write bursts unexpectedly outstanding");
                if (int'(awaddr[11:0])+(int'(awlen)+1)*8>4096 || awsize!=3 || awburst!=1)
                    $fatal(1,"Invalid write burst");
                write_beats_left=int'(awlen)+1;
            end
            if (wvalid && wready) begin
                if (write_beats_left<=0 || wlast!=(write_beats_left==1) || (wstrb!=8'hff && wstrb!=0))
                    $fatal(1,"Write beat count mismatch");
                write_beats_left--;
            end
        end
    end
    // Completion metadata is registered together; sample away from clock edge.
    always @(negedge clk) begin
        if (!rst_n) begin
            completed=0; prior_high_tag=-1;prior_normal_tag=-1;
            for (t=0;t<256;t=t+1) begin seen[t]=0;latency[t]=0;end
        end else if (completion_valid) begin
            if (!submitted[completion_tag] || seen[completion_tag]) $fatal(1,"Missing/duplicate completion tag");
            if (completion_error != expect_error[completion_tag]) $fatal(1,"Wrong error status tag %0d",completion_tag);
            if (completion_priority_high != saved_priority[completion_tag]) $fatal(1,"Wrong completion priority");
            if (completion_latency != cycle_count-1-accepted_at[completion_tag]) $fatal(1,"Latency timestamp mismatch");
            if (completion_service_cycles+completion_wait_cycles != completion_latency) $fatal(1,"Latency decomposition mismatch");
            if (issued[completion_tag]!=0 && completion_first_wait != first_at[completion_tag]-accepted_at[completion_tag])
                $fatal(1,"First wait timestamp overwritten");
            if (!completion_error) begin
                if (completion_bytes!=saved_len[completion_tag] || completion_bursts!=32'(issued[completion_tag]))
                    $fatal(1,"Completed byte/burst accounting mismatch");
                for (t=0;t<int'(saved_len[completion_tag]/8);t=t+1)
                    if (mem.mem[int'(saved_dst[completion_tag]/8)+t] !== expected_data[completion_tag][t])
                        $fatal(1,"DATA MISMATCH tag=%0d beat=%0d",completion_tag,t);
            end
            if (forbidden_axi[completion_tag] && issued[completion_tag]!=0) $fatal(1,"Invalid descriptor reached AXI");
            completed_order[completed]=int'(completion_tag);completed++;
            seen[completion_tag]=1;latency[completion_tag]=completion_latency;passes++;
            $fdisplay(csv,"%0s,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",scenario,SCHED_MODE,
                completion_tag,completion_priority_high,saved_len[completion_tag],completion_bytes,
                completion_latency,completion_first_wait,completion_service_cycles,completion_wait_cycles,
                completion_bursts,completion_error);
            $display("PASS mode=%0d case=%0s tag=%0d err=%0d bytes=%0d latency=%0d first_wait=%0d bursts=%0d",
                SCHED_MODE,scenario,completion_tag,completion_error,completion_bytes,completion_latency,
                completion_first_wait,completion_bursts);
        end
    end
    task automatic reset_case(input logic [8*32-1:0] name);
        begin
            @(negedge clk);rst_n=0;desc_valid=0;stall_enable=0;
            inject_read_error=0;inject_write_error=0;system_load=0;enable_adaptive_burst=1;enable_fast_path=1;
            scenario=name;fault_enable=0;fault_mask=0;
            for (integer x=0;x<256;x++) begin expect_error[x]=0;forbidden_axi[x]=0;end
            repeat(4) @(negedge clk);
            rst_n=1;
            @(negedge clk);
        end
    endtask
    task automatic prepare(input integer s,d,bytes,seed);
        for(integer x=0;x<bytes/8;x++) begin
            mem.mem[s/8+x]=64'hC0DE123400000000 ^ (64'(seed)<<20) ^ 64'(x);
            mem.mem[d/8+x]=64'hDEADDEADDEADDEAD;
        end
    endtask
    task automatic send(input integer id,s,d,bytes,input bit high);
        begin
            @(negedge clk);
            desc_tag=8'(id);desc_src_addr=32'(s);desc_dst_addr=32'(d);
            desc_length_bytes=32'(bytes);desc_priority_high=high;desc_valid=1;
            @(posedge clk);while(!desc_ready) @(posedge clk);
            @(negedge clk);desc_valid=0;
        end
    endtask
    task automatic await_tag(input integer id);
        begin while(!seen[id]) @(negedge clk); @(negedge clk);end
    endtask
    task automatic await_count(input integer n);
        begin while(completed<n) @(negedge clk);@(negedge clk);
            if (completed!=n || accepted_total!=n) $fatal(1,"Lost completion");
        end
    endtask
    initial begin
        #5000000;$fatal(1,"FINAL watchdog timeout");
    end
    integer fault_cases=0, fault_stalls=0;
    always @(posedge clk) if(rst_n && fault_enable && wvalid && !wready) fault_stalls++;
    task automatic check_fault(input logic [71:0] mask,input integer beat,input bit double_error);
        reset_case(double_error ? "double_bit" : "single_bit");
        stall_enable=1;fault_enable=1;fault_src_addr=1024;fault_beat=9'(beat);fault_mask=mask;
        expect_error[1]=double_error;
        prepare(1024,32768,128,200+fault_cases);
        send(1,1024,32768,128,1);await_tag(1);
        if(completion_error_flags != (double_error ? 8 : 0) ||
           completion_corrected_count != (double_error ? 0 : 1) ||
           completion_uncorrectable_count != (double_error ? 1 : 0)) $fatal(1,"ECC metadata");
        if(double_error) begin
            if(completion_bytes!=0 || completion_bursts!=0) $fatal(1,"Failed burst confirmed");
            if(mem.mem[4096+beat]!=64'hDEADDEADDEADDEAD) $fatal(1,"Corrupt beat escaped");
            for(integer x=0;x<16;x++)
                if(mem.mem[4096+x]!==64'hDEADDEADDEADDEAD && mem.mem[4096+x]!==expected_data[1][x])
                    $fatal(1,"Unexpected corrupt destination");
        end
        fault_enable=0;prepare(2048,33792,64,201+fault_cases);
        send(2,2048,33792,64,0);await_tag(2);
        if(completion_error_flags!=0 || completion_corrected_count!=0 || completion_uncorrectable_count!=0)
            $fatal(1,"ECC state leaked to next descriptor");
        fault_cases++;
    endtask
    initial begin
        if(!$value$plusargs("csv=%s",csv_name)) csv_name=$sformatf("faults%0d.csv",OVERLAP_ENABLE);
        csv=$fopen(csv_name,"w");
        if(csv==0) $fatal(1,"Cannot open fault CSV");
        $fdisplay(csv,"scenario,mode,tag,high_priority,requested_bytes,confirmed_bytes,latency_cycles,first_wait_cycles,service_cycles,wait_cycles,bursts,error");
        for(integer x=0;x<72;x++) check_fault(72'b1<<x,x%16,0);
        for(integer x=0;x<72;x++) for(integer y=x+1;y<72;y++)
            check_fault((72'b1<<x)^(72'b1<<y),(x+y)%16,1);
        // Accumulated ECC count survives burst boundaries and context switches.
        reset_case("ecc_across_contexts");stall_enable=1;fault_enable=1;
        fault_src_addr=1152;fault_beat=3;fault_mask=72'b1<<17;
        prepare(1024,32768,384,900);prepare(4096,40960,32,901);
        send(1,1024,32768,384,0);wait(arvalid && arready);
        send(2,4096,40960,32,1);await_tag(2);
        if(completion_corrected_count!=0) $fatal(1,"Other context inherited correction");
        await_tag(1);
        if(completion_corrected_count!=1 || completion_uncorrectable_count!=0 || completion_error_flags!=0)
            $fatal(1,"Correction count lost across context switch");
        // ECC and AXI error causes are cumulative within a burst.
        reset_case("combined_faults");stall_enable=1;fault_enable=1;
        fault_src_addr=1024;fault_beat=2;fault_mask=72'b11;
        inject_read_error=1;read_error_addr=1024;read_error_beat=5;
        inject_write_error=1;write_error_addr=32768;expect_error[1]=1;
        prepare(1024,32768,128,902);send(1,1024,32768,128,1);await_tag(1);
        if(completion_error_flags!=14 || completion_uncorrectable_count!=1) $fatal(1,"Combined fault flags");
        if(fault_stalls==0) $fatal(1,"Faults under W backpressure not exercised");
        $display("DMA_FAULT PASS overlap=%0d fault_cases=%0d checked_completions=%0d fault_W_stalls=%0d",OVERLAP_ENABLE,fault_cases,passes,fault_stalls);
        $fclose(csv);$finish;
    end
endmodule
