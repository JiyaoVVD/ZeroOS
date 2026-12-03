# ZeroStack (ZS-32 v6.0) & ZeroOS 9.0 — UNIX 进程全生命周期（`fork`+`exec`+`pipe`+`waitpid`）+ `ZeroScript` 脚本引擎 + 图形文件管理器全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP 虚拟硬件**（ZS-32 v6.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 8 路硬件原子自旋锁 + 8MB RAM + 4KB 单级硬件分页 MMU + W^X 代码写保护 + Kernel/User 双特权级 + 虚拟网卡 MMIO + 320×200×32bpp VRAM + 2MB 块磁盘 + 鼠标键盘 + 芯片音频）出发，由 41 条手写机器码五级自举至 **ZLang 3.5 自托管窥孔优化编译器 `zsc3`（3 行滑动窗口窥孔优化 + 强度削弱 + `#define`/`#include` + `struct`/`switch`/函数指针，Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管模块化链接器 `zld`（调用图 DCE + `.zexe` 分节封装 + 符号表）**，最终构建出完整的类 UNIX 双核 SMP 纯用户态微内核操作系统 **ZeroOS 9.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v6.0 双核 SMP + 虚拟网卡硬件 (纯 C + Win32, 零依赖)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链
│   ├── compiler/           #   ZLang 3.5 窥孔优化编译器 zsc3.z (#define/#include + 强度削弱 + 分支融合)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 9.0 SDK (sys/gfx/gfx3d/audio/fs/ui/os_api/win_gfx) + crt/
├── kernel/                 # Layer 5: ZeroOS 9.0 类 UNIX 双核 SMP 微内核 (~106 KB)
│   ├── boot.s              #   Core 0 / Core 1 异常现场、可重入按需/COW 缺页恢复与 SYS_EXEC EPC 重写
│   └── zeroos.z            #   PMM+引用计数、COW fork、exec、waitpid/Zombie、内核管道、ZeroFS 2.0、ZNET
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/脚本/文件管理应用生态
│   ├── win_apps/           #   全部桌面窗口均运行在 Core 1 PRIV_USER W^X + Demand Paging 沙箱:
│   │                       #     wpipe + exec_worker(UNIX fork+exec+pipe+waitpid 全闭环),
│   │                       #     zscript(ZeroScript 原生交互式脚本 REPL + 实时画布),
│   │                       #     zfiles(图形化树状文件浏览器 + .zspr 像素预览 + 一键运行),
│   │                       #     wshell(支持 cmd1 | grep/wc 真实内核管道), wfork, wvmm, wprocmon,
│   │                       #     wnet, w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D 射线投射 FPS 游戏
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编 + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 3.5 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/hello.zs ZeroScript 示例, /src/demo_inc.z 多文件 #include 等)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (IRQ/MMU/SMP/NIC/ZLang 3.5/OS 6~9 共 14 项端到端验收)
├── docs/                   # 完整 ISA/MMU/PMM/COW/UNIX/ZeroNet/.zexe/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 9.0 桌面
```

## ZeroOS 9.0 核心架构亮点

1. **完整 UNIX 进程生命周期：`fork()` + `exec()` + `pipe()` + `waitpid()` + 终端 `|` 流水线**
   - **`SYS_EXEC (30)`**：原地释放当前进程旧页表（自动递减共享/COW 页帧引用计数）、加载新 `.zexe` 映像、重置用户栈与 `LR=0 / EPC=0x00080000` 并直接 `ERET` 进入新程序。
   - **`SYS_WAITPID (31)` 与 Zombie 状态**：子进程退出时立即释放物理页与窗口并保留退出码进入 `ZOMBIE (state=2)`，由父进程通过 `os_waitpid` 回收退出状态（父进程先死时自动回收防泄漏）。
   - **4 路内核匿名管道（`SYS_PIPE (32)` / `WRITE (33)` / `READ (34)` / `CLOSE (35)`）**：512 B 环形缓冲区 + EOF 语义。
   - **实景演示**：`spawn pipe`（[win_pipe.z](apps/win_apps/win_pipe.z) + [exec_worker.z](apps/win_apps/exec_worker.z)）完整走通 `PIPE #0 OPEN → FORK+EXEC PID 4 → FIB(10)=55 管道流传输 → REAP P4 EXIT=42`；[win_shell.z](apps/win_apps/win_shell.z) 原生支持 `ls /bin | grep 3d`、`ls /bin | wc`、`cat /home/readme.txt | grep unix` 等真实内核管道命令。
2. **原生交互式脚本语言 `ZeroScript` REPL + 图形化文件管理器 `FILES [USR]`**
   - **`ZEROSCRIPT [USR]`（[win_script.z](apps/win_apps/win_script.z)）**：纯 ZLang 3.5 零依赖递归下降解释器，支持 26 个持久变量、运算符优先级表达式、`for i=1..100` 循环、`if` 条件、`run /src/hello.zs` 脚本文件执行及右侧 54×62 实时绘图画布（`rect` / `cls`）。
   - **`FILES [USR]`（[win_files.z](apps/win_apps/win_files.z)）**：可视化切换 `/bin` `/src` `/assets` `/home` `/sys`，支持直接渲染 `.zspr` 像素画精灵、文本内容预览以及一键 `[RUN]` 启动 `.zexe` 程序。
3. **坚实的系统底座（OS 6.0 ~ 8.0 全部 14/14 自动化回归通过）**
   - 硬件 Copy-on-Write `fork()` + PMM 1024 页帧引用计数 + 硬件按需分页（Demand Paging）+ ZLang 3.5 窥孔优化编译器 + ZeroNet 双机 UDP + Zero3D 定点 3D 引擎。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 9.0 图形桌面（在 SHELL 中可运行 spawn pipe / spawn script / spawn files / ls /bin | grep 3d）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 9.0 / 8.0 / 7.0 / 6.0 全套 14 项端到端自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os9.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os8.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os7.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os6.ps1
```

## 更多文档
- [ZS-32 v6.0 / ZeroOS 9.0 双核 SMP、UNIX 进程/管道、COW fork()、PMM 按需分页与 ZeroNet 完整规范](docs/ISA_SPEC.md)
