# Day 8｜APB3 风格 Slave 寄存器与 APB-UART 顶层集成

> 基于 Day 7 已通过的 FWFT 同步 FIFO + UART TX，不覆盖原 RTL。新增只有 `day8.mk`、Testbench、文档和记录文件。

## 0. 本日目标（4–5 小时）

1. 能解释 APB SETUP/ACCESS、PREADY、PSLVERR 的时序与有效性。
2. 完成原项目 `rtl/apb_regs.sv`，实现寄存器和错误响应。
3. 完成原项目 `rtl/apb_uart_top.sv`，连接 APB→FIFO→UART TX。
4. 通过 `make -f day8.mk day8-regs`、`day8-top`、`day8-top5`。
5. 为简历留下实际 PASS 日志、关键波形、测试覆盖记录。

## 1. 协议规格

教学版 APB3 风格单 PCLK，PADDR 为 8-bit 字节地址，PWDATA/PRDATA 均 32-bit。

| 阶段 | PSEL | PENABLE | PWRITE | 完成条件 |
|---|---|---|---|---|
| IDLE | 0 | 0 | X | 不发生传输 |
| SETUP | 1 | 0 | 读写方向 | 仅提供地址/控制/数据，不产生写副作用 |
| ACCESS | 1 | 1 | 读写方向 | PREADY=1 的时钟上升沿完成传输 |

本项目 `PREADY=1`，无等待扩展。`PSLVERR` 只在 ACCESS 有效。APB Master 必须将地址、控制以及写数据从 SETUP 保持到 ACCESS 完成。注意：不能在 SETUP 写寄存器，不能在无错误的 TXDATA 写入以外触发 tx_push。

Arm 规范：https://documentation-service.arm.com/static/63fe2c1356ea36189d4e79f3

## 2. 寄存器映射（沿用 docs/03_apb_register_map.md）

| 地址 | 名称 | 权限 | 位 | 复位值 |
|---|---|---|---|---|
| 0x00 | TXDATA | W | [7:0] 待发送字节 | 无存储 |
| 0x04 | STATUS | R | bit0 empty、bit1 full、bit2 busy、bit3 enable | 实时值 |
| 0x08 | BAUD_DIV | R/W | [15:0]，0 非法 | 434 |
| 0x0C | CTRL | R/W | bit0 TX_ENABLE | 1 |

错码：地址不对齐/未映射、向 STATUS 写、读 TXDATA、BAUD_DIV 写0、FIFO 满写 TXDATA，都返回 PSLVERR=1，禁止改变寄存器/FIFO。其他高位保留值读取为0，写入时忽略。

## 3. Part A——完成 apb_regs.sv（建议 60–90 分钟）

打开 `rtl/apb_regs.sv`，保留原模块端口，建议按顺序实现：

- wire `access = psel && penable && pready;`
- `pready = 1'b1`（零等待版本）。
- `PSLVERR`：写组合错误译码，但只在 ACCESS 阶段有效。
- `PRDATA`：读取 STATUS、BAUD_DIV、CTRL；不合法地址返回0并报错。
- `CTRL`、`BAUD_DIV` 的触发器，复位值分别为1、434，写使能依赖 ACCESS&&PREADY&&!PSLVERR。
- `tx_push` 仅在有效 TXDATA 完成写访问时为1；`tx_data=pwdata[7:0]`。
- 先运行 `make -f day8.mk day8-regs`，避免顶层复杂度掩盖寄存器 Bug。

关键警惕：`PREADY` 和 `PSLVERR` 的组合关系不能形成循环依赖。本项目 PREADY 恒 1，可简化。

## 4. Part B——完成 apb_uart_top.sv（建议 45–60 分钟）

打开 `rtl/apb_uart_top.sv`；原顶层端口不变：pclk/presetn、APB 信号、uart_txd。

- 实例化 apb_regs、sync_fifo、uart_tx。
- 将 `regs.tx_push/tx_data` 接到 FIFO 的 `wr_en/wr_data`。
- 将 FIFO `full/empty` 和 UART `busy` 返回给寄存器状态模块。
- 保留 Day 7 握手：`fifo_pop = tx_enable && !fifo_empty && !tx_busy; tx_start=fifo_pop;`。
- FIFO 使用 FWFT：UART 在 pop/start 同一上升沿锁存旧队首；不要无故添加 pipeline 寄存器。
- UART 数据输入来自 FIFO 的 `rd_data`，分频值来自 `baud_div`，复位信号使用 `presetn`。
- `fifo_level` 可连线留作调试，不要求接到 APB 地址映射。

