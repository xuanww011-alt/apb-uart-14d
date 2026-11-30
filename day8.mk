SHELL := /bin/bash
IVERILOG ?= iverilog
VVP ?= vvp
BUILD := build

DAY8_REGS := rtl/apb_regs.sv tb/tb_day8_apb_regs.sv
DAY8_TOP := rtl/apb_uart_top.sv rtl/apb_regs.sv rtl/sync_fifo.sv rtl/uart_tx.sv tb/tb_day8_apb_uart_top.sv

.PHONY: day8 day8-regress day8-regs day8-top day8-top5 day8-wave

$(BUILD):
	mkdir -p $(BUILD)

day8-regress:
	$(MAKE) -f day7.mk day7

day8-regs: | $(BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_day8_apb_regs -o $(BUILD)/day8_regs.vvp $(DAY8_REGS)
	$(VVP) $(BUILD)/day8_regs.vvp

day8-top: | $(BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_day8_apb_uart_top -o $(BUILD)/day8_top4.vvp $(DAY8_TOP)
	$(VVP) $(BUILD)/day8_top4.vvp

day8-top5: | $(BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_day8_apb_uart_top \
		-Ptb_day8_apb_uart_top.DEPTH=5 -o $(BUILD)/day8_top5.vvp $(DAY8_TOP)
	$(VVP) $(BUILD)/day8_top5.vvp

day8: day8-regs day8-top day8-top5
	@echo '[PASS] Day8 APB registers + top integration (depths 4 and 5)'

day8-wave:
	gtkwave $(BUILD)/day8_top.vcd
