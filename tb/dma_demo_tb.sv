`timescale 1ns/1ps
module dma_demo_tb;
    logic clk=0,btnC=1;
    logic [1:0] sw=0;
    logic [7:0] led;
    always #5 clk=~clk;
    dma_basys3_demo dut(.*);
    initial begin
        for(integer mode=0;mode<4;mode++) begin
            @(negedge clk);btnC=1;sw=2'(mode);
            repeat(5) @(negedge clk);btnC=0;
            repeat(5) @(negedge clk);
            wait(!led[0]);@(negedge clk);
            if(!led[1] || led[2] || !led[5] || !led[6] || led[3]!=(mode==1) || led[4]!=(mode>=2))
                $fatal(1,"Demo mode %0d LEDs=%h",mode,led);
            $display("DEMO PASS mode=%0d led=%h",mode,led);
        end
        $display("DEMO_ALL PASS modes=4");$finish;
    end
    initial begin #5000000;$fatal(1,"Demo watchdog");end
endmodule
