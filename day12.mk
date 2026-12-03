# Day 12 additive checks: Icarus-compatible APB checker, Yosys generic synthesis.
IVERILOG ?= iverilog
VVP ?= vvp
YOSYS ?= yosys
RTL_FILES := rtl/apb_uart_top.sv rtl/apb_regs.sv rtl/sync_fifo.sv rtl/uart_tx.sv
.PHONY: day12-checker day12-synth-uart day12-synth-top day12-report day12-regress day12-lint day12
build:
	mkdir -p build

day12-checker: | build
	$(IVERILOG) -g2012 -Wall -s tb_day12_apb_contract \
		-o build/day12_checker.vvp $(RTL_FILES) tb/day12_apb_checker.sv tb/tb_day12_apb_contract.sv
	$(VVP) build/day12_checker.vvp

day12-regress: | build
	$(IVERILOG) -g2012 -Wall -s tb_day12_layered \
		-Ptb_day12_layered.DEPTH=4 \
		-o build/day12_layered4.vvp \
		$(RTL_FILES) tb/tb_day12_layered.sv
	$(VVP) build/day12_layered4.vvp

	$(IVERILOG) -g2012 -Wall -s tb_day12_layered \
		-Ptb_day12_layered.DEPTH=5 \
		-o build/day12_layered5.vvp \
		$(RTL_FILES) tb/tb_day12_layered.sv
	$(VVP) build/day12_layered5.vvp

	@echo '[PASS] Day12 layered regression DEPTH=4/5'

day12-synth-uart: | build
	$(YOSYS) -Q -T -l build/day12_yosys_uart.log -p 'read_verilog -sv rtl/uart_tx.sv; synth -top uart_tx; stat; write_verilog -noattr build/day12_uart_netlist.v'

day12-synth-top: | build
	$(YOSYS) -Q -T -l build/day12_yosys_top.log -p 'read_verilog -sv $(RTL_FILES); synth -top apb_uart_top; stat; write_verilog -noattr build/day12_top_netlist.v'

day12-report: | build
	python3 scripts/day12_coverage_report.py logs/day12_coverage.csv build/day12_coverage_summary.md

day12-lint:
	verilator --lint-only -Wno-fatal --top-module apb_uart_top $(RTL_FILES)

day12: day12-checker day12-regress
	@echo '[PASS] Day12 APB checker and layered regression'
