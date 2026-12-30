`timescale 1ns/1ps
module tb;
    `include "sizes.vh"
    reg clk=0, reset=1;
    wire [31:0] pc, addr, wdata, commit_pc, value;
    wire [4:0] rd;
    wire mem_write, mem_read, commit, write_rd, halted, stall, flush;
    reg [31:0] rom [0:N+2], memory [0:63], expected [0:63];
    reg [71:0] trace [0:R-1];
    reg [63:0] stores [0:S-1];
    wire [31:0] insn = pc/4<N+3 ? rom[pc/4] : 0;
    wire [31:0] rdata = memory[addr[7:2]];
    core dut(clk,reset,pc,insn,addr,wdata,mem_write,mem_read,rdata,
             commit,write_rd,halted,stall,flush,commit_pc,value,rd);
    always @(posedge clk) if (mem_write) memory[addr[7:2]] <= wdata;
    always #5 clk=~clk;
    integer i, retired, writes, stalls, redirects, cycles, test, logfd;
    initial begin
        $readmemh("build/program.hex",rom,0,N-1);
        $readmemh("build/retire.hex",trace);
        $readmemh("build/stores.hex",stores);
        $readmemh("build/memory.hex",expected);
        if (!$value$plusargs("case=%d",test)) test=0;
        case (test)
            0: rom[N]=0;              // illegal opcode
            1: rom[N]=32'h00202083;   // misaligned LW
            2: rom[N]=32'h00102123;   // misaligned SW
            3: rom[N]=32'h002000ef;   // misaligned JAL
            4: rom[N]=32'h021080b3;   // unsupported MUL
            default: $fatal(1,"invalid test");
        endcase
        rom[N+1]=32'h00102023;  // must never store after fault
        rom[N+2]=0;
        if (test==0) begin
            $dumpfile("build/trace.vcd");
            $dumpvars(1,tb);
            logfd=$fopen("build/trace.txt","w");
            $fdisplay(logfd,"cycle pc write rd value");
        end
        for (i=0;i<64;i=i+1) memory[i]=0;
        retired=0; writes=0; stalls=0; redirects=0; cycles=0;
        repeat (2) @(negedge clk);
        reset=0;
        while (cycles<3000) begin
            @(posedge clk);
            if (halted) begin
                if (retired!=R || writes!=S || stalls!=EXPECTED_STALLS || redirects!=F)
                    $fatal(1,"retired %0d stores %0d stalls %0d redirects %0d",retired,writes,stalls,redirects);
                for (i=0;i<64;i=i+1)
                    if (memory[i]!==expected[i]) $fatal(1,"memory mismatch at word %0d",i);
                if (test==0) $fclose(logfd);
                $display("PASS case=%0d retired=%0d stores=%0d stalls=%0d redirects=%0d cycles=%0d",
                         test,retired,writes,stalls,redirects,cycles);
                $finish;
            end
            if (stall) stalls=stalls+1;
            if (flush) redirects=redirects+1;
            if ((mem_read || mem_write) && (addr>=256 || addr[1:0]!=0))
                $fatal(1,"invalid memory address %h",addr);
            if (mem_write) begin
                if (writes>=S || {addr,wdata}!==stores[writes])
                    $fatal(1,"unexpected store #%0d addr=%h data=%h",writes,addr,wdata);
                writes=writes+1;
            end
            if (commit) begin
                if (retired>=R || commit_pc!==trace[retired][71:40] ||
                    write_rd!==(trace[retired][36:32]!=0) ||
                    (write_rd && {rd,value}!==trace[retired][36:0]))
                    $fatal(1,"retirement %d pc=%h write=%b rd=%d value=%h expected=%h",
                           retired,commit_pc,write_rd,rd,value,trace[retired]);
                if (test==0) $fdisplay(logfd,"%0d %08h %b %02d %08h",
                     cycles,commit_pc,write_rd,write_rd ? rd : 0,write_rd ? value : 0);
                retired=retired+1;
            end
            cycles=cycles+1;
        end
        $fatal(1,"timeout");
    end
    localparam EXPECTED_STALLS=0;
endmodule
