# APB-UART TX：SystemVerilog RTL 设计与功能验证

基于 **SystemVerilog** 实现的 APB-UART TX 外设练习项目，包括 APB 寄存器接口、参数化同步 FIFO、UART 发送器以及自动化功能验证环境。项目重点是可综合 RTL 设计、FIFO 边界处理、总线时序、UART 8N1 串行发送与仿真检查。

> **项目范围**：当前实现 **UART TX（发送）**，不包含 UART RX；验证采用 Icarus Verilog 和自建 Task/Monitor/Scoreboard，不是完整 UVM 环境。Yosys 结果属于通用逻辑综合，并非 FPGA 实际 LUT 利用率或 ASIC 工艺映射后的面积、时序结果。

## 1. 架构与数据流

```mermaid
flowchart LR
    M[APB Master / Testbench] -->|PADDR / PWRITE / PWDATA / PSEL / PENABLE| R[APB Registers]
    R -->|TXDATA 接受写入| F[Synchronous FIFO]
    R -->|TX_ENABLE / BAUD_DIV| U[UART TX 8N1]
    F -->|FWFT 队首数据| U
    U -->|uart_txd| TX[Serial TX Pin]
    F -->|empty / full| R
    U -->|busy| R
    R -->|PRDATA / PREADY / PSLVERR| M
```

- **APB 寄存器模块 (`rtl/apb_regs.sv`)**：寄存器读写、地址译码、状态读取和非法访问响应。当前 APB 从设备采用固定零等待（`PREADY=1`）。
- **参数化同步 FIFO (`rtl/sync_fifo.sv`)**：缓存发送数据，支持深度 4、5 等配置；实现 FWFT 队首输出、显式指针回绕、空满保护及并发读写边界。
- **UART TX (`rtl/uart_tx.sv`)**：基于状态机和波特率计数器发送 8N1 帧（1 起始位、8 数据位、1 停止位，LSB first），在帧启动时锁存发送数据和分频参数。
- **顶层 (`rtl/apb_uart_top.sv`)**：整合 APB、FIFO、UART TX。FIFO 非空且 TX 空闲、发送使能打开时，使用 FIFO 当前队首数据启动 UART 并弹出该字节。

### FIFO 边界语义

| 场景 | 期望行为 |
| --- | --- |
| 空时单独读 | 不执行读取 |
| 空时同时读写 | 只接受写入，不进行旁路读取 |
| 满时单独写 | 拒绝写入 |
| 满时同时读写 | 读写均可执行，占用量不变 |
| DEPTH=5 | 指针按 `0→1→2→3→4→0` 显式回绕 |
| FIFO 非空 | `rd_data` 指向当前队首（FWFT） |

## 2. APB 寄存器映射

| 地址 | 名称 | 操作 | 主要功能 |
| --- | --- | --- | --- |
| `0x00` | `TXDATA` | Write | 向 TX FIFO 写入低 8 位数据；满时写入被拒绝 |
| `0x04` | `STATUS` | Read | bit0 = `empty`；bit1 = `full`；bit2 = `busy`；bit3 = `enable` |
| `0x08` | `BAUD_DIV` | R/W | 低 16 位波特率分频参数，复位默认值 434 |
| `0x0C` | `CTRL` | R/W | bit0 = TX_ENABLE，复位默认启用 |

`TX_ENABLE=0` 阻止新帧启动，不中断已经启动的 UART 帧。非法地址和被拒绝的 TXDATA 写入可通过 `PSLVERR` 检查；其有效响应应在 APB ACCESS 完成沿采样。

## 3. 仿真验证方法

采用 Icarus Verilog 运行定向测试与压力测试。主要验证环境包括：

1. **APB Driver**：按 SETUP → ACCESS 时序驱动寄存器读写。
2. **APB Monitor**：仅在 APB 写事务成功完成时记录被接受的 TXDATA 字节，形成预期队列。
3. **UART Pin Monitor**：独立观察 `uart_txd` 引脚，按 8N1 帧解码实际发送字节。
4. **Scoreboard**：逐帧比较实际 UART 字节与预期队列，检查内容和顺序。
5. **APB Protocol Checker**：使用兼容 Icarus 的过程式检查验证 SETUP/ACCESS 时序、稳定性以及基本响应条件（不是依赖完整并发 SVA 引擎的实现）。

### 已执行的测试与结果

| 测试 | 配置 | 已观察结果 |
| --- | --- | --- |
| Day 12 APB 协议 Checker | `tb/tb_day12_apb_contract.sv` | PASS，Checker `checks=9` |
| Day 12 分层功能回归 | FIFO `DEPTH=4` | PASS，22 帧 UART 数据检查 |
| Day 12 分层功能回归 | FIFO `DEPTH=5` | PASS，26 帧 UART 数据检查 |
| Day 9 参数化压力回归 | DEPTH 4/5 × seed 1/7/19 | 6 组测试 PASS |

