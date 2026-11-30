# Day 10 SystemVerilog learning + APB-UART layered self-check.
# Run from ~/projects/apb-uart-14d (Ubuntu WSL terminal).
IVERILOG ?= iverilog
VVP ?= vvp
RTL_FILES := rtl/apb_uart_top.sv rtl/apb_regs.sv rtl/sync_fifo.sv rtl/uart_tx.sv
.PHONY: day10-functions day10-layered4 day10-layered5 day10-regress day10 day10-class-optional

build:
	mkdir -p build

# First exercise is intentionally incomplete; implement two TODO functions first.
day10-functions: | build
	$(IVERILOG) -g2012 -Wall -s tb_day10_functions -o build/day10_functions.vvp tb/tb_day10_functions.sv
	$(VVP) build/day10_functions.vvp

day10-layered4: | build
	$(IVERILOG) -g2012 -Wall -s tb_day10_layered -Ptb_day10_layered.DEPTH=4 \
		-o build/day10_layered4.vvp $(RTL_FILES) tb/tb_day10_layered.sv
	$(VVP) build/day10_layered4.vvp

day10-layered5: | build
	$(IVERILOG) -g2012 -Wall -s tb_day10_layered -Ptb_day10_layered.DEPTH=5 \
		-o build/day10_layered5.vvp $(RTL_FILES) tb/tb_day10_layered.sv
	$(VVP) build/day10_layered5.vvp

# Reuse user's completed Day 9 testbench, no changes to production RTL.
day10-regress:
	$(MAKE) -f day9.mk day9-stress4 day9-stress5

day10: day10-functions day10-layered4 day10-layered5 day10-regress
	@echo '[PASS] Day 10 learning and regression complete'

# Optional only: requires an installed recent Verilator with class/randomize support.
# This is not part of the mandatory Icarus regression.
day10-class-optional:
	verilator --binary --timing -Wno-fatal --top-module tb_day10_class_demo \
		--Mdir build/obj_day10_class tb/tb_day10_class_demo.sv
	./build/obj_day10_class/Vtb_day10_class_demo
