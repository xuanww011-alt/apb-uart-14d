SHELL := /bin/bash
IVERILOG ?= iverilog
VVP ?= vvp
BUILD := build
DAY9_SEED ?= 1
DAY9_SEEDS ?= 1 7 19
DAY9_RTL := rtl/apb_uart_top.sv rtl/apb_regs.sv rtl/sync_fifo.sv rtl/uart_tx.sv
DAY9_TB := tb/tb_day9_apb_uart_stress.sv

.PHONY: day9 day9-regress day9-stress4 day9-stress5 day9-matrix day9-report day9-wave

$(BUILD):
	mkdir -p $(BUILD)

day9-regress:
	$(MAKE) -f day8.mk day8-regress
	$(MAKE) -f day8.mk day8

day9-stress4: | $(BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_day9_apb_uart_stress \
		-Ptb_day9_apb_uart_stress.DEPTH=4 -Ptb_day9_apb_uart_stress.SEED=$(DAY9_SEED) \
		-o $(BUILD)/day9_d4_s$(DAY9_SEED).vvp $(DAY9_RTL) $(DAY9_TB)
	@set -o pipefail; $(VVP) $(BUILD)/day9_d4_s$(DAY9_SEED).vvp | tee $(BUILD)/day9_d4_s$(DAY9_SEED).log

day9-stress5: | $(BUILD)
	$(IVERILOG) -g2012 -Wall -s tb_day9_apb_uart_stress \
		-Ptb_day9_apb_uart_stress.DEPTH=5 -Ptb_day9_apb_uart_stress.SEED=$(DAY9_SEED) \
		-o $(BUILD)/day9_d5_s$(DAY9_SEED).vvp $(DAY9_RTL) $(DAY9_TB)
	@set -o pipefail; $(VVP) $(BUILD)/day9_d5_s$(DAY9_SEED).vvp | tee $(BUILD)/day9_d5_s$(DAY9_SEED).log

# pipefail catches VVP failures even though output is piped to tee.
day9-matrix: | $(BUILD)
	@set -e -o pipefail; for depth in 4 5; do \
	  for seed in $(DAY9_SEEDS); do \
	    echo "[RUN] depth=$$depth seed=$$seed"; \
	    $(IVERILOG) -g2012 -Wall -s tb_day9_apb_uart_stress \
	      -Ptb_day9_apb_uart_stress.DEPTH=$$depth -Ptb_day9_apb_uart_stress.SEED=$$seed \
	      -o $(BUILD)/day9_d$${depth}_s$${seed}.vvp $(DAY9_RTL) $(DAY9_TB); \
	    $(VVP) $(BUILD)/day9_d$${depth}_s$${seed}.vvp | tee $(BUILD)/day9_d$${depth}_s$${seed}.log; \
	  done; \
	done
	python3 scripts/day9_report.py

day9-report:
	python3 scripts/day9_report.py

day9-wave:
	gtkwave $(BUILD)/day9_d4_s$(DAY9_SEED).vcd

day9: day9-regress day9-matrix
	@echo '[PASS] Day9 regression + deterministic stress matrix'