Day 12 补测包括 `8'hFF` 发送、发送中关闭 `TX_ENABLE`、暂停下一帧以及重新使能后的继续发送。Day 9 压力测试还包括 FIFO 背压、发送中修改分频参数与发送中复位等场景。发送中复位可能按预期中断当前帧，因此“接受的写入数”与“完整发送的帧数”在此测试中不要求相等。

> **覆盖率说明**：上述 PASS 表示已执行的测试满足其检查条件；并不代表已经达到 100% 功能覆盖率。手工 Coverage Matrix 尚未完整关闭。

## 4. 如何运行

在项目根目录执行。需要 `iverilog`、`vvp`；综合需要 `yosys`。以下命令与已运行过的测试入口一致。

### 4.1 APB 协议 Checker

```bash
mkdir -p build
make -f day12.mk day12-checker
```

### 4.2 Day 12 分层 Testbench（DEPTH=4/5）

```bash
mkdir -p build
for depth in 4 5; do
    iverilog -g2012 -Wall \
      -s tb_day12_layered \
      -Ptb_day12_layered.DEPTH=$depth \
      -o build/day12_layered${depth}.vvp \
      rtl/apb_uart_top.sv rtl/apb_regs.sv \
      rtl/sync_fifo.sv rtl/uart_tx.sv \
      tb/tb_day12_layered.sv || exit 1
    vvp build/day12_layered${depth}.vvp || exit 1
done
```

当前仓库的 `day12.mk` 已集成 APB Checker 和两个深度的 Day 12 分层回归，可直接运行：

```bash
make -f day12.mk day12
```

### 4.3 Day 9 压力测试

```bash
make -f day9.mk day9-matrix
```

`day9-matrix` 单独运行 DEPTH=4/5 × 三种随机种子的六组压力测试，避免依赖尚未纳入仓库的旧版 `day7.mk`。完整的 `day9` 目标仍可能调用旧版回归依赖，不能与独立压力测试入口混淆。

### 4.4 Yosys 通用综合

```bash
make -f day12.mk day12-synth-uart
make -f day12.mk day12-synth-top
```

默认将日志和 Verilog 网表写入 `build/`，该目录为构建产物目录，不要求纳入 Git。

## 5. Yosys 综合结果

工具：**Yosys 0.33**；使用 `synth -top ...; stat` 通用综合流程。

| 综合对象 | 通用逻辑单元（Cells） | 触发器（FF） |
| --- | ---: | ---: |
| `uart_tx` 独立综合 | 271 | 46 |
| `apb_uart_top` 设计层级汇总 | 683 | 137 |

`apb_uart_top` 层级汇总中包含 FIFO、APB 寄存器、UART TX 以及少量顶层组合逻辑。综合后的 Cell 统计不能直接转换成 FPGA LUT 数或 ASIC 面积，也不能证明满足某一目标时钟频率。尚未进行目标工艺库下的静态时序分析、布局布线或硬件板级验证。

## 6. 工程目录（核心文件）

```text
apb-uart-14d/
├── rtl/
│   ├── apb_uart_top.sv
│   ├── apb_regs.sv
│   ├── sync_fifo.sv
│   └── uart_tx.sv
├── tb/
│   ├── tb_day12_layered.sv
│   ├── day12_apb_checker.sv
│   ├── tb_day12_apb_contract.sv
│   └── tb_day9_apb_uart_stress.sv
├── day9.mk
├── day12.mk
└── README.md
```

其他按学习阶段保留的 `examples/`、`docs/`、`logs/` 文件可能未全部纳入 Git 版本管理。README 中的目录树仅列出核心交付文件。

## 7. 当前范围与后续方向

- 已实现：UART TX、APB 寄存器接口、参数化同步 FIFO、定向和压力仿真、分层 Monitor/Scoreboard、过程式 APB Checker、Yosys 通用综合。
- 未实现：UART RX、完整 UVM 工程、可报告 100% Coverage Closure 的自动覆盖收集、异步 FIFO 双时钟 CDC、FPGA 实板验证、ASIC 物理 STA/后端实现。
- 可能的扩展：UART RX 与中断、进一步的断言/覆盖体系、FPGA 映射和时序分析。

## 8. 项目定位

本项目为数字 IC RTL 设计与功能验证学习项目，重点展示可综合设计、边界条件处理、自动化测试和结果分析。测试通过的功能与实际工程覆盖范围以仓库源码和可复现运行日志为准。