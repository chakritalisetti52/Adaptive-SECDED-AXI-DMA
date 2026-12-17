`timescale 1ns/1ps
// DMA-local adaptation of AXI-REALM budgeting/fragmentation principles.
// No AXI transaction is preempted. The worker must complete a whole copy burst
// and retire its write response before this module selects another context.
module dma_budget_scheduler #(
    parameter int QUEUE_DEPTH = 4,
    parameter int TAG_WIDTH = 8,
    parameter int FIFO_DEPTH = 32,
    parameter int SCHED_MODE = 2, // 0: run to completion; 1: burst priority; 2: budgets
    parameter int PERIOD_CYCLES = 512,
    parameter int HIGH_BUDGET_BYTES = 128,
    parameter int NORMAL_BUDGET_BYTES = 256
)(
    input logic clk, rst_n,
    input logic desc_valid,
    output logic desc_ready,
    input logic [31:0] desc_src_addr, desc_dst_addr, desc_length_bytes,
    input logic desc_priority_high,
    input logic [TAG_WIDTH-1:0] desc_tag,
    input logic [8:0] policy_beats,
    input logic ingress_fast_allowed,
    output logic job_valid,
    input logic job_ready,
    output logic [31:0] job_src_addr, job_dst_addr, job_length_bytes,
    output logic job_priority_high,
    input logic job_done, job_error,
    input logic [3:0] job_error_flags,
    input logic [31:0] job_corrected_count,job_uncorrectable_count,
    output logic busy,
    output logic completion_valid, completion_error,
    output logic [3:0] completion_error_flags,
    output logic [31:0] completion_corrected_count,completion_uncorrectable_count,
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
    output logic [63:0] cycle_count
);
    localparam int N = 2*QUEUE_DEPTH;
    typedef enum logic [1:0] {PICK, ISSUE, WAIT_JOB} state_t;
    state_t state;
    // Class 0 = normal, class 1 = high. Queue heads retain paused contexts.
    logic [31:0] src [0:N-1], dst [0:N-1], remaining [0:N-1];
    logic [31:0] copied [0:N-1], bursts [0:N-1];
    logic [TAG_WIDTH-1:0] tag [0:N-1];
    logic [31:0] corrected [0:N-1],uncorrectable [0:N-1];
    logic invalid [0:N-1], started [0:N-1];
    logic [63:0] accepted [0:N-1], first_wait [0:N-1], service [0:N-1];
    integer head [0:1], tail [0:1], count [0:1];
    logic [31:0] budget [0:1];
    logic [31:0] period_counter;
    logic lock_valid, lock_class, active_class;
    integer active_index, pick_class, pick_index;
    integer enqueue_index, c, i, burst_choice, fast_burst_choice;
    logic input_invalid;
    logic pick_valid, eligible0, eligible1, push;
    logic pop [0:1];
    logic [31:0] active_bytes;
    logic [63:0] job_start_cycle;
    logic [32:0] src_end, dst_end;

    assign high_budget_remaining = budget[1];
    assign normal_budget_remaining = budget[0];
    assign high_queue_count = 32'(count[1]);
    assign normal_queue_count = 32'(count[0]);
    assign desc_ready = rst_n && count[desc_priority_high] < QUEUE_DEPTH;
    assign push = desc_valid && desc_ready;
    assign busy = (count[0] != 0) || (count[1] != 0) || (state != PICK);
    assign job_valid = rst_n && state == ISSUE;
    assign period_tick = rst_n && period_counter == PERIOD_CYCLES-1;
    assign dispatch_valid = job_valid && job_ready;
    assign dispatch_priority_high = active_class;
    assign dispatch_tag = tag[active_index];
    assign dispatch_bytes = active_bytes;

    always_comb begin
        enqueue_index = int'(desc_priority_high)*QUEUE_DEPTH + tail[desc_priority_high];
        src_end = {1'b0,desc_src_addr} + {1'b0,desc_length_bytes};
        dst_end = {1'b0,desc_dst_addr} + {1'b0,desc_length_bytes};
        input_invalid = desc_length_bytes==0 || desc_length_bytes[2:0]!=0 ||
            desc_src_addr[2:0]!=0 || desc_dst_addr[2:0]!=0 ||
            src_end>33'h100000000 || dst_end>33'h100000000;
        fast_burst_choice = int'(policy_beats);
        if(fast_burst_choice<1) fast_burst_choice=1;
        if(fast_burst_choice>256) fast_burst_choice=256;
        if(fast_burst_choice>FIFO_DEPTH) fast_burst_choice=FIFO_DEPTH;
        if(fast_burst_choice>int'(desc_length_bytes>>3)) fast_burst_choice=int'(desc_length_bytes>>3);
        if(fast_burst_choice>((4096-int'(desc_src_addr[11:0]))>>3))
            fast_burst_choice=(4096-int'(desc_src_addr[11:0]))>>3;
        if(fast_burst_choice>((4096-int'(desc_dst_addr[11:0]))>>3))
            fast_burst_choice=(4096-int'(desc_dst_addr[11:0]))>>3;
        if(SCHED_MODE==2 && fast_burst_choice>int'(budget[1]>>3)) fast_burst_choice=int'(budget[1]>>3);
        eligible0 = count[0] != 0 &&
                    (invalid[head[0]] || SCHED_MODE != 2 || budget[0] >= 8);
        eligible1 = count[1] != 0 &&
                    (invalid[QUEUE_DEPTH+head[1]] || SCHED_MODE != 2 || budget[1] >= 8);
        pick_class = eligible1 ? 1 : 0;
        pick_valid = eligible0 || eligible1;
        if (SCHED_MODE == 0 && lock_valid) begin
            pick_class = int'(lock_class);
            pick_valid = count[lock_class] != 0;
        end
        pick_index = pick_class*QUEUE_DEPTH + head[pick_class];
        burst_choice = int'(policy_beats);
        if (burst_choice < 1) burst_choice = 1;
        if (burst_choice > 256) burst_choice = 256;
        if (burst_choice > FIFO_DEPTH) burst_choice = FIFO_DEPTH;
        if (burst_choice > int'(remaining[pick_index] >> 3))
            burst_choice = int'(remaining[pick_index] >> 3);
        if (burst_choice > ((4096-int'(src[pick_index][11:0])) >> 3))
            burst_choice = (4096-int'(src[pick_index][11:0])) >> 3;
        if (burst_choice > ((4096-int'(dst[pick_index][11:0])) >> 3))
            burst_choice = (4096-int'(dst[pick_index][11:0])) >> 3;
        if (SCHED_MODE == 2 && burst_choice > int'(budget[pick_class] >> 3))
            burst_choice = int'(budget[pick_class] >> 3);
        pop[0] = 0; pop[1] = 0;
        if (state == PICK && pick_valid && invalid[pick_index]) pop[pick_class] = 1;
        if (state == WAIT_JOB && (job_done || job_error) &&
            (job_error || remaining[active_index] == active_bytes)) pop[active_class] = 1;
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state <= PICK; cycle_count <= 0; period_counter <= 0;
            budget[0] <= NORMAL_BUDGET_BYTES; budget[1] <= HIGH_BUDGET_BYTES;
            lock_valid <= 0; lock_class <= 0; active_class <= 0; active_index <= 0;
            active_bytes <= 0; job_start_cycle <= 0;
            job_src_addr <= 0; job_dst_addr <= 0; job_length_bytes <= 0;
            job_priority_high <= 0;
            completion_valid <= 0; completion_error <= 0; completion_tag <= 0;
            completion_error_flags<=0;completion_corrected_count<=0;completion_uncorrectable_count<=0;
            completion_priority_high <= 0; completion_bytes <= 0; completion_bursts <= 0;
            completion_latency <= 0; completion_first_wait <= 0;
            completion_service_cycles <= 0; completion_wait_cycles <= 0;
            for (c=0; c<2; c=c+1) begin head[c] <= 0; tail[c] <= 0; count[c] <= 0; end
            for (i=0; i<N; i=i+1) begin
                src[i]<=0; dst[i]<=0; remaining[i]<=0; copied[i]<=0; bursts[i]<=0;
                tag[i]<=0; invalid[i]<=0; started[i]<=0;corrected[i]<=0;uncorrectable[i]<=0;
                accepted[i]<=0; first_wait[i]<=0; service[i]<=0;
            end
        end else begin
            cycle_count <= cycle_count + 1;
            completion_valid <= 0;
            if (period_tick) begin
                period_counter <= 0;
                budget[0] <= NORMAL_BUDGET_BYTES; budget[1] <= HIGH_BUDGET_BYTES;
            end else period_counter <= period_counter + 1;

            for (c=0; c<2; c=c+1) begin
                case ({(push && int'(desc_priority_high)==c),pop[c]})
                    2'b10: count[c] <= count[c]+1;
                    2'b01: count[c] <= count[c]-1;
                    default: ;
                endcase
                if (pop[c]) head[c] <= head[c]==QUEUE_DEPTH-1 ? 0 : head[c]+1;
            end
            if (push) begin
                src[enqueue_index] <= desc_src_addr; dst[enqueue_index] <= desc_dst_addr;
                remaining[enqueue_index] <= desc_length_bytes; tag[enqueue_index] <= desc_tag;
                invalid[enqueue_index] <= input_invalid;
                copied[enqueue_index]<=0; bursts[enqueue_index]<=0; started[enqueue_index]<=0;
                accepted[enqueue_index]<=cycle_count; first_wait[enqueue_index]<=0;
                service[enqueue_index]<=0;corrected[enqueue_index]<=0;uncorrectable[enqueue_index]<=0;
                tail[desc_priority_high] <= tail[desc_priority_high]==QUEUE_DEPTH-1 ? 0 : tail[desc_priority_high]+1;
            end
            case (state)
                PICK: if (pick_valid) begin
                    if (invalid[pick_index]) begin
                        completion_valid <= 1; completion_error <= 1;
                        completion_error_flags<=1;completion_corrected_count<=0;completion_uncorrectable_count<=0;
                        completion_tag <= tag[pick_index]; completion_priority_high <= 1'(pick_class);
                        completion_bytes <= 0; completion_bursts <= 0;
                        completion_latency <= cycle_count-accepted[pick_index];
                        completion_first_wait <= cycle_count-accepted[pick_index];
                        completion_service_cycles <= 0;
                        completion_wait_cycles <= cycle_count-accepted[pick_index];
                        lock_valid <= 0;
                    end else begin
                        active_class <= 1'(pick_class); active_index <= pick_index;
                        active_bytes <= 32'(burst_choice*8);
                        job_src_addr <= src[pick_index]; job_dst_addr <= dst[pick_index];
                        job_length_bytes <= 32'(burst_choice*8);
                        job_priority_high <= 1'(pick_class);
                        state <= ISSUE;
                        if (SCHED_MODE==0) begin lock_valid<=1; lock_class<=1'(pick_class); end
                    end
                end else if (push && ingress_fast_allowed && desc_priority_high && !input_invalid &&
                             count[0]==0 && count[1]==0 && fast_burst_choice>0) begin
                    // Genuine idle ingress bypass: enqueue context and prepare its
                    // first job on the SAME edge, avoiding a later PICK cycle.
                    active_class <= 1; active_index <= enqueue_index;
                    active_bytes <= 32'(fast_burst_choice*8);
                    job_src_addr <= desc_src_addr; job_dst_addr <= desc_dst_addr;
                    job_length_bytes <= 32'(fast_burst_choice*8); job_priority_high <= 1;
                    state <= ISSUE;
                    if(SCHED_MODE==0) begin lock_valid<=1;lock_class<=1;end
                end
                ISSUE: if (job_ready) begin
                    job_start_cycle <= cycle_count;
                    if (!started[active_index]) begin
                        first_wait[active_index] <= cycle_count-accepted[active_index];
                        started[active_index] <= 1;
                    end
                    // Charge at dispatch, not completion. Failed bursts consume budget.
                    // A refill concurrent with dispatch is charged against the NEW period.
                    if (SCHED_MODE==2) begin
                        if (period_tick)
                            budget[active_class] <= (active_class ? HIGH_BUDGET_BYTES : NORMAL_BUDGET_BYTES)-active_bytes;
                        else budget[active_class] <= budget[active_class]-active_bytes;
                    end
                    state <= WAIT_JOB;
                end
                WAIT_JOB: if (job_done || job_error) begin
                    state <= PICK;
                    corrected[active_index]<=corrected[active_index]+job_corrected_count;
                    uncorrectable[active_index]<=uncorrectable[active_index]+job_uncorrectable_count;
                    service[active_index] <= service[active_index] + cycle_count-job_start_cycle;
                    if (job_error || remaining[active_index]==active_bytes) begin
                        completion_valid <= 1; completion_error <= job_error;
                        completion_error_flags<=job_error_flags;
                        completion_corrected_count<=corrected[active_index]+job_corrected_count;
                        completion_uncorrectable_count<=uncorrectable[active_index]+job_uncorrectable_count;
                        completion_tag <= tag[active_index]; completion_priority_high <= active_class;
                        completion_bytes <= copied[active_index] + (job_error ? 0 : active_bytes);
                        completion_bursts <= bursts[active_index] + (job_error ? 0 : 1);
                        completion_latency <= cycle_count-accepted[active_index];
                        completion_first_wait <= first_wait[active_index];
                        completion_service_cycles <= service[active_index]+cycle_count-job_start_cycle;
                        completion_wait_cycles <= cycle_count-accepted[active_index] -
                            (service[active_index]+cycle_count-job_start_cycle);
                        lock_valid <= 0;
                    end else begin
                        src[active_index] <= src[active_index]+active_bytes;
                        dst[active_index] <= dst[active_index]+active_bytes;
                        remaining[active_index] <= remaining[active_index]-active_bytes;
                        copied[active_index] <= copied[active_index]+active_bytes;
                        bursts[active_index] <= bursts[active_index]+1;
                    end
                end
                default: state <= PICK;
            endcase
        end
    end
    // synthesis translate_off
    initial begin
        if (QUEUE_DEPTH<1 || FIFO_DEPTH<1 || SCHED_MODE<0 || SCHED_MODE>2 || PERIOD_CYCLES<1)
            $fatal(1,"Invalid scheduler parameters");
        if (HIGH_BUDGET_BYTES<8 || NORMAL_BUDGET_BYTES<8 ||
            HIGH_BUDGET_BYTES%8!=0 || NORMAL_BUDGET_BYTES%8!=0)
            $fatal(1,"Budgets must be positive multiples of 8 payload bytes");
    end
    always @(posedge clk) if (rst_n && dispatch_valid) begin
        if (active_bytes==0 || active_bytes>FIFO_DEPTH*8) $fatal(1,"Unsafe burst size");
        if (SCHED_MODE==2 && !period_tick && active_bytes>budget[active_class])
            $fatal(1,"Budget underflow");
    end
    // synthesis translate_on
endmodule
