`timescale 1ns/1ps
// Combinational execute stage. Unsupported encodings and alignment faults
// cause a precise fail-stop response, with no write or redirect for this op.
module execute (
    input wire [31:0] pc, insn, a, b,
    output reg [31:0] result, target,
    output reg redirect, regwrite, load, store, fault
);
    wire [6:0] op = insn[6:0];
    wire [2:0] f3 = insn[14:12];
    wire [6:0] f7 = insn[31:25];
    wire [31:0] imm_i = {{20{insn[31]}}, insn[31:20]};
    wire [31:0] imm_s = {{20{insn[31]}}, insn[31:25], insn[11:7]};
    wire [31:0] imm_b = {{19{insn[31]}}, insn[31], insn[7],
                         insn[30:25], insn[11:8], 1'b0};
    wire [31:0] imm_j = {{11{insn[31]}}, insn[31], insn[19:12],
                         insn[20], insn[30:21], 1'b0};
    wire [31:0] imm_u = {insn[31:12],12'b0};
    wire immediate = op == 7'h13;
    wire [31:0] rhs = immediate ? imm_i : b;

    always @* begin
        result = 0;
        target = pc + 4;
        fault = 0;
        redirect = 0;
        regwrite = 1;
        load = 0;
        store = 0;
        case (op)
            7'h37: result = imm_u;           // LUI
            7'h17: result = pc + imm_u;      // AUIPC
            7'h6f, 7'h67: begin              // JAL, JALR
                result = pc + 4;
                redirect = 1;
                target = op==7'h6f ? pc + imm_j : (a + imm_i) & 32'hfffffffe;
                fault = op==7'h67 && f3!=0;
            end
            7'h63: begin                     // Conditional branch
                regwrite = 0;
                target = pc + imm_b;
                case (f3)
                    0: redirect = a==b;
                    1: redirect = a!=b;
                    4: redirect = $signed(a) < $signed(b);
                    5: redirect = $signed(a) >= $signed(b);
                    6: redirect = a < b;
                    7: redirect = a >= b;
                    default: fault = 1;
                endcase
            end
            7'h03, 7'h23: begin              // Aligned LW, SW
                load = op==7'h03;
                store = !load;
                regwrite = load;
                result = a + (load ? imm_i : imm_s);
                fault = f3!=2 || result[1:0]!=0;
            end
            7'h13, 7'h33: begin
                if (!immediate && f7!=0 && !(f7==7'h20 && (f3==0 || f3==5)))
                    fault = 1;
                case (f3)
                    0: result = !immediate && insn[30] ? a-b : a+rhs;
                    1: begin
                        if (f7!=0) fault = 1;
                        result = a << rhs[4:0];
                    end
                    2: result = {31'b0, $signed(a) < $signed(rhs)};
                    3: result = {31'b0, a < rhs};
                    4: result = a ^ rhs;
                    5: begin
                        if (f7!=0 && f7!=7'h20) fault = 1;
                        if (insn[30]) result = $signed(a) >>> rhs[4:0];
                        else result = a >> rhs[4:0];
                    end
                    6: result = a | rhs;
                    7: result = a & rhs;
                endcase
            end
            default: fault = 1;
        endcase
        if (redirect && target[1:0]!=0) fault = 1;
        if (fault) begin
            load = 0;
            store = 0;
            regwrite = 0;
            redirect = 0;
        end
    end
endmodule
