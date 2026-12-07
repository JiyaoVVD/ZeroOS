# ZeroStack (ZS-32 v14.0 "HYPERION") & ZeroOS 26.0.0 — 16 核真多线程 + x86-64/SSE2 JIT · 512 MB 内存 · 128 MB 磁盘 · `BLIT2D` 硬件 2D GPU · 8 核 `VORTEX` 流体

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码（100% 净室第一性原理独立实现，严格遵循 [工程、命名与 SemVer 版本规范](docs/ENGINEERING.md)）的垂直自举计算机生态：从自定义 32 位 **16 核真多线程对称 SMP + 净室 x86-64/SSE2 动态基本块 JIT + Direct Software TLB + 1280×720 HD 三模式显示 + 16 通道无锁 `BLIT2D` 硬件 2D GPU 引擎 + 硬件 IEEE-754 FPU + 512 MB 物理内存 + 128 MB 持久化块磁盘 + 4 通道复音音频 + 双向 UDP/TCP 虚拟网卡硬件**（ZS-32 v14.0 "HYPERION"：**16 个独立 CPU/MMU/中断/调试核心 Core 0..15** + 53 条 ISA 指令 + 硬件原子自旋锁 + **512 MB RAM / 448 MB 114,688 帧 PMM** + 4KB 硬件分页 MMU/W^X + **1280×720×32bpp 原生 720p HD** + **128 MB / 2,048 Inode ZeroFS 2.0 块磁盘**）出发，由 41 条手写机器码五级自举至 **ZLang 4.5 寄存器分配深度优化编译器 `zsc3`**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`**，最终构建出拥有 **`AURA 1.2` 1280×720 高清毛玻璃桌面 + 8 核 `VORTEX` 流体实验室 + `SYNAPSE` AI + `STRATA` SQL + `CHRONO` VCS + `ZeroDBG` + `ZeroAuth`** 的完整操作系统 **ZeroOS 26.0.0**。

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

## ZeroOS 26.0.0 "HYPERION" 核心里程碑（`ZS-32 v14.0` 激进硬件与执行引擎大跃升）

1. **VM 执行引擎架构革命（[zs32_jit.h](vm/zs32_jit.h)、[zsvm.c](vm/zsvm.c)）**
   - **净室 x86-64 + SSE2 基本块动态 JIT**：每核独立 2 MB 无锁 RWX 代码缓存，将整型 ALU、TLB 读写、分支跳转以及全部 8 条 IEEE-754 硬件 FPU 指令直译为宿主原生 x86-64 + SSE2 指令（`addss/subss/mulss/divss/sqrtss/cvtsi2ss/cvttss2si/ucomiss`），按 4 KB 页粒度精确维护自修改代码一致性（`jit_exec_page`），并通过 `--no-jit` 对比实现 `zsc3` 自编译 SHA-256 位级一致。
   - **每核 Direct Software TLB + 16 核真多线程宿主 SMP（`--mt`，GUI 默认启用）**：为 Core 1..15 分配独立 Win32 宿主线程并行执行（硬件 `__atomic_exchange_n` 原子自旋锁 + `MMIO_CORE_IDLE` 零空转休眠），Core 0 的 60 Hz VSync 再也不冻结 AP 核计算；配合 `gcc -O3 -march=native` 编译与 `--headless` 确定性单线程兼容模式。
   - **实测性能跃升（i7-10700 8C/16T 实测）**：1280×720 桌面稳态帧时由 `201.45 ms/帧 (5.0 FPS)` 降至 **空载 `8.30 ms/帧 (120.5 FPS)` / 8 核 `VORTEX` 满载 `17.61 ms/帧 (56.8 FPS)`**（**桌面帧率 11.4× 提升**）；`VORTEX` 64×48 Navier-Stokes 流体单步由 `~1,370 ms/步` 降至 **`~55 ms/步`（25× 提速，1.06 秒完成 19 步）**。
2. **ZS-32 v14.0 激进硬件配置（[boot.s](kernel/boot.s)、[zeroos.z](kernel/zeroos.z)、[fs.z](sdk/fs.z)、[gfx.z](sdk/gfx.z)）**
   - **16 核对称 SMP（Core 0..15，`MAX_PROCS = 17`，`MAX_WINS = 12`）+ 512 MB 物理内存（448 MB / 114,688 帧 PMM，单窗口 2 MB 物理 FB）+ 128 MB ZeroFS 2.0 磁盘（131,072 × 1 KB 块 / 2,048 Inodes，稀疏裁剪持久化）**。
   - **16 通道无锁硬件 2D GPU 引擎（`BLIT2D`，`MMIO_BLIT_CMD = 5..10`）**：单次指令完成 2D 矩形填充、Alpha 混合、带步幅窗口拷屏、垂直/水平渐变与蓝图网格绘制；内核 `copy_from_user`/`copy_to_user` 全面切换 DMA `hw_blit_copy`。
   - **多核应用升级**：`VORTEX` 扩展至 **8 核并行流体求解**（7 个工作线程），`System Monitor` 升级至 **16 核 `C0..C15` 实时监控 + 512 MB / 114,688 帧面板**；新增 [verify_os26.ps1](tests/verify_os26.ps1)（3/3），OS 26.0 ~ 6.0 共 **22 套 68 项**全代际回归 100% 通过。

## ZeroOS 25.1.0 核心里程碑（`AURA 1.1` HD 全家桶 + `VORTEX` 5 核流体物理沙盒）

1. **`VORTEX` 5 核 IEEE-754 FPU 实时流体与弹性粒子物理实验室（[win_vortex.z](apps/win_apps/win_vortex.z) → `/bin/vortex.app`）**
   - 100% 净室第一性原理实现二维不可压缩 **Navier-Stokes 网格流体求解器**（`64×48` float32 网格：涡度约束、散度与 6 轮并行 Jacobi 压力投影、无散度速度投影、半拉格朗日双线性平流与 RGB 三通道彩色染料）+ **48 个耦合弹性刚体粒子**（流体驱动 + 障碍物/边界弹性反弹 + 粒子间碰撞分离）。
   - 多核并行行带调度（最多同时激活 **5 核 SMP** 并行求解与高清渲染），内置中央圆柱障碍物与双色振荡喷嘴实时生成 **Kármán 涡街**；支持 **Dye / Velocity / Curl (Vorticity) / Pressure** 四种科学视图切换，以及鼠标实时搅动流体与绘制固体障碍物。
2. **`AURA 1.1` 高清桌面体验与 5 大主力应用 HD 重做**
   - **8×16 高清清晰标题字库 + 硬件鼠标滚轮 + 左右半屏分屏吸附**：新增 `gfx_text16`/`wg_text16` 8×16 清晰字模（带小写下伸字母基线对齐）、`MMIO_MOUSE_WHEEL (0x003F01E0)` 硬件滚轮事件路由、以及 720p 窗口标题栏 `[<]`/`[>]` 一键左右半屏分屏（`560×336`）。
   - **五大主力应用全面高清全词化**：`Code IDE 4.5`（顶部全词工具栏 + 5 个可点击源码标签页 + 滚轮滚动）、`File Explorer`（双栏高清目录浏览器 + 6 目录标签含 `/var` + 4× `.zspr` 预览 + 文本预览）、`Web Browser 2.0`（全词导航/书签栏 + HD 内联图片修复 + 滚轮滚动）、`ZeroGL 3D`（全词控制栏 + 底部 3D 管线遥测面板）、`Settings`（8×16 标题 + 高清主题预览卡片 + 全词自启设置），并保持 640×400 旧模式 100% 向后兼容。
3. **SemVer `25.1.0` 首次小版本迭代 + 全代际回归全绿**
   - 严格遵循 [ENGINEERING.md](docs/ENGINEERING.md) 语义化版本规范，新增 [verify_os25_1.ps1](tests/verify_os25_1.ps1)（3/3），OS 25.1 ~ 6.0 共 21 套 65 项端到端验收全部通过。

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

# 3. 运行 ZeroOS 26.0 ~ 6.0 全套 22 组 68 项端到端自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os26.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os25_1.ps1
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
