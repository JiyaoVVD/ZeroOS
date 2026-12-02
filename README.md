# ZeroStack (ZS-32) & ZeroOS 2.0 — 从机器码到抢占式多任务窗口操作系统的封闭软件生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举软件生态：从自定义 32 位虚拟硬件（CPU / 4MB RAM / 320×200×32bpp VRAM / 2MB 虚拟磁盘 / 鼠标键盘 / 音频 / 硬件 `ECALL` 陷阱 / **硬件定时中断 Timer IRQ + `ERET`**）出发，由 41 条手写机器码五级自举至 **ZLang 2.0 自托管优化编译器 `zsc3`** 与 **ZLang 托管汇编器 `zsasm2`**，进而构建出支持**硬件抢占式多任务、可拖拽双缓冲多窗口合成器、机内全指令集反汇编与进程寄存器调试器 (`zdb.app`)** 的完整操作系统 **ZeroOS 2.0**。

## 五级垂直自举链（除 Layer 0 虚拟硬件外，全部工具均在虚拟机内构建与运行）

| 层级 | 核心文件 | 虚拟机内产物 | 自举与校验 |
|------|----------|--------------|------------|
| **Layer 0 虚拟硬件 v3.0** | `00_vm/zsvm.c` | `build/zsvm.exe` | 纯 C + 原生 Win32 API（零警告），44 条指令含 `ECALL` 与 `ERET`、硬件定时中断 Timer IRQ、4MB RAM、320×200 显存、鼠标/ASCII 键盘、2MB 块磁盘、RAM-Pipe DMA、芯片音效 |
| **Layer 1 原始机器码** | `01_machine_code/hex0.hex` | `build/hex0.bin` (164 B) | 41 条手写十六进制 ZS-32 机器码，**SHA-256 位级自举一致** |
| **Layer 2 引导汇编器** | `02_asm0/asm0.hex` | `build/asm0.bin` (1,192 B) | 由 `hex0.bin` 在 VM 内编译，双遍符号标签与 32 位立即数 |
| **Layer 3 完整汇编器** | `03_assembler/zsasm.a0` | `build/zsasm.bin` (3,116 B) | 由 `asm0.bin` 在 VM 内编译，支持 `ECALL`/`ERET`/`.org`/`.equ`；通过双任务硬件抢占中断测试 `test_irq.s` |
| **Layer 4 汇编 → ZLang 1.0** | `04_compiler/zsc.s`, `zsc2.z` | `zsc.bin`, `zsc2.bin` | 逐级自举至全 ZLang 实现的编译器 |
| **Layer 4b ZLang 2.0 自托管优化编译器 + 汇编器** | `04_compiler/zsc3.z`, `03_assembler/zsasm2.z` | `zsc3.bin` (~49 KB), `zsasm2.bin` (~14 KB), `zsc3.tool`, `zsasm2.tool` | 支持 `struct`、`sizeof`、`->`、结构体数组、常量表达式折叠、`++`/`--`、`*=`/`|=`/`&=` 及立即数指令优化（体积缩减 ~14%）；**Gen2 == Gen3 SHA-256 定点自托管通过**；`zsasm2` 位级一致通过 |
| **Layer 5 ZeroOS 2.0 内核与多窗口合成器** | `07_os/kernel_crt0.s`, `07_os/zeroos2.z` | `build/zeroos.rom` (~61 KB) | `struct PCB` 抢占式轮转调度器（硬件 Timer IRQ 保存/恢复全部 16 寄存器 + EPC 并以 `ERET` 切回）、**每窗口独立双缓冲原子翻页（零撕裂）**、鼠标拖拽标题栏/置顶/关闭、并发窗口进程（`PROCMON`/`BOUNCE`/`WAVELAB`/`SHELL`） |
| **Layer 6 原生应用与调试器生态** | `08_apps/{zdb,spredit,codeedit,sysmon}.z`, `06_game/star_vanguard_os.z` | 全部打包进 `build/zeroos.img` (ZeroFS 2 MB) | **ZDB 反汇编与进程调试器**（44 条指令全反汇编 + Hex + 实时 16 寄存器 PCB 检查）、**Star Vanguard**（动态 `.zspr` 精灵 + ZeroFS 存档）、**Sprite Editor**、**Code Studio IDE**（机内 `zsc3.tool` 编译）、**Disk/RAM SysMon** |

## 内存布局（4 MB 平坦物理内存）

```
0x00000000 - 0x0007FFFF (512 KB) : ZeroOS 2.0 内核 + 抢占式调度器 + 窗口合成器
0x00080000 - 0x000BFFFF (256 KB) : 全屏用户应用槽位 (.app)
0x000C0000 - 0x000FFFFF (256 KB) : 机内工具链槽位 (zsc3.tool / zsasm2.tool)
0x00100000 - 0x0017FFFF (512 KB) : RAM-Pipe DMA 管道缓冲 A / B
0x00180000 - 0x001BFFFF (256 KB) : ZeroFS 元数据缓存与陷阱上下文保存区
0x001C0000 - 0x0023FFFF (512 KB) : 用户堆 / 编译器工作区
0x00240000 - 0x002BFFFF (512 KB) : 4 路并发窗口帧缓冲 (每窗口 64KB 前缓冲 + 64KB 后缓冲)
0x002C0000 - 0x002FE7FF (256 KB) : 320×200×32bpp 桌面合成后缓冲
0x00300000 - 0x0033FFFF (256 KB) : 4 路并发进程私有栈 (各 32KB) + 全屏应用栈
0x00340000 - 0x0037FFFF (256 KB) : 内核栈 / IRQ 栈 / 工具链栈
0x00380000 - 0x003BE7FF (256 KB) : 320×200×32bpp 显存 VRAM
0x003F0000 - 0x003FFFFF ( 64 KB) : MMIO 硬件寄存器（含 Timer IRQ / EPC / ECALL / 键鼠 / 磁盘 / 音频 / 管道）
```

## 快速开始

### 1. 启动 ZeroOS 2.0 多任务多窗口桌面（推荐）
```powershell
D:\ZeroStack\boot_zeroos.bat
```
- 开机即自动并发运行 **PROCMON**（实时 IRQ 曲线与 PCB 进程表）与 **BOUNCE**（物理弹球窗口），可按住标题栏自由拖拽、点击置顶或关闭。
- 左侧 Dock 上半区一键启动全屏应用：**`PLAY`**（Star Vanguard）、**`SPR`**（像素精灵编辑器）、**`CODE`**（ZLang 2.0 代码 IDE）、**`ZDB`**（反汇编与进程寄存器调试器）、**`DISK`**（内存与磁盘监视器）。
- 左侧 Dock 下半区 **`+SHL` / `+MON` / `+BNC` / `+WAV`** 可动态派生并发多任务窗口，终端内支持 `ps`、`spawn <wave|bounce|procmon>`、`kill <pid>`、`ls`、`df`、`build <src.z> <out.app>`、`run <app>`、`zdb`。

### 2. 一键全量自举重建与自动化验收
```powershell
& D:\ZeroStack\build.ps1
& D:\ZeroStack\scripts\verify_os2.ps1
```

## 更多文档
- [ZS-32 v3.0 指令集、Timer IRQ、MMIO 与系统调用规范](docs/ISA_SPEC.md)
