"""Build RV32I instructions with GNU binutils, then interpret the binary."""
from pathlib import Path
from random import Random
import operator as op
import subprocess

ROOT = Path("build")
mask = 2**32 - 1
def signed(x, width=32):
    bit = 1 << (width-1)
    return (x ^ bit) - bit

def generate():
    rng = Random(2026)
    ops = "add sub sll slt sltu xor srl sra or and".split()
    immed = "addi slti sltiu xori ori andi slli srli srai".split()
    code = [Path("tb/directed.S").read_text()]
    for n in range(768):
        inst = rng.choice(ops + immed + ["lw","sw"]*3)
        rd, a, b = [rng.randrange(32) for _ in range(3)]
        if inst in ("lw","sw"):
            line = f"{inst} x{rd}, {rng.randrange(64)*4}(x0)"
        else:
            last = f"x{b}" if inst in ops else b if inst in immed[-3:] else rng.randrange(-2048,2048)
            line = f"{inst} x{rd}, x{a}, {last}"
        code.append(line)
    (ROOT/"test.S").write_text("\n".join(code)+"\n")
    prefix = "riscv64-linux-gnu-"
    def run(tool, *args):
        subprocess.run([prefix+tool,*args],check=True,cwd=ROOT)
    run("as","-march=rv32i","-mabi=ilp32","-o","test.o","test.S")
    run("ld","-m","elf32lriscv","--no-relax","-Ttext=0","-o","program","test.o")
    run("objcopy","-O","binary","-j",".text","program","program.bin")
    buf = (ROOT/"program.bin").read_bytes()
    return [int.from_bytes(buf[i:i+4],"little") for i in range(0,len(buf),4)]

def simulate(code):
    regs, mem = [0]*32, [0]*64
    trace, stores, covered = [], [], set()
    pc = stalls = redirects = last_load = 0
    while pc != len(code)*4:
        assert len(trace)<2000 and pc%4==0
        w = code[pc//4]
        opcode, d, f, r, s = w&127, w>>7&31, w>>12&7, w>>15&31, w>>20&31
        a,b = regs[r],regs[s]
        imm = signed(w>>20,12)
        upper = w & 0xfffff000
        y, step = 0, pc+4
        uses_b = opcode in (51,35,99)
        uses_a = opcode not in (55,23,111)
        if last_load and ((uses_a and last_load==r) or (uses_b and last_load==s)):
            stalls += 1
        last_load = 0
        taken = False
        key = (opcode,)
        if opcode in (51,19):
            arg = b if opcode==51 else imm & mask
            alt = w>>30&1 if f==5 or (opcode==51 and f==0) else 0
            key = (opcode,f,alt)
            y = [a-arg if alt else a+arg, a<<(arg&31), int(signed(a)<signed(arg)),
                 int(a<arg), a^arg, (signed(a) if alt else a)>>(arg&31), a|arg, a&arg][f]
        elif opcode in (55,23):
            y = upper + (pc if opcode==23 else 0)
        elif opcode in (3,35):
            offset = imm if opcode==3 else signed((w>>25)*32+d,12)
            address = (a+offset)&mask
            assert f==2 and address%4==0 and address<256
            if opcode==3:
                y = mem[address//4]
                last_load = d
            else:
                mem[address//4] = b
                stores.append((address<<32)|b)
                d = 0
        elif opcode==99:
            d = 0
            taken = {0:op.eq,1:op.ne,4:op.lt,5:op.ge,6:op.lt,7:op.ge}[f](
                *((signed(a),signed(b)) if f in (4,5) else (a,b)))
            key = (opcode,f)
            if taken:
                offset = ((w>>31)<<12) | ((w&128)<<4) | ((w>>20)&2016) | ((w>>7)&30)
                step = pc + signed(offset,13)
        elif opcode in (111,103):
            y = pc+4
            taken = True
            if opcode==103:
                step = (a+imm)&0xfffffffe
            else:
                offset = ((w>>31)<<20) | (w&0xff000) | ((w>>9)&2048) | ((w>>20)&2046)
                step = pc + signed(offset,21)
        else:
            raise ValueError(f"Unexpected opcode {w:08x} at {pc:08x}")
        covered.add(key)
        redirects += int(taken)
        if d:
            regs[d] = y&mask
        trace.append((pc<<40)|(d<<32)|regs[d])
        pc = step
    assert len(covered)==31 and stores[:2]==[24,(4<<32)+24]
    return trace, stores, mem, stalls, redirects

def save(name, items, digits):
    (ROOT/name).write_text("".join(f"{x:0{digits}x}\n" for x in items))

code = generate()
trace, stores, mem, stalls, redirects = simulate(code)
save("program.hex",code,8)
save("retire.hex",trace,18)
save("stores.hex",stores,16)
save("memory.hex",mem,8)
(ROOT/"sizes.vh").write_text(
    f"localparam N={len(code)}, R={len(trace)}, S={len(stores)}, H={stalls}, F={redirects};\n")
print(f"Reference: {len(trace)} retirements, {len(stores)} stores, {stalls} load uses, {redirects} redirects")
