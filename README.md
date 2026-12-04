# ZeroStack (ZS-32 v13.0) & ZeroOS 25.0.0 — 1280×720 HD `AURA` 桌面 · 8 核对称 SMP · 64 MB 内存 · 16 MB 磁盘 · `SYNAPSE` AI · `STRATA` SQL · `CHRONO` VCS 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码（100% 净室第一性原理独立实现，严格遵循 [工程、命名与 SemVer 版本规范](docs/ENGINEERING.md)）的垂直自举计算机生态：从自定义 32 位 **8 核对称 SMP + 1280×720 HD / 640×400 / 320×200 三模式显示控制器 + 硬件 2D Alpha/渐变 Blitter DMA + 硬件调试单元 + 硬件 IEEE-754 FPU + 64 MB 物理内存 + 16 MB 持久化块磁盘 + 4 通道复音音频 + 双向 UDP/TCP Server/TCP Client 虚拟网卡硬件**（ZS-32 v13.0：**8 个独立 CPU/MMU/中断/调试核心 Core 0..7** + 53 条 ISA 指令 + 8 路硬件原子自旋锁 + **64 MB RAM / 32 MB 8192 帧 PMM** + 4KB 硬件分页 MMU/W^X + **1280×720×32bpp 原生 720p HD** + **16 MB / 512 Inode ZeroFS 2.0 块磁盘**）出发，由 41 条手写机器码五级自举至 **ZLang 4.5 寄存器分配深度优化编译器 `zsc3`**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`**，最终构建出拥有 **`AURA` 1280×720 高清毛玻璃桌面（完整大小写字库 + 16×16 像素图标 + 四列分类应用启动器 + 全局悬停功能提示）+ `SYNAPSE` 多核神经网络实验室 + `STRATA` 嵌入式 SQL 数据库 + `CHRONO` SHA-256/LZ77 版本控制 + `ZeroDBG` 硬件调试器 + `ZeroAuth` 安全体系 + 多库 `.zso`** 的完整操作系统 **ZeroOS 25.0.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v13.0 8 核 SMP + 1280x720 HD + 64MB RAM + 16MB 磁盘 + Alpha/渐变 Blitter DMA + FPU + HW-DBG + UDP/TCP
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.5 寄存器分配器 + IEEE-754 FPU 全链路支持)
│   ├── compiler/           #   ZLang 4.5 寄存器分配优化编译器 zsc3.z (R6..R10 局部寄存器缓存 + 寄存器直达窥孔融合 + 浮点字面量)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，960 KB 源码缓冲，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (512 KB 源码缓冲 + 4000 符号 + DCE + .zexe + 嵌入式符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 25.0 SDK (aura_ui.z 16x16 图标/Tooltip + 大小写字库 + 16MB ZeroFS + synapse_nn.z + strata_db.z + chrono_vcs.z + .zso)
├── kernel/                 # Layer 5: ZeroOS 25.0 8 核对称 SMP 类 UNIX 微内核 (~262 KB, 68 条 ECALL, 32MB PMM, 1MB/窗 HD 显存)
│   ├── boot.s              #   Core 0 (BSP) + Core 1..7 (AP1..7) 独立异常上下文、错峰时钟切片与按需/COW/硬件调试陷阱恢复
│   └── zeroos.z            #   AURA 1280x720 高清桌面 + 四列分类应用启动器 + 640x400 兼容模式 + SYS_PTRACE + ZeroAuth + 多库 .zso
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 AI/SQL/VCS/调试/3D/商店/浏览器/设置/多线程/IDE/光追/跑分/Web/音频生态
│   ├── win_apps/           #   运行在 Core 1..7 PRIV_USER W^X 沙箱中的窗口进程（支持 HD 768 KB 自适应大画布）:
│   │                       #     synapse(SYNAPSE AI Lab: Digits/2D Map/Pause/Clear/Reset/Save/Load 完整可读界面 + 3 核 FPU 神经网络),
│   │                       #     strata(STRATA SQL Studio: Show All/Top >=85/Stats/+ Add Row/Run SQL 完整可读工具栏 + SQL 网格),
│   │                       #     wprocmon(System Monitor: 8 核 C0..C7 实时负载卡片 + 64MB RAM / 8192 帧 + 完整进程表),
│   │                       #     wshell(Terminal: 支持 synapse/strata/chrono/write/whoami/su/chmod/lock/sha256/bt/zso/Ctrl+C/zpkg/|管道),
│   │                       #     zdbg(ZeroDBG), zgl3d(ZeroGL 3D), zstore(App Store), zbrowser(Web Browser), zray(3 核光追), zbench, zsettings,
│   │                       #     wthread, zide(Code IDE 4.0), zhttpd(HTTP + ZeroVNC + /api/sql), wvmm, wshm, zsynth, zfiles, zscript, wpipe, wfork, wnet, w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编含 IEEE-754 FPU + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon (物理内存图 + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (全屏 ZLang IDE)
│   └── demos/              #   示例源码 (/src/demo_inc.z, /src/inc_math.z, /src/demo_bounce.z, /src/hello.zs 等)
├── tools/                  # 虚拟机内 16 MB ZeroFS 2.0 树状镜像打包/权限设定/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 25.0 共 20 套 62 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 工程/命名/SemVer 规范 (ENGINEERING.md) + 完整 ZS-32 v13.0 / ZeroOS 25.0 规范 (ISA_SPEC.md)
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 25.0 AURA 1280×720 原生高清桌面 (8 核 64 MB RAM)
```

## ZeroOS 25.0.0 核心里程碑（后续启用 SemVer `MAJOR.MINOR.PATCH` 迭代）

1. **ZS-32 v13.0 硬件配置大换代（[zsvm.c](vm/zsvm.c)、[boot.s](kernel/boot.s)、[fs.z](sdk/fs.z)、[zeroos.z](kernel/zeroos.z)）**
   - **显示控制器升级至 1280×720 (720p HD) × 32bpp**：新增硬件 Mode 2（`VRAM_HD = 0x01000000`、`BACKBUF_HD = 0x01400000`）、硬件水平渐变 Blitter DMA（`MMIO_BLIT_CMD = 4`）以及启动模式寄存器 `MMIO_BOOT_DISP`（交互式桌面默认 1280×720 HD，旧测试自动兼容 640×400）。
   - **8 核对称 SMP + 64 MB 物理内存 + 16 MB ZeroFS 2.0**：CPU 核心由 4 核扩容至 **8 核（Core 0..7 全部真实调度）**，物理内存由 16 MB 扩容至 **64 MB（32 MB / 8192 帧 PMM，单窗口 HD 画布最高 768 KB）**，磁盘由 4 MB / 128 Inode 扩容至 **16 MB / 16,384 块 / 512 Inodes**。
2. **`AURA` 1280×720 高清桌面与全面可读性重构（[aura_ui.z](sdk/aura_ui.z)、[gfx.z](sdk/gfx.z)、[win_gfx.z](sdk/win_gfx.z)）**
   - **完整大小写字库 + 16×16 原创像素图标库**：新增真小写字母 `a..z` 点阵字模与 15 套 16×16 像素图标，彻底告别刺眼全大写与 `+SHL`/`+BNC`/`+THR` 密码式缩写。
   - **智能侧边栏 + 四列分类应用启动器 + 全局悬停提示（Tooltip）**：左侧精简为 10 个带图标与副标题的主力应用卡片；点击顶部 `[Apps]` 弹出 `796×512` 四列毛玻璃分类启动器（`AI & Data` / `Development` / `System & Kernel` / `Graphics & Games`），鼠标悬停任意控件自动浮现完整功能说明；同步翻新 `System Monitor`（8 核实时监控）、`SYNAPSE AI Lab`、`STRATA SQL Studio`、`Terminal` 为 HD 完整可读标签。
3. **SemVer 版本规范入库（[ENGINEERING.md](docs/ENGINEERING.md)）+ 62/62 全代际回归全绿**
   - 自 `25.0.0` 起全面启用 `MAJOR.MINOR.PATCH` 语义化版本；OS 25.0 ~ 6.0 共 20 套 62 项端到端验收全部通过。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img 16MB）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 25.0 AURA 1280×720 原生高清桌面（8 核 / 64 MB RAM / 点击 [Apps] 探索全部 28 款原生应用！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 25.0 ~ 6.0 全套 20 组 62 项端到端自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os25.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os24.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os23.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os22.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os21.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os20.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os19.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os18.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os17.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os16.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os15.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os14.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os13.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os12.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os11.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os10.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os9.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os8.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os7.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os6.ps1
```

## 更多文档
- [ZeroStack 演化编年史：从 164 B 手写机器码到 ZeroOS 25.0.0 AURA（全 25 代完整复盘）](docs/EVOLUTION.md)
- [ZeroStack 工程规范、独立原创命名原则与 SemVer 版本制度](docs/ENGINEERING.md)
- [ZS-32 v13.0 / ZeroOS 25.0 完整规范（1280×720 HD AURA、8 核 SMP、64 MB RAM、16 MB ZeroFS 2.0、SYNAPSE AI、STRATA SQL、CHRONO VCS、HW-DBG 与多 .zso）](docs/ISA_SPEC.md)
