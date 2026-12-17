`timescale 1ns/1ps
module axi_memory_model_stress #(
    parameter int ADDR_WIDTH = 32,
    parameter int DATA_WIDTH = 64,
    parameter int MEM_WORDS  = 8192
)(
    input  logic                  clk,
    input  logic                  rst_n,
    input logic stall_enable,
    input logic inject_read_error, inject_write_error,
    input logic [31:0] read_error_addr, write_error_addr,
    input logic [8:0] read_error_beat,

    input  logic [ADDR_WIDTH-1:0] s_axi_araddr,
    input  logic [7:0]            s_axi_arlen,
    input  logic [2:0]            s_axi_arsize,
    input  logic [1:0]            s_axi_arburst,
    input  logic                  s_axi_arvalid,
    output logic                  s_axi_arready,
    output logic [DATA_WIDTH-1:0] s_axi_rdata,
    output logic [1:0]            s_axi_rresp,
    output logic                  s_axi_rlast,
    output logic                  s_axi_rvalid,
    input  logic                  s_axi_rready,

    input  logic [ADDR_WIDTH-1:0] s_axi_awaddr,
    input  logic [7:0]            s_axi_awlen,
    input  logic [2:0]            s_axi_awsize,
    input  logic [1:0]            s_axi_awburst,
    input  logic                  s_axi_awvalid,
    output logic                  s_axi_awready,
    input  logic [DATA_WIDTH-1:0] s_axi_wdata,
    input  logic [DATA_WIDTH/8-1:0] s_axi_wstrb,
    input  logic                  s_axi_wlast,
    input  logic                  s_axi_wvalid,
    output logic                  s_axi_wready,
    output logic [1:0]            s_axi_bresp,
    output logic                  s_axi_bvalid,
    input  logic                  s_axi_bready
);
    localparam int BYTES_PER_BEAT = DATA_WIDTH/8;
    localparam int ADDR_LSB = $clog2(BYTES_PER_BEAT);
    logic [DATA_WIDTH-1:0] mem [0:MEM_WORDS-1];

    logic rd_active;
    logic [ADDR_WIDTH-1:0] rd_addr_q;
    logic [8:0] rd_total, rd_idx;

    logic wr_active;
    logic [ADDR_WIDTH-1:0] wr_addr_q;
    logic [8:0] wr_total, wr_idx;
    integer k;
    logic [31:0] rng;
    logic [31:0] seed_value;
    initial begin
        seed_value = 32'h67ab1234;
        if ($value$plusargs("seed=%d",seed_value)) begin end
        if (seed_value == 0) seed_value = 1;
    end
    always_ff @(posedge clk) begin
        if (!rst_n) rng <= seed_value;
        else rng <= {rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
    end

    assign s_axi_arready = !rd_active && !s_axi_rvalid && (!stall_enable || rng[1:0]!=0);
    assign s_axi_awready = !wr_active && !s_axi_bvalid && (!stall_enable || rng[3:2]!=0);
    assign s_axi_wready  = wr_active && !s_axi_bvalid && (!stall_enable || rng[5:4]!=0);

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            rd_active <= 1'b0;
            rd_addr_q <= '0;
            rd_total <= '0;
            rd_idx <= '0;
            s_axi_rdata <= '0;
            s_axi_rresp <= 2'b00;
            s_axi_rlast <= 1'b0;
            s_axi_rvalid <= 1'b0;
        end else begin
            if (s_axi_arvalid && s_axi_arready) begin
                rd_active <= 1'b1;
                rd_addr_q <= s_axi_araddr;
                rd_total <= {1'b0,s_axi_arlen} + 1'b1;
                rd_idx <= 0;
            end

            if (!s_axi_rvalid && rd_active && (!stall_enable || rng[7:6]!=0)) begin
                s_axi_rdata <= mem[int'(rd_addr_q >> ADDR_LSB) + int'(rd_idx)];
                s_axi_rresp <= (inject_read_error && rd_addr_q==read_error_addr && rd_idx==read_error_beat) ? 2'b10 : 2'b00;
                s_axi_rlast <= (rd_idx == rd_total - 1'b1);
                s_axi_rvalid <= 1'b1;
            end else if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid <= 1'b0;
                if (s_axi_rlast) begin
                    rd_active <= 1'b0;
                    s_axi_rlast <= 1'b0;
                end else begin
                    rd_idx <= rd_idx + 1'b1;
                end
            end
        end
    end

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            wr_active <= 1'b0;
            wr_addr_q <= '0;
            wr_total <= '0;
            wr_idx <= '0;
            s_axi_bresp <= 2'b00;
            s_axi_bvalid <= 1'b0;
        end else begin
            if (s_axi_awvalid && s_axi_awready) begin
                wr_active <= 1'b1;
                wr_addr_q <= s_axi_awaddr;
                wr_total <= {1'b0,s_axi_awlen} + 1'b1;
                wr_idx <= 0;
            end

            if (s_axi_wvalid && s_axi_wready) begin
                for (k=0; k<DATA_WIDTH/8; k=k+1)
                    if (s_axi_wstrb[k])
                        mem[int'(wr_addr_q >> ADDR_LSB) + int'(wr_idx)][8*k +: 8] <= s_axi_wdata[8*k +: 8];

                if (s_axi_wlast) begin
                    wr_active <= 1'b0;
                    s_axi_bresp <= (wr_idx != wr_total-1'b1 || (inject_write_error && wr_addr_q==write_error_addr)) ? 2'b10 : 2'b00;
                    s_axi_bvalid <= 1'b1;
                end else begin
                    wr_idx <= wr_idx + 1'b1;
                end
            end

            if (s_axi_bvalid && s_axi_bready)
                s_axi_bvalid <= 1'b0;
        end
    end
endmodule
