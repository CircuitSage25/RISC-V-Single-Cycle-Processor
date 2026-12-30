.DEFAULT_GOAL := verify
SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c
.PHONY: verify clean
clean:
	rm -rf build

verify:
	mkdir -p build
	python3 scripts/oracle.py
	iverilog -g2012 -Ibuild -s tb -o build/rtl rtl/*.v tb/bench.sv
	verilator --binary --timing --trace --top-module tb -Ibuild -j 2 --Mdir build/obj rtl/*.v tb/bench.sv >build/verilator.log
	yosys -ql build/synthesis.rpt -p 'read_verilog rtl/*.v; synth -flatten -top core; check -assert; stat; write_verilog -noattr build/net.v'
	iverilog -g2012 -Ibuild -s tb -o build/net build/net.v tb/bench.sv
	bash scripts/run.sh

.PHONY: evidence
evidence:
	mkdir -p build/report
	cp build/summary.txt build/report/
	/usr/bin/python3 scripts/reference.py
	timeout -k 5 35 xvfb-run -a -s '-screen 0 1600x850x24' bash scripts/capture.sh
	head -n 45 build/trace.txt > build/report/retirement.txt
	sed -n '/5. Printing statistics/,/6. Executing Verilog backend/p' build/synthesis.rpt | sed '1d;$d' > build/report/synthesis.txt
