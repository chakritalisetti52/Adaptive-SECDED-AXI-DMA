`timescale 1ns/1ps
module budget_epoch_tb;
    logic clk=0,rst_n=0;
    always #5 clk=~clk;
    logic desc_valid=0,desc_ready,job_valid,job_ready=0,job_done=0;
    logic [31:0] job_src_addr,job_dst_addr,job_length_bytes;
    logic job_priority_high,completion_valid,completion_error;
    logic [31:0] completion_bytes,high_budget_remaining;
    logic dispatch_valid,period_tick;
    logic [31:0] dispatch_bytes;
    integer total=0, grants=0,period_used=0,remaining_delay=0;
    logic first_dispatch=1;
    dma_budget_scheduler #(.QUEUE_DEPTH(1),.PERIOD_CYCLES(7),
        .HIGH_BUDGET_BYTES(24),.NORMAL_BUDGET_BYTES(40)) dut (
        .clk,.rst_n,.desc_valid,.desc_ready,.desc_src_addr(32'h100),
        .desc_dst_addr(32'h800),.desc_length_bytes(32'd64),
        .desc_priority_high(1'b1),.desc_tag(8'd19),.policy_beats(9'd16),
        .ingress_fast_allowed(1'b0),.job_valid,.job_ready,.job_src_addr,.job_dst_addr,.job_length_bytes,
        .job_priority_high,.job_done,.job_error(1'b0),.busy(),
        .job_error_flags(4'b0),.job_corrected_count(32'b0),.job_uncorrectable_count(32'b0),
        .completion_error_flags(),.completion_corrected_count(),.completion_uncorrectable_count(),
        .completion_valid,.completion_error,.completion_tag(),.completion_priority_high(),
        .completion_bytes,.completion_bursts(),.completion_latency(),.completion_first_wait(),
        .completion_service_cycles(),.completion_wait_cycles(),.high_budget_remaining,
        .normal_budget_remaining(),.high_queue_count(),.normal_queue_count(),
        .dispatch_valid,.dispatch_priority_high(),.dispatch_tag(),.dispatch_bytes,
        .period_tick,.cycle_count()
    );
    always @(posedge clk) if(rst_n) begin
        job_done<=0;
        if(period_tick) period_used=0;
        if(dispatch_valid) begin
            if(first_dispatch && !period_tick) $fatal(1,"Epoch collision not exercised");
            if(job_src_addr != 32'h100+32'(total) || job_dst_addr != 32'h800+32'(total))
                $fatal(1,"Saved context address mismatch");
            period_used+=int'(dispatch_bytes);
            if(period_used>24 || dispatch_bytes==0) $fatal(1,"Budget overspend");
            total+=int'(dispatch_bytes);grants++;remaining_delay=3;
            if(first_dispatch) begin
                first_dispatch=0;
                #1;if(high_budget_remaining!=0) $fatal(1,"Refill/dispatch collision lost debit");
            end
        end else if(remaining_delay>0) begin
            remaining_delay--;
            if(remaining_delay==0) job_done<=1;
        end
    end
    initial begin
        repeat(4) @(negedge clk);rst_n=1;
        @(negedge clk);desc_valid=1;
        @(posedge clk);if(!desc_ready) $fatal(1,"Unexpected initial backpressure");
        @(negedge clk);desc_valid=0;
        wait(job_valid);
        // Hold ISSUE until the next refill edge, testing valid stability too.
        @(negedge clk);while(!period_tick) @(negedge clk);
        job_ready=1;
        wait(completion_valid);#1;
        if(completion_error || completion_bytes!=64 || total!=64 || grants!=3)
            $fatal(1,"Epoch test accounting failed");
        $display("BUDGET_EPOCH PASS: refill+dispatch debit, 24/24/16-byte fragments, queue depth 1");
        $finish;
    end
    initial begin #20000;$fatal(1,"Epoch watchdog");end
endmodule
