# ZeroStack (ZS-32) & ZeroOS 4.0 — 从机器码到硬件 W^X MMU、IPC 与树状 Inode 文件系统的全自举封闭生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举软件生态：从自定义 32 位虚拟硬件（ZS-32 v4.0 CPU / 8MB RAM / **4KB 单级硬件分页 MMU** / **Kernel & User 双特权级** / **硬件 W^X 只读代码段保护** / 硬件页错误异常 / 抢占式定时中断 Timer IRQ + `ERET` / 320×200×32bpp VRAM / 2MB 块磁盘 / 鼠标键盘 / 芯片音频）出发，由 41 条手写机器码自举至 **ZLang 2.0 自托管优化编译器 `zsc3`**、**ZLang 托管汇编器 `zsasm2`** 与 **自托管模块化链接器 `zld`（支持调用图死代码消除 DCE、`.zexe` 分节封装与符号表）**，最终构建出具备**硬件虚拟地址隔离、W^X 代码写保护、用户态交互窗口事件、跨进程微内核 IPC 消息总线、ZeroFS 2.0 树状目录 Inode 文件系统及符号级反汇编/MMU 调试器**的完整操作系统 **ZeroOS 4.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v4.0 虚拟硬件 (纯 C + Win32, 零依赖)
├── bootstrap/              # Layer 1-4: 原始自举链 (不依赖外部编译器)
│   ├── stage0_hex0/        #   41 条手写机器码十六进制加载器 (164 B 位级自举)
│   ├── stage1_asm0/        #   双遍符号引导汇编器
│   ├── stage2_zsasm/       #   完整指令集汇编器 (ECALL/ERET/.org/.equ)
│   └── stage3_zsc/         #   汇编 -> ZLang 1.0 过渡编译器 (zsc.s -> zsc2.z)
├── toolchain/              # Layer 4b: 生产级自托管工具链
│   ├── compiler/           #   ZLang 2.0 优化编译器 zsc3.z (Gen2 == Gen3 定点自举)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表)
├── sdk/                    # ZeroOS 4.0 系统 SDK (sys/gfx/audio/fs/ui/os_api/win_gfx)
│   └── crt/                #   运行时启动代码 (crt0.s / app_crt0.s / tool_crt0.s)
├── kernel/                 # Layer 5: ZeroOS 4.0 硬件 MMU W^X + IPC 微内核
│   ├── boot.s              #   ECALL / Timer IRQ / Page Fault 异常与页表/特权切换
│   └── zeroos.z            #   4KB W^X 页表、事件路由、IPC 邮箱、抢占调度与合成器
├── apps/                   # Layer 6: 原生 .zexe 应用、交互式用户态窗口程序与游戏
│   ├── win_apps/           #   外部 MMU 隔离用户态窗口应用:
│   │                       #     wpaint(交互画板+IPC), wipc(IPC总线信使), wbounce,
│   │                       #     wwave, wplasma, wfault(攻击内核), wwxfault(自改代码)
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编 + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 2.0 IDE + 一键编译运行)
│   └── demos/              #   示例源码 (/src/demo_plasma.z, /src/demo_bounce.z)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包与精灵初始化工具
├── tests/                  # 全链路自动化测试 (IRQ / MMU / OS 3.0 / OS 3.5 / OS 4.0)
├── docs/                   # 架构、ISA/MMU、.zexe、IPC 与 ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 4.0 图形桌面
```

## ZeroOS 4.0 核心技术栈（方向 A + B + C 全量落地）

### 1. 自托管链接器 `zld` + `.zexe` 格式 + 死代码消除 DCE + ZDB 符号反汇编（方向 C）
- **`zld.z`**：解析 `zsc3` 产出的模块边界（`;@MOD`）与函数单元（`;@FUNC` / `;@ENDFUNC` / `;@DATA`），执行**调用图可达性死代码消除（DCE）**，自动剔除未引用的 SDK 函数（用户态窗口程序体积直降 **65%–77%**，如 `wwave` 从 23.8 KB 缩减至 5.4 KB、`wbounce` 从 25.4 KB 缩减至 8.7 KB）。
- **`.zexe` 分节可执行格式**：32 字节头（`"ZEXE"`）+ 4 KB 页对齐隔离的 `.text` / `.data` + 末尾嵌入式函数符号表。
- **ZDB 3.5 符号级反汇编**：直接读取 `.zexe` 符号表，在 `[DISASM]` 中高亮 `<_app_start>` / `<os_syscall>` 等函数入口、自动将 `CALL` 跳转目标还原为真实函数名（如 `CALL main`），并在底栏实时显示当前所在函数与偏移。

### 2. 硬件 W^X 代码写保护 + 用户态交互窗口事件 + 微内核 IPC（方向 A）
- **硬件 W^X（`PTE_W = 0`）**：ZeroOS 装载 `.zexe` 时将 `.text` 映射为只读 `[V-U]`、`.data`/堆/栈映射为读写 `[VWU]`。在 ZDB `[MMU]` 中可直接观察到 `080000 TEXT -> [V-U]` 与 `082000 DATA -> [VWU]`；运行 `spawn wx`（`wwxfault.app`）尝试改写自身 `0x080000` 代码页会立刻触发硬件写保护页错误并仅精准查杀该 PID。
- **用户态窗口事件路由（`SYS_WIN_POLL`）**：合成器将窗口局部鼠标坐标、点击锁存与焦点键盘事件安全路由至独立用户态窗口进程。`wpaint.app` 实现 100% 用户态硬件隔离的交互式画板。
- **微内核跨进程 IPC 消息总线（`SYS_IPC_SEND` / `SYS_IPC_RECV`）**：每进程独立邮箱队列 + 跨页表安全拷贝。`wpaint.app` 绘画时实时通过 IPC 广播笔触与颜色事件，完全独立物理 Arena 中的 `wipc.app` 实时接收并显示；Shell 也支持 `send <pid|*> <msg>` 直接向任意用户态窗口发消息。

### 3. ZeroFS 2.0 树状目录 Inode 文件系统（方向 B）
- 2 MB 虚拟磁盘采用 **2048 × 1 KB 块 + 128 个 64 B Inode（10 直接块 + 1 单间接块，单文件最大 266 KB，非连续无碎片分配）**。
- 系统镜像组织为规范树状目录：`/bin`、`/sys`、`/src`、`/assets`、`/home`。
- Shell 完整支持 `cd`、`pwd`、`ls`、`mkdir`、`rmdir`、`rm`、`cat`、`cp`、`stat`、`df`、`ps`、`spawn`、`kill`、`send`、`build`、`run`、`zdb`。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 4.0 图形桌面
D:\ZeroStack\boot_zeroos.bat

# 3. 运行全链路自动化验收与截屏测试
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os35.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os4.ps1
```

## 更多文档
- [ZS-32 v4.0 指令集、硬件 MMU W^X、.zexe、IPC 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
