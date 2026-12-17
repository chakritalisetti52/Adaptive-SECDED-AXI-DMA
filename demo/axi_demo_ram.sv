`timescale 1ns/1ps
// Synthesizable 16 KiB, single-clock demo memory; not a general AXI RAM IP.
// Address domain 0x0000..0x3fff, full-width aligned INCR bursts only.
// Initialization/probe ports are used only while the DMA is idle.
module axi_demo_ram(
    input logic clk,rst_n,
    input logic init_we,input logic [10:0] init_addr,input logic [63:0] init_data,
    input logic [10:0] probe_addr,output logic [63:0] probe_data,
    input logic [31:0] araddr,input logic [7:0] arlen,input logic arvalid,output logic arready,
    output logic [63:0] rdata,output logic [1:0] rresp,output logic rlast,rvalid,input logic rready,
    input logic [31:0] awaddr,input logic [7:0] awlen,input logic awvalid,output logic awready,
    input logic [63:0] wdata,input logic [7:0] wstrb,input logic wlast,wvalid,output logic wready,
    output logic [1:0] bresp,output logic bvalid,input logic bready
);
    (* ram_style="block" *) logic [63:0] mem[0:2047];
    logic rd_active,rd_pending,wr_active;
    logic [10:0] rd_index,wr_index,ram_addr;
    logic [8:0] rd_left,wr_left;
    logic [63:0] ram_data;
    assign ram_addr=rd_active ? rd_index : probe_addr;
    assign probe_data=ram_data;
    always_ff @(posedge clk) begin
        ram_data<=mem[ram_addr];
        if(init_we) mem[init_addr]<=init_data;
        else if(wvalid && wready)
            for(integer b=0;b<8;b++) if(wstrb[b]) mem[wr_index][b*8+:8]<=wdata[b*8+:8];
    end
    assign arready=rst_n && !init_we && !rd_active && !rvalid;
    assign awready=rst_n && !init_we && !wr_active && !bvalid;
    assign wready=rst_n && !init_we && wr_active && !bvalid;
    assign rresp=0;
    always_ff @(posedge clk) begin
        if(!rst_n) begin
            rd_active<=0;rd_pending<=0;wr_active<=0;rd_index<=0;wr_index<=0;
            rd_left<=0;wr_left<=0;rdata<=0;rlast<=0;rvalid<=0;bvalid<=0;bresp<=0;
        end else begin
            if(arvalid && arready) begin rd_active<=1;rd_index<=araddr[13:3];rd_left<={1'b0,arlen}+1'b1;end
            if(rd_active && !rvalid && !rd_pending) rd_pending<=1;
            if(rd_pending) begin rdata<=ram_data;rvalid<=1;rlast<=rd_left==1;rd_pending<=0;end
            if(rvalid && rready) begin
                rvalid<=0;rd_index<=rd_index+1'b1;rd_left<=rd_left-1'b1;
                if(rlast) rd_active<=0;
            end
            if(awvalid && awready) begin wr_active<=1;wr_index<=awaddr[13:3];wr_left<={1'b0,awlen}+1'b1;end
            if(wvalid && wready) begin
                wr_index<=wr_index+1'b1;wr_left<=wr_left-1'b1;
                if(wlast) begin wr_active<=0;bvalid<=1;bresp<=wr_left==1 ? 2'b0 : 2'b10;end
            end
            if(bvalid && bready) bvalid<=0;
        end
    end
    // synthesis translate_off
    always @(posedge clk) if(rst_n) begin
        if(arvalid && arready && (araddr[31:14]!=0 || araddr[2:0]!=0)) $fatal(1,"Demo AR range");
        if(awvalid && awready && (awaddr[31:14]!=0 || awaddr[2:0]!=0)) $fatal(1,"Demo AW range");
        if(init_we && (rd_active || wr_active)) $fatal(1,"Demo init/DMA conflict");
    end
    // synthesis translate_on
endmodule
