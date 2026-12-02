# ZeroStack (ZS-32 v5.0) & ZeroOS 5.0 — 双核 SMP 虚拟硬件 + 纯用户态 W^X 微内核 + ZLang 3.0 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP 虚拟硬件**（ZS-32 v5.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 8 路硬件原子自旋锁 + 8MB RAM + 4KB 单级硬件分页 MMU + W^X 代码写保护 + Kernel/User 双特权级 + 320×200×32bpp VRAM + 2MB 块磁盘 + 鼠标键盘 + 芯片音频）出发，由 41 条手写机器码五级自举至 **ZLang 3.0 自托管优化编译器 `zsc3`（支持 `struct`/`switch`/`case`/函数指针回调，Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管模块化链接器 `zld`（调用图 DCE + `.zexe` 分节封装 + 符号表）**，最终构建出教科书级**双核 SMP 纯用户态微内核操作系统 ZeroOS 5.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v5.0 双核 SMP 虚拟硬件 (纯 C + Win32, 零依赖)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链
│   ├── compiler/           #   ZLang 3.0 优化编译器 zsc3.z (switch/case + 函数指针 + struct)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 5.0 SDK (sys/gfx/audio/fs/ui/os_api/win_gfx) + crt/
├── kernel/                 # Layer 5: ZeroOS 5.0 双核 SMP 纯用户态微内核 (~88 KB)
│   ├── boot.s              #   Core 0 / Core 1 独立异常栈与上下文、MMU W^X 切换
│   └── zeroos.z            #   硬件自旋锁、双核调度、W^X 页表、事件路由、IPC 与合成器
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与原生应用生态
│   ├── win_apps/           #   全部桌面窗口均在 Core 1 PRIV_USER W^X 下运行:
│   │                       #     wprocmon(双核负载监视器), wshell(纯用户态终端),
│   │                       #     wpaint(交互画板+IPC), wipc(IPC总线信使),
│   │                       #     wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编 + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 3.0 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/demo_plasma.z, /src/demo_bounce.z)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包与精灵初始化工具
├── tests/                  # 全链路自动化测试 (IRQ / MMU / SMP / ZLang 3.0 / OS 3~5)
├── docs/                   # 完整 ISA/MMU/SMP/.zexe/IPC/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 5.0 双核 SMP 桌面
```

## ZeroOS 5.0 核心架构亮点

1. **双核 SMP 虚拟硬件 + 硬件原子自旋锁（`vm/zsvm.c` v5.0）**
   - Core 0（BSP）与 Core 1（AP）各自拥有完整独立的寄存器组、PC、PTBR、特权级与定时中断控制器，共享 8 MB 物理内存及 8 路单指令测试并置位硬件自旋锁（`MMIO_LOCK0..7`），通过 [test_smp.s](tests/test_smp.s) 并发竞态验证（`DUAL-CORE SMP + SPINLOCK PASS!`）。
   - **Core 0** 专职运行 PID 0 桌面窗口合成器与全屏应用启动器；**Core 1** 并行以抢占式 Timer IRQ 轮转调度全部用户态窗口进程（PID 1..4）。
2. **彻底“纯用户态”微内核（`wprocmon.app` & `wshell.app` 全部迁出内核）**
   - 桌面上的 **每一个窗口**（含 **`PROCMON [USR]`** 双核 `C0`/`C1` 实时负载监视器与 **`SHELL [USR]`** 交互终端）都是独立的 `.zexe` 用户态进程，全部运行在 **Core 1 `PRIV_USER` + 硬件 W^X（`.text` 只读 `PTE_W=0`）** 隔离沙箱中，内核仅保留合成器、页表、自旋锁、事件路由、IPC 与 ZeroFS 2.0 原语（内核体积由 104 KB 精简至 88 KB）。
3. **ZLang 3.0 + 机内 `/sys/zsc3.tool` → `/sys/zld.tool` `.zexe` 全闭环**
   - 编译器 `zsc3` 新增 `switch`/`case`/`default` 与函数指针回调（`&fn` + `cb(a, b)`），继续保持 **Gen2 == Gen3 SHA-256 定点自举**。
   - `/sys/zld.tool` 装入 ZeroFS 2.0 磁盘镜像：在纯用户态终端内执行 `build /src/demo_bounce.z /bin/myb.app` 即可在虚拟机内部直接完成 ZLang 3.0 编译 + 调用图 DCE 裁剪 + `.zexe` W^X/符号表链接！
4. **ZeroFS 2.0 树状目录 Inode 文件系统 + IPC + ZDB 符号反汇编**
   - 2 MB 磁盘划分为 2048 × 1 KB 非连续块与 128 个 Inode（10 直接块 + 1 单间接块），组织为 `/bin` `/sys` `/src` `/assets` `/home`。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 5.0 双核 SMP 图形桌面
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 5.0 双核 SMP + 机内自举 + W^X + IPC 自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os5.ps1
```

## 更多文档
- [ZS-32 v5.0 双核 SMP、硬件 MMU W^X、.zexe、IPC 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
