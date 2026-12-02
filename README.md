# ZeroStack (ZS-32) & ZeroOS 3.0 — 从机器码到硬件分页 MMU 微内核操作系统的全自举封闭生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举软件生态：从自定义 32 位虚拟硬件（CPU / 8MB RAM / **4KB 单级硬件分页 MMU** / **Kernel/User 双特权级** / 硬件页错误异常 / 硬件抢占式定时中断 Timer IRQ + `ERET` / 320×200×32bpp VRAM / 2MB 虚拟磁盘 / 鼠标键盘 / 芯片音频）出发，由 41 条手写机器码五级自举至 **ZLang 2.0 自托管优化编译器 `zsc3`** 与 **ZLang 托管汇编器 `zsasm2`**，最终构建出具备**硬件虚拟地址隔离、页错误进程级容错、抢占式多任务窗口合成与机内反汇编/MMU 调试器**的完整操作系统 **ZeroOS 3.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v4.0 虚拟硬件 (纯 C + Win32, 零依赖)
├── bootstrap/              # Layer 1-4: 原始自举链 (不依赖外部编译器)
│   ├── stage0_hex0/        #   41 条手写机器码十六进制加载器 (164 B 位级自举)
│   ├── stage1_asm0/        #   双遍符号引导汇编器
│   ├── stage2_zsasm/       #   完整指令集汇编器 (支持 ECALL/ERET/.org/.equ)
│   └── stage3_zsc/         #   汇编 -> ZLang 1.0 过渡编译器 (zsc.s -> zsc2.z)
├── toolchain/              # Layer 4b: 生产级自托管工具链
│   ├── compiler/           #   ZLang 2.0 优化编译器 zsc3.z (Gen2 == Gen3 定点自举)
│   └── assembler/          #   ZLang 托管汇编器 zsasm2.z (与 zsasm.bin 位级一致)
├── sdk/                    # ZeroOS 3.0 系统 SDK (sys/gfx/audio/fs/ui/os_api/win_gfx)
│   └── crt/                #   运行时启动代码 (crt0.s / app_crt0.s / tool_crt0.s)
├── kernel/                 # Layer 5: ZeroOS 3.0 硬件分页 MMU 微内核
│   ├── boot.s              #   ECALL / Timer IRQ / Page Fault 硬件异常与页表切换
│   └── zeroos.z            #   4KB 页表管理、跨特权拷贝、抢占调度与多窗口合成器
├── apps/                   # Layer 6: 原生应用、用户态隔离窗口程序与游戏生态
│   ├── win_apps/           #   外部 MMU 隔离用户态窗口应用 (wbounce/wwave/wplasma/wfault)
│   ├── zdb/                #   ZDB 3.0 反汇编、实时 PCB 与 4KB 硬件页表检查器
│   ├── sysmon/             #   SysMon 3.0 (8MB RAM + 4x1MB 用户 Arena + ZeroFS 监视器)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (.zspr 动态精灵)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 2.0 IDE + 一键编译运行)
│   └── demos/              #   示例源码 (demo_plasma.z / demo_bounce.z)
├── tools/                  # 虚拟机内 ZeroFS 镜像打包与精灵初始化工具
├── tests/                  # 自动化测试 (asm0 / zsasm / IRQ / 硬件 MMU / OS 3.0 全验收)
├── docs/                   # 架构与 ISA/MMU/ABI 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 3.0 图形桌面
```

## ZeroOS 3.0 核心架构特性

1. **硬件 4KB 分页 MMU & Kernel/User 特权级隔离 (`vm/zsvm.c` v4.0)**
   - 8 MB 物理内存划分为：低 4 MB 内核区（Kernel Mode 直通物理访问）+ 高 4 MB **4 × 1 MB 独立用户进程物理 Arena**（`0x00400000..0x007FFFFF`）。
   - 每个用户态窗口 `.app` 拥有专属 4 KB 硬件页表（`PTBR` 位于 `0x00190000..0x00193FFF`），均将各自独立的代码/堆/栈映射到相同的虚拟地址空间：
     - `VA 0x00080000..0x000BFFFF` (Code/Data, 256 KB) → `Arena + 0x00000` `[V|W|U]`
     - `VA 0x001C0000..0x0023FFFF` (Private Heap/Canvas, 512 KB) → `Arena + 0x40000` `[V|W|U]`
     - `VA 0x00300000..0x0033FFFF` (Private Stack, 256 KB) → `Arena + 0xC0000` `[V|W|U]`
     - 内核区 (`0x000000..0x07FFFF`)、显存 (`0x380000..`) 与 MMIO (`0x3F0000..`) 在用户页表中保持未映射 (`PTE = 0`)，用户态任何越权访问均触发真实硬件页错误。
2. **多实例同虚拟地址并发 + 页错误进程级隔离容错**
   - 可同时运行多个 `wbounce.app` 实例，全部加载在相同虚拟地址 `0x00080000` 并绘制到私有虚拟画布 `0x001C0000`，由硬件 MMU 透明隔离到不同物理 Arena，经 `ECALL SYS_WIN_BLIT` 跨页安全拷贝提交至合成器。
   - 点击 Dock **`+FLT`** 或终端输入 `spawn fault` 启动恶意测试程序 `wfault.app`：该程序在用户态蓄意向内核 `0x00000000` 写入 `0xDEADBEEF`，硬件 MMU 立即触发 `Page Fault` 陷入 `_fault_handler`，ZeroOS 3.0 精准查杀违规 PID 并在底栏亮起红色告警 `FAULT PID X @0x000000 KILLED!`，内核、桌面与其他窗口进程 100% 持续正常运行。
3. **机内反汇编与实时硬件页表检查器 (`zdb.app` v3.0)**
   - 支持 `[DISASM]`（全 44 条 ZS-32 指令反汇编）、`[HEX]`、`[PROCS]`（实时查看内核/用户 PCB、特权模式 `USR`/`KRN`、`PTBR` 与 16 个寄存器）以及 **`[MMU]`**（通过 `SYS_PT_READ` 直接读取并展示指定 PID 的实时 4 KB 硬件页表映射与 `[VWU]`/`[FAULT!]` 权限）。

## 快速开始

### 1. 一键全量自举构建（从纯 C 虚拟机与手写机器码构建整套系统）
```powershell
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1
```

### 2. 启动 ZeroOS 3.0 图形桌面
```powershell
D:\ZeroStack\boot_zeroos.bat
```
- 开机自动并发启动 **`PROCMON [KRN]`**（内核态进程/IRQ/Fault 监视器）与 **`BOUNCE [USR]`**（MMU 隔离外部用户态窗口应用）。
- 左侧 Dock 上半区：`PLAY` / `SPR` / `CODE` / `ZDB` / `DISK`；下半区 `MMU`：`+SHL`（终端）/ `+BNC`（用户态弹球）/ `+WAV`（用户态示波器）/ `+FLT`（用户态页错误攻击容错演示）。
- 终端支持：`ps`、`spawn <bounce|wave|plasma|fault|procmon|*.app>`、`kill <pid>`、`ls`、`df`、`build <src.z> <out.app>`、`run <app>`、`zdb`。

### 3. 运行 ZeroOS 3.0 端到端自动化验收与截屏测试
```powershell
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os3.ps1
```

## 更多文档
- [ZS-32 v4.0 指令集、硬件分页 MMU、Timer IRQ 与 ZeroOS 3.0 系统调用规范](docs/ISA_SPEC.md)