**一条重要设计边界：** 本项目规定 APB 在 FIFO `full=1` 的 ACCESS 写 TXDATA 直接报错，哪怕同沿可能有 FIFO pop；它比 Day 7 的允许满时同拍读写更保守。这是软件可观测且可验证的明确定义，不是 APB 协议自身的限制。

## 5. 自动化验证

| ID | 测试点 | 目标 |
|---|---|---|
| APB-01 | RESET | TX_ENABLE=1，BAUD_DIV=434，STATUS 空 |
| APB-02 | SETUP 无副作用 | SETUP 不发 tx_push、不更新寄存器 |
| APB-03 | CTRL/BAUD 读写 | ACCESS 才更新，读值一致 |
| APB-04 | 写 BAUD_DIV=0 | PSLVERR=1，旧值保持 |
| APB-05 | 访问未映射/不对齐地址 | PSLVERR=1 |
| APB-06 | 读 TXDATA/写 STATUS | PSLVERR=1 |
| APB-07 | FIFO 满时写 TXDATA | PSLVERR=1，禁止额外入队 |
| APB-08 | STATUS bit0–3 | 反映实时 FIFO 和 UART 状态 |
| SYS-01 | APB 写入 DEPTH 个字节 | UART 发送全部字节，按序、无丢重复 |
| SYS-02 | CTRL 禁止发送 | 当前帧完成，后续不发 |
| SYS-03 | 新波特率配置 | 未来帧采用新分频，按 bit 周期检查 |
| SYS-04 | FIFO 深度=5 | 非 2 的幂深度集成通过 |

Testbench 通过串行输出引脚 `uart_txd` 构建 Monitor，并将接受的 TXDATA 写入作为 Scoreboard 预期，避免依赖内部数据寄存器作虚假的自检。

## 6. 执行命令

```bash
cd ~/projects/apb-uart-14d
make -f day8.mk day8-regress  # 回归 Day7 已完成的功能
make -f day8.mk day8-regs     # 先验收寄存器模块
make -f day8.mk day8-top      # 完整外设，FIFO DEPTH=4
make -f day8.mk day8-top5     # 完整外设，FIFO DEPTH=5
make -f day8.mk day8         # Day8 模块+顶层全部检查
make -f day8.mk day8-wave    # 查看最近的顶层 VCD
```

注意：初始 Day1 `rtl/apb_regs.sv` / `rtl/apb_uart_top.sv` 是 TODO 骨架，Day8 测试首次失败属于预期。增量包不提供已完成答案，需自己实现并通过测试。

## 7. Debug 顺序

1. `day8-regs` 出错：优先查看 psel、penable、paddr、pwrite、pready、pslverr、tx_push 和寄存器输出。
2. SETUP 提前写：确认写使能有 `penable && pready`。
3. `day8-top` 卡住：先查 CTRL/BAUD 是否正确，再查 fifo_empty/fifo_pop/tx_busy。
4. 读回值不对：检查地址对齐、case 默认赋值、保留位掩码。
5. TXDATA 数据错：检查 APB `pwdata[7:0]`→FIFO wr_data→FWFT rd_data→uart_tx data_in。
6. UART 字节错：先重跑 Day6/7 回归，把模块 Bug 与集成 Bug 区分开。

## 8. HDLBits（少而精）

- Always blocks (combinational): https://hdlbits.01xz.net/wiki/Alwaysblock1
- Case statement: https://hdlbits.01xz.net/wiki/Always_case
- Avoiding latches: https://hdlbits.01xz.net/wiki/Always_nolatches
- Simple FSM 1 (Sync): https://hdlbits.01xz.net/wiki/Fsm1s

今天 HDLBits 只做复习。主要精力用于 APB 寄存器和顶层测试。

## 9. 面试复盘

1. APB 的 SETUP 和 ACCESS 分别发生什么？为什么只有 ACCESS 完成沿更新寄存器？
2. PREADY=0 时，Master 需要保持哪些信号稳定？
3. 当 FIFO 满时，APB 可以采用哪些策略（拒绝/等待）？本项目为何选拒绝？
4. PSLVERR 在哪个阶段有效，非法写入是否有副作用？
5. 为什么 FWFT FIFO 在弹出队首的同一个时钟沿就能启动 UART TX？
6. Scoreboard 为什么只记录合法且接受的 APB 写入？

## 10. 完成记录

记录版本、仿真命令、DEPTH=4/5 的 PASS 输出、失败修复案例和 Git commit。未实际运行 UVM / AXI / UART RX / 板级验证，不要在简历中声称完成。
