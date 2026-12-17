`timescale 1ns/1ps
// Extended Hamming (72,64). Positions 1..71 map to bits 0..70.
// Powers of two are Hamming parity; bit 71 is overall even parity.
module secded_64_encode(input logic [63:0] data_in, output logic [71:0] code_out);
    integer d;
    always_comb begin
        code_out='0; d=0;
        for(integer p=1;p<=71;p++) begin
            if((p & (p-1))!=0) begin code_out[p-1]=data_in[d]; d++; end
        end
        for(integer b=0;b<7;b++) begin
            for(integer p=1;p<=71;p++) begin
                if((p & (1<<b))!=0 && p!=(1<<b))
                    code_out[(1<<b)-1]=code_out[(1<<b)-1]^code_out[p-1];
            end
        end
        code_out[71]=^code_out[70:0];
    end
endmodule
module secded_64_decode(
    input logic [71:0] code_in,
    output logic [63:0] data_out,
    output logic corrected, uncorrectable,
    output logic [6:0] syndrome
);
    logic [71:0] repaired;
    logic odd;
    integer d;
    always_comb begin
        syndrome='0;
        for(integer b=0;b<7;b++)
            for(integer p=1;p<=71;p++)
                if((p & (1<<b))!=0) syndrome[b]=syndrome[b]^code_in[p-1];
        odd=^code_in; repaired=code_in; corrected=0; uncorrectable=0;
        if(odd) begin
            if(syndrome==0) begin repaired[71]=~code_in[71]; corrected=1; end
            else if(syndrome<=71) begin repaired[int'(syndrome)-1]=~code_in[int'(syndrome)-1]; corrected=1; end
            else uncorrectable=1;
        end else if(syndrome!=0) uncorrectable=1;
        data_out='0; d=0;
        for(integer p=1;p<=71;p++)
            if((p & (p-1))!=0) begin data_out[d]=repaired[p-1]; d++; end
    end
endmodule
