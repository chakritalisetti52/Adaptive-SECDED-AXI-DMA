`timescale 1ns/1ps
module secded_64_tb;
    logic [63:0] data_in,data_out;
    logic [71:0] code,damaged;
    logic corrected,uncorrectable;
    logic [6:0] syndrome;
    integer tests=0;
    secded_64_encode enc(.data_in,.code_out(code));
    secded_64_decode dec(.code_in(damaged),.data_out,.corrected,.uncorrectable,.syndrome);
    initial begin
        for(integer pattern=0;pattern<8;pattern++) begin
            case(pattern)
                0:data_in=0;
                1:data_in='1;
                2:data_in=64'haaaaaaaaaaaaaaaa;
                3:data_in=64'h5555555555555555;
                4:data_in=64'h0123456789abcdef;
                5:data_in=64'h8000000000000001;
                6:data_in=64'h0000ffff0000ffff;
                default:data_in=64'hc0ffee123456789a;
            endcase
            #1;damaged=code;#1;
            if(data_out!==data_in || corrected || uncorrectable || syndrome!=0) $fatal(1,"Clean ECC");
            tests++;
            for(integer i=0;i<72;i++) begin
                damaged=code ^ (72'b1<<i);#1;
                if(data_out!==data_in || !corrected || uncorrectable) $fatal(1,"Single bit %0d",i);
                tests++;
                for(integer j=i+1;j<72;j++) begin
                    damaged=code ^ (72'b1<<i) ^ (72'b1<<j);#1;
                    if(corrected || !uncorrectable) $fatal(1,"Double bits %0d,%0d",i,j);
                    tests++;
                end
            end
        end
        $display("SECDED PASS checks=%0d patterns=8 singles=576 doubles=20448 clean=8",tests);
        $finish;
    end
endmodule
