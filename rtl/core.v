`timescale 1ns/1ps
module core (
    input wire clk, reset,
    output wire [31:0] pc,
    input wire [31:0] insn,
    output wire [31:0] addr, wdata,
    output wire mem_write, mem_read,
    input wire [31:0] rdata,
    output wire commit, write_rd, halted, stall, flush,
    output wire [31:0] commit_pc, value,
    output wire [4:0] rd
);
    reg [31:0] regs [0:31];
    reg [31:0] fetch_pc;
    reg stopped;
    integer j;
    assign pc = fetch_pc;
    wire [4:0] rs1 = insn[19:15], rs2 = insn[24:20];
    wire [31:0] a = rs1==0 ? 0 : regs[rs1];
    wire [31:0] b = rs2==0 ? 0 : regs[rs2];
    wire [31:0] target;
    wire redirect, regwrite, load, store, fault;
    execute alu(fetch_pc, insn, a, b, addr, target, redirect, regwrite, load, store, fault);

    assign commit = !reset && !stopped && !fault;
    assign commit_pc = fetch_pc;
    assign rd = insn[11:7];
    assign write_rd = commit && regwrite && rd!=0;
    assign value = load ? rdata : addr;
    assign mem_write = commit && store;
    assign mem_read = commit && load;
    assign wdata = b;
    assign halted = stopped;
    assign stall = 0;
    assign flush = commit && redirect;

    always @(posedge clk) begin
        if (reset) begin
            stopped <= 0;
            fetch_pc <= 0;
            for (j=0; j<32; j=j+1) regs[j] <= 0;
        end else if (!stopped) begin
            if (fault) stopped <= 1;
            else begin
                if (write_rd) regs[rd] <= value;
                fetch_pc <= redirect ? target : fetch_pc + 4;
            end
        end
    end
endmodule
