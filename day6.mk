SHELL := /bin/bash
IVERILOG ?= iverilog
VVP ?= vvp
GTKWAVE ?= gtkwave
BUILD := build

.PHONY: day6 day6-baud day6-tx day6-wave day6-baud-wave

day6: day6-baud day6-tx

$(BUILD):
	mkdir -p $(BUILD)

day6-baud: | $(BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_day6_baud_counter -o $(BUILD)/tb_day6_baud_counter.vvp examples/day6_baud_counter.sv tb/tb_day6_baud_counter.sv
	$(VVP) $(BUILD)/tb_day6_baud_counter.vvp

day6-tx: | $(BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_day6_uart_tx -o $(BUILD)/tb_day6_uart_tx.vvp rtl/uart_tx.sv tb/tb_day6_uart_tx.sv
	$(VVP) $(BUILD)/tb_day6_uart_tx.vvp

day6-wave:
	$(GTKWAVE) $(BUILD)/tb_day6_uart_tx.vcd

day6-baud-wave:
	$(GTKWAVE) $(BUILD)/tb_day6_baud_counter.vcd
