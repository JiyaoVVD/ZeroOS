# ZeroStack (ZS-32 v6.0) & ZeroOS 7.0 — ZLang 3.5 窥孔优化编译器 + 硬件按需分页（Demand Paging）与动态 PMM 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP 虚拟硬件**（ZS-32 v6.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 8 路硬件原子自旋锁 + 8MB RAM + 4KB 单级硬件分页 MMU + W^X 代码写保护 + Kernel/User 双特权级 + 虚拟网卡 MMIO + 320×200×32bpp VRAM + 2MB 块磁盘 + 鼠标键盘 + 芯片音频）出发，由 41 条手写机器码五级自举至 **ZLang 3.5 自托管窥孔优化编译器 `zsc3`（3 行滑动窗口窥孔优化 + 强度削弱 + `#define`/`#include` + `struct`/`switch`/函数指针，Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管模块化链接器 `zld`（调用图 DCE + `.zexe` 分节封装 + 符号表）**，最终构建出具备 **动态 1024 页帧物理内存管理器（PMM）+ 硬件按需分页（Demand Paging）+ 双核 SMP + ZeroNet 双机 UDP + Zero3D 定点 3D 引擎** 的微内核操作系统 **ZeroOS 7.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v6.0 双核 SMP + 虚拟网卡硬件 (纯 C + Win32, 零依赖)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链
│   ├── compiler/           #   ZLang 3.5 窥孔优化编译器 zsc3.z (#define/#include + 强度削弱 + 分支融合)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 7.0 SDK (sys/gfx/gfx3d/audio/fs/ui/os_api/win_gfx) + crt/
├── kernel/                 # Layer 5: ZeroOS 7.0 动态 PMM + 硬件按需分页微内核 (~85 KB)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需缺页恢复 (ERET 重执行 EPC)
│   └── zeroos.z            #   1024 页帧 PMM 位图、按需分页解析器、#include 预处理器、ZNET 与合成器
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D 原生应用生态
│   ├── win_apps/           #   全部桌面窗口均运行在 Core 1 PRIV_USER W^X + Demand Paging 沙箱:
│   │                       #     wvmm(PMM 1024 页帧位图与按需分页压力测试), wprocmon(双核+PMM+DP),
│   │                       #     wshell(含 pmm/netstat/ping/netput/build), wnet, w3d,
│   │                       #     wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D 射线投射 FPS 游戏
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编 + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 3.5 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/demo_inc.z + /src/inc_math.z 多文件 #include 示例等)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (IRQ/MMU/SMP/NIC/ZLang 3.5/PMM+DP/Dual-VM Net/Zero3D)
├── docs/                   # 完整 ISA/MMU/PMM/Demand Paging/ZeroNet/.zexe/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 7.0 桌面
```

## ZeroOS 7.0 核心架构亮点

1. **ZLang 3.5 自托管窥孔优化编译器 + 多文件 `#include` / `#define`（`toolchain/compiler/zsc3.z`）**
   - **3 行滑动窗口汇编窥孔优化器**：自动消除 `PUSH R1 / <纯加载> / POP R2` 冗余栈内存读写（转为零访存 `MOV R2, R1`）、消除紧邻 `STW / LDW` 同偏移重复回读，并将条件比较与分支融合为单条 `BEQ`/`BNE`/`BLT`/`BGE`。
   - **编译期强度削弱与立即数比较**：`* 2^k` 自动转为单条 `SHLI`，立即数 `*`/`/`/`%` 与 `<`/`>`/`<=`/`>=`/`==`/`!=` 零栈帧计算；同时支持 `#define` 常量宏与机内 ZeroFS 2.0 多文件 `#include "/path"` 展开（`build /src/demo_inc.z /bin/myinc.app`）。
   - **实测收益（仍保持 Gen2 == Gen3 SHA-256 定点自举）**：`zero3d.app` `.text` 缩小 **18.1%**，`zld.bin` 缩小 **15.6%**，`vanguard.app` `.text` 缩小 **14.7%**，`zeroos.rom` 内核缩小 **14.6%**。
2. **动态 1024 页帧物理内存管理器（PMM）+ 硬件按需分页（Demand Paging）**
   - 取消静态 4×1 MB 固定 Arena 分配，将 4 MB 用户物理内存（`0x00400000..0x007FFFFF`）统一纳入 **1024 × 4 KB 位图页帧管理器（PMM）**。
   - 用户进程启动时仅分配实际所需的 `.text`（只读 W^X `PTE_W=0`）、`.data` 与 **1 页初始栈（`0x0033F000`）**；堆区（`0x1C0000..0x23FFFF`）与其余栈页初始均未映射。开机双用户窗口仅占用 **36 页帧（144 KB）**，相较静态 Arena 的 2048 KB 节省 **93% 物理内存**。
   - 访问未映射堆/懒栈页时触发真实硬件 Page Fault → [boot.s](kernel/boot.s) 完整保存 16 个用户寄存器与精确缺页 `EPC` → 内核分配零填充 4 KB 物理页并安装 PTE → `ERET` 透明重执行缺页指令；进程退出/被杀/触发非法 W^X 越界时，内核自动回收其全部物理页帧（零泄漏）。
   - 新增纯用户态实时物理内存监视与按需分页测试工具 **`VMM/PMM [USR]` (`wvmm.app`)**（支持一键 `+64K` 堆按需缺页与 `STK` 100 层深递归懒栈增长，实时点亮 1024 帧物理内存位图）及终端 `pmm` 命令。
3. **ZeroNet 跨机 UDP + Zero3D 定点 3D 引擎 + 双核 SMP 全生态兼容**
   - 双虚拟机真实 UDP 联机（`PING/PONG`、聊天、`netput` 跨机文件落盘）与 Zero3D（`w3d.app` + `zero3d.app` CYBERMAZE 3D）在 ZLang 3.5 优化 + 按需分页新内核下全量通过回归验收。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 7.0 图形桌面（在 SHELL 中可运行 pmm / spawn vmm / build /src/demo_inc.z /bin/myinc.app）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 7.0 自动化验收（PMM + 堆/栈按需分页 + 页帧回收 + W^X + 机内 #include 编译）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os7.ps1

# 4. 运行 ZeroOS 6.0 回归验收（双机 UDP ZeroNet + Zero3D 窗口 + CYBERMAZE 3D FPS）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os6.ps1
```

## 更多文档
- [ZS-32 v6.0 / ZeroOS 7.0 双核 SMP、动态 PMM、硬件按需分页、ZeroNet、W^X 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
