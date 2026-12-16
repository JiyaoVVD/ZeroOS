# ZeroStack 演化编年史（Evolution Chronicle）

> **从 164 字节手写十六进制机器码，到 8 核 64 MB 1280×720 高清桌面 + 神经网络实验室的完整自举文明**
>
> 记录周期：2026-12-02 ~ 2026-12-04 · 26 次主干提交 · 25 个系统代际（`ZeroOS 1.0` → `25.0.0`）· 100% 净室第一性原理独立实现

---

## 一、全景概览与工程规模

**ZeroStack** 是一次自底向上的垂直全栈计算机系统实验：不依赖任何第三方代码、不借用外部编译器/内核/GUI 框架，仅以宿主机最基础的 Win32 窗口/音频/Socket 原语实现一台自定义 32 位虚拟计算机（**ZS-32**），再从 **41 条手写机器码（`hex0.bin`，164 B）** 出发，逐级自举出汇编器、优化编译器、链接器、多核微内核、层次化文件系统、共享库体系、图形桌面与应用生态。

截至 **ZeroOS 25.0.0（提交 `d06539e`）**，项目静态规模与运行能力如下：

| 维度 | 当前规模（`ZeroOS 25.0.0` / `ZS-32 v13.0`） |
| :--- | :--- |
| **源码总规模** | **117 个文件 / 40,622 行代码**（`.z` ZLang 27,808 行 · `.s` 汇编 4,767 行 · `.ps1` 构建与测试 4,020 行 · `.c` 虚拟机 2,162 行 · `.a0` 1,009 行 · `.hex` 479 行 · 文档/脚本 377 行） |
| **虚拟硬件平台** | **ZS-32 v13.0**：8 核对称 SMP（`Core 0..7`）、53 条 ISA 指令（含 8 条 IEEE-754 硬件 FPU）、4 KB 硬件分页 MMU + W^X、64 MB 物理内存（32 MB / 8,192 帧 PMM）、16 MB / 512 Inode 磁盘、1280×720×32bpp HD 三模式显示 + Alpha/渐变 Blitter DMA、4 通道复音音频、双向 UDP/TCP 虚拟网卡、硬件调试单元 |
| **自托管工具链** | 五级自举链（`hex0 → asm0 → zsasm → zsc/zsc2 → zsc3 + zsasm2 + zld`），达成 **Gen2 == Gen3 SHA-256 不动点校验**，并可在 ZeroOS 内部自编译 `.zexe` 与 `.zso` |
| **微内核与系统调用** | `zeroos.rom`（~263 KB），**68 条 `ECALL` 系统调用**，支持按需分页、COW `fork()`、`exec()`/`waitpid()`/`pipe()`、POSIX 零拷贝共享内存与信号、用户态多线程、多 `.zso` 动态映射、`SYS_PTRACE` 硬件调试、UNIX `rwx` 权限与 FIPS SHA-256 认证 |
| **原生应用生态** | **36+ 款独立 `.app` 用户态沙箱应用** + **2 个零拷贝共享库**（`libzero.zso`、`libgl.zso`），涵盖 `AURA` 桌面、`SYNAPSE` 多核神经网络、`STRATA` SQL 数据库、`CHRONO` VCS、`ZeroDBG`、`ZeroGL 3D`、`ZeroBrowser 2.0`、`ZeroStore`、`ZeroVNC`、`ZeroSynth`、`ZIDE 4.0`、`CYBERMAZE 3D` 等 |
| **自动化验证** | **20 套端到端回归测试套件（`os6` ~ `os25`，共 62/62 项测试全部通过）** + 底层 `hex0`/MMU/IRQ/SMP/FPU/NIC 自检 + 逐版本渲染截图复核 |

---

## 二、垂直架构与五级自举链（Stage 0 → Stage 4）

ZeroStack 的根基在于“可验证的信任链”：所有高层语言与系统工具均不依赖外部交叉编译器生成机器码，而是严格通过五级自举链在 ZS-32 虚拟机内一步步“从泥土中长出来”。

```mermaid
flowchart TD
    VM["Layer 0: ZS-32 虚拟硬件平台 (vm/zsvm.c)<br/>从单核 320x200 演进至 v13.0 8核 SMP / 64MB RAM / 1280x720 HD / FPU / MMU"]
    S0["Stage 0: hex0.hex (41条手写机器码 -> 164 B)<br/>二进制位级一致自举校验 (Gen1 == Gen2)"]
    S1["Stage 1: asm0.hex (十六进制手写)<br/>首个符号助记符与标签汇编器"]
    S2["Stage 2: zsasm.a0 (由 asm0 汇编)<br/>完整 ZS-32 汇编器"]
    S3["Stage 3: zsc.s -> zsc2.z<br/>汇编手写初代编译器 -> 首个 ZLang 自托管编译器"]
    S4["Stage 4: 生产级自托管工具链<br/>zsc3.z (ZLang 4.5 RegAlloc + FPU) · zsasm2.z (位级一致) · zld.z (DCE + .zexe)"]
    K["Layer 5: ZeroOS 25.0.0 微内核 (boot.s + zeroos.z)<br/>8核调度 · PMM/COW/按需分页 · ZeroFS 2.0 · 多.zso · ZeroAuth · AURA 桌面"]
    A["Layer 6: 纯用户态 W^X 沙箱生态<br/>SYNAPSE AI · STRATA SQL · CHRONO VCS · ZeroDBG · ZeroGL 3D · Browser · IDE · Store"]

    VM --> S0 --> S1 --> S2 --> S3 --> S4 --> K --> A
```

### 工具链自身演化轨迹
1. **`ZLang 1.0 ~ 2.0`（`zsc` / `zsc2`）**：基础整型表达式、函数调用、结构体与数组，完成从汇编到高级语言的首次跨越。
2. **`ZLang 3.0`（ZeroOS 5.0）**：支持内联结构体与完整内核/应用工程规模，诞生可运行在 ZeroOS 内部的 `/sys/zsc3.tool`、`/sys/zsasm2.tool`、`/sys/zld.tool`。
3. **`ZLang 3.5`（ZeroOS 7.0）**：引入预处理器（`#include` / `#define`）与初代窥孔优化器，支持系统内多文件工程编译。
4. **`ZLang 4.0`（ZeroOS 14.0）**：原生编译期 IEEE-754 浮点字面量（如 `3.141593f`）、8 条硬件 FPU 内建原语（`fadd`..`flt`）以及 4 行滑动窗口窥孔栈融合与常量折叠。
5. **`ZLang 4.5`（ZeroOS 19.0）**：新增 **局部寄存器分配器（`R6..R10` 热局部变量驻留寄存器）** 与寄存器直达窥孔融合，通过 **Gen2 == Gen3 SHA-256 不动点校验**，在保留纯自举简洁性的同时大幅释放多核与 FPU 性能。

---

## 三、六大演化纪元完整编年（ZeroOS 2.0 → 25.0.0）

项目的演化并非事先画好一张僵硬的蓝图，而是沿着**“硬件能力瓶颈 → 内核机制补齐 → 开发与调试工具成熟 → 高层原生应用爆发 → 体验与工程规范重构”**的螺旋节律自然生长。全过程可分为六大纪元：

```mermaid
flowchart LR
    E1["纪元一: 2.0 - 5.0<br/>MMU/W^X/ZeroFS/双核微内核"]
    E2["纪元二: 6.0 - 10.0<br/>UNIX 原语/COW/管道/TCP"]
    E3["纪元三: 11.0 - 15.0<br/>复音音频/VNC/FPU/640p HD"]
    E4["纪元四: 16.0 - 19.0<br/>IDE/浏览器/多线程/4核+RegAlloc"]
    E5["纪元五: 20.0 - 22.0<br/>多.zso/3D管线/HW调试/ZeroAuth"]
    E6["纪元六: 23.0 - 25.0.0<br/>STRATA/CHRONO/SYNAPSE/8核 AURA 720p"]

    E1 --> E2 --> E3 --> E4 --> E5 --> E6
```

---

### 纪元一：内核奠基与硬件隔离（`ZeroOS 2.0` → `5.0`，2026-12-02）

这一阶段完成了从“裸机单任务图形程序”向“受硬件 MMU 保护的双核微内核操作系统”的本质跃迁。

| 版本 | 提交 | 核心突破与里程碑意义 |
| :--- | :--- | :--- |
| **ZeroOS 2.0** | `a7a8efd` | 工程化仓库基线：320×200 桌面、`Star Vanguard` 弹幕射击、精灵编辑器、`Code Studio`、`ZDB`、`SysMon` 与 5 级自举链雏形。 |
| **ZeroOS 3.0** | `e2548dc` | **4 KB 硬件分页 MMU + 特权级隔离（`PRIV_KERN` / `PRIV_USER`）**：首个真正隔离在用户态沙箱中的窗口应用，非法越界访问触发硬件异常而非弄崩内核。 |
| **ZeroOS 3.5** | `482ffe1` | 自托管链接器 **`zld`** 诞生：确立 `.zexe` 可执行格式、死代码消除（DCE）与嵌入式符号表；落地 **硬件 W^X（写/执行互斥）**、用户态窗口事件队列与 IPC 通信。 |
| **ZeroOS 4.0** | `dd154db` | **`ZeroFS 2.0` 层次化 Inode 文件系统**：告别扁平文件区，建立 `/bin`、`/sys`、`/src`、`/home`、`/assets` 树形目录、块位图与直接/间接块索引，配套交互式 Shell。 |
| **ZeroOS 5.0** | `3cb2298` | **双核 SMP 纯用户态微内核 + 系统内自编译闭环**：Core 0 专注桌面合成与微内核调度，Core 1 抢占式调度用户态进程；将 `zsc3`/`zsasm2`/`zld` 装入 `/sys/*.tool`，实现 ZeroOS 内写代码→编译→链接→直接运行的完整自托管闭环。 |

---

### 纪元二：经典 UNIX 机制与网络互联（`ZeroOS 6.0` → `10.0`，2026-12-02 ~ 12-03）

在稳固微内核底座后，系统集中攻克了现代操作系统的经典内核教科书特性——动态内存管理、写时复制、管道与网络协议栈。

| 版本 | 提交 | 核心突破与里程碑意义 |
| :--- | :--- | :--- |
| **ZeroOS 6.0** | `c0159a5` | **`ZeroNet` 双虚拟机实网 UDP 互联**（Win32 Winsock2 桥接两台 ZS-32 互通聊天与传文件）+ 定点 3D 引擎（`w3d.app` 交互多面体 + `CYBERMAZE 3D` 全屏纹理光线投射 FPS）。 |
| **ZeroOS 7.0** | `e6fea60` | **动态物理页帧管理器（PMM）+ 硬件按需分页（Demand Paging）**：堆与栈不再预分配全部物理页，缺页时触发硬件 Fault 透明分配物理帧并通过 `ERET` 重试原指令；`ZLang 3.5` 支持 `#include`/`#define` 与窥孔优化。 |
| **ZeroOS 8.0** | `2c49b6a` | **硬件写时复制 `fork()`（Copy-on-Write）**：引入 PMM 引用计数（`pmm_refcnt`），父子进程零拷贝共享页表，写入时触发硬件保护异常分裂私有页；支持独占页快速升级与退出回收。 |
| **ZeroOS 9.0** | `b7c8ba4` | **UNIX `exec()` / `waitpid()` / 内核 `pipe()`**：Shell 正式支持真实内核管道 `|`（如 `grep` / `wc`）；推出原生 `ZeroScript` 交互式 REPL 与图形化文件管理器 `zfiles.app`。 |
| **ZeroOS 10.0** | `555583e` | **虚拟 TCP Server 网卡 + `ZeroHTTP` 原生 Web 服务器（`zhttpd.app`）**：宿主机浏览器可直接访问 ZeroOS 内运行的网页与 `/api/stats`、`/fs/*`；支持 8 个并发用户进程、统一开始菜单与窗口最小化。 |

---

### 纪元三：多媒体、远程桌面与硬件算力爆发（`ZeroOS 11.0` → `15.0`，2026-12-03）

这一阶段系统开始同时向“多媒体交互”与“硬件算力/画质”双重突破，诞生了浮点处理器与第一次大规模硬件升级。

| 版本 | 提交 | 核心突破与里程碑意义 |
| :--- | :--- | :--- |
| **ZeroOS 11.0** | `a48aa70` | **`ZeroSynth` 4 通道复音音频工作站**（硬件混音、实时示波器、`.zmod` 曲谱持久化，并为 3D/弹幕游戏配乐）+ `ZeroWeb 2.0` 远程进程拉起/编译/查杀。 |
| **ZeroOS 12.0** | `6ae72c5` | **`ZeroVNC` 交互式浏览器远程桌面**（远程点击 `/api/click`、键入 `/api/type`、实时 `/screen.bmp` 回传）+ **POSIX 零拷贝共享内存（`wshm.app`）** + 原生 **LZ77（`.zlz`）压缩与 CRC-16 校验**。 |
| **ZeroOS 13.0** | `41305ea` | **`ZS-32 v9.0` IEEE-754 硬件 FPU**：以 `Zfinx` 风格复用通用寄存器新增 8 条单精度浮点指令（`FADD`..`FLT`），打造实时 3D Phong 光线追踪器与 Mandelbrot 分形浏览器。 |
| **ZeroOS 14.0** | `50084cd` | **`ZLang 4.0` 深度优化器**（原生浮点字面量 + 4 行滑动窗口窥孔优化）与 `ZBench` 硬件/编译器基准跑分工具。 |
| **ZeroOS 15.0** | `0ae86c5` | **`ZS-32 v10.0` 第一次硬件大跃升**：分辨率由 320×200 跃升至 **640×400 Hi-Res**，新增硬件 2D Blitter DMA，内存扩容至 **16 MB（8 MB / 2,048 帧 PMM）**，磁盘扩容至 **4 MB ZeroFS**。 |

---

### 纪元四：现代桌面工作流与多核并发（`ZeroOS 16.0` → `19.0`，2026-12-03 ~ 12-04）

分辨率迈上 640×400 后，桌面从“展示型界面”升级为“可用工作站”，同步引入多线程、联网客户端与 4 核对称 SMP。

| 版本 | 提交 | 核心突破与里程碑意义 |
| :--- | :--- | :--- |
| **ZeroOS 16.0** | `559b4be` / `e1e2644` | 窗口化高清 **`ZIDE 4.0` 代码编辑器**、双虚拟工作区（`WS1`/`WS2`）、窗口最大化与拖拽缩放、全局剪贴板；随后以带步幅标记的 `SYS_WIN_BLIT` 彻底根除动态缩放画布错位问题。 |
| **ZeroOS 17.0** | `450ac61` | **出站 TCP Client 虚拟网卡** + **`ZeroBrowser` 网页浏览器** + `zget` 命令行下载器；内核新增 **用户态原生多线程（`os_thread_create`）与硬件互斥锁（Mutex）**。 |
| **ZeroOS 18.0** | `ffc0fdc` | **可定制持久化桌面**：支持 3 套配色主题与 3 种壁纸网格，配置写入 `/home/sys.cfg`、自启脚本写入 UNIX 风格 `/home/init.sh`，冷重启 100% 自动还原；新增图形化设置中心。 |
| **ZeroOS 19.0** | `00f9d4a` | **`ZS-32 v11.0` 四核对称 SMP + `ZLang 4.5` 寄存器分配器**：CPU 扩展至 4 核并发调度，实现 **3 核并行 FPU 3D 光追** 与 4 核 `PROCMON`；编译器引入 `R6..R10` 局部寄存器缓存并达成 SHA-256 不动点。 |

---

### 纪元五：动态链接、3D 管线与安全调试（`ZeroOS 20.0` → `22.0`，2026-12-04）

系统补齐了现代操作系统的最后三块“基础设施拼图”：零拷贝动态共享库、硬件级符号调试器与密码学权限安全体系。

| 版本 | 提交 | 核心突破与里程碑意义 |
| :--- | :--- | :--- |
| **ZeroOS 20.0** | `e60a54c` | **零拷贝共享库 `/lib/libzero.zso`**（只读页跨进程共享 + PLT 跳表）、**POSIX 信号（`Ctrl+C SIGINT` / `SIGKILL`）**、**`ZeroStore` 应用商店**（通过 TCP 拉取源码并在 OS 内实时编译安装运行）与 `ZeroBrowser 2.0`（内联 `.zspr` 图片与历史记录）。 |
| **ZeroOS 21.0** | `03664a0` | **多 `.zso` 动态加载器** + **`/lib/libgl.zso` 3D Z-Buffer 渲染库** + **3 核并行 `ZeroGL 3D`**（纹理 72 三角形地形与星舰）+ **`ZeroWM 2.0` 硬件 Alpha 合成桌面**（半透明磨砂栏、窗口阴影、`Alt+Tab` 切换器、系统托盘）。 |
| **ZeroOS 22.0** | `7ada9c2` | **`ZeroDBG` 硬件辅助符号调试器**（`SYS_PTRACE` 单步陷阱、硬件断点、跨页表内存窥探、崩溃后事后符号回溯）+ **`ZeroAuth` 多用户安全体系**（FIPS 180-4 SHA-256、内核强制执行 ZeroFS UNIX `rwx` 权限、磨砂锁屏登录）。 |

---

### 纪元六：原生数据、多核 AI 与高清美学纪元（`ZeroOS 23.0` → `25.0.0`，2026-12-04）

自 `23.0` 起，项目告别“给现有开源软件加 `z`/`Zero` 前缀”的命名习惯，确立独立原创命名体系（[ENGINEERING.md](ENGINEERING.md)），并相继攻克数据库、版本控制、多核神经网络与 720p 高清硬件/桌面换代。

| 版本 | 提交 | 核心突破与里程碑意义 |
| :--- | :--- | :--- |
| **ZeroOS 23.0** | `e7123e4` | 确立净室独立原创命名与工程规范；发布 **`STRATA`**（嵌入式关系型 SQL 引擎、`SDB1` 持久化格式、图形化 SQL Studio 与实时 HTTP `/api/sql` 接口）与 **`CHRONO`**（基于 SHA-256 + LZ77 内容寻址的版本控制系统，支持 `snap`/`diff`/`log`/`rewind` 时光倒流）。 |
| **ZeroOS 24.0** | `c46d472` | 发布 **`SYNAPSE`**（3 核并行 IEEE-754 FPU 神经网络引擎与 AI 实验室）：完全净室实现前向传播、反向传播、动量 SGD 与硬件 FPU `exp`/`tanh`/`ln`/`Softmax`，支持 `64-24-10` 手写数字识别（100% 准确率）与 `2-12-8-2` 双螺旋非线性决策边界（100% 准确率），以及 `SYN1` 权重文件持久化与 Shell CLI。 |
| **ZeroOS 25.0.0** | `d06539e` | **`ZS-32 v13.0` 硬件大换代 + `AURA` 1280×720 HD 桌面 + SemVer 制度**：原生 **1280×720×32bpp HD**、**8 核对称 SMP（Core 0..7）**、**64 MB RAM（32 MB / 8,192 帧 PMM）**、**16 MB / 512 Inode ZeroFS 2.0**、硬件水平渐变 DMA；补齐真大小写字库与 15 套 16×16 像素图标，重做智能侧边栏 Dock、四列分类应用启动器与全局悬停 Tooltip，彻底告别晦涩字母缩写；正式启用 `MAJOR.MINOR.PATCH` 语义化版本迭代。 |
| **ZeroOS 25.1.0** | `2126776` | **`AURA 1.1` HD 全家桶补完 + `VORTEX` 5 核流体物理沙盒**：新增 8×16 清晰高分标题字库、硬件鼠标滚轮（`MMIO_MOUSE_WHEEL`）与窗口 `[<]`/`[>]` 左右半屏分屏；将 `Code IDE`、`Files`、`Web Browser`、`ZeroGL 3D`、`Settings` 全部升级为高清全词布局；发布净室 **5 核并行 IEEE-754 FPU Navier-Stokes 流体与 48 弹性粒子物理实验室 `VORTEX`**（Kármán 涡街 + Dye/Velocity/Curl/Pressure 四视图 + 交互搅动与障碍物雕塑），开启 SemVer 首个小版本里程碑。 |
| **ZeroOS 26.0.0** | *(HEAD)* | **`ZS-32 v14.0 "HYPERION"` 激进硬件与执行引擎革命**：全面匹配现代多核宿主——升级至 **16 核真多线程对称 SMP（`Core 0..15`）**、**512 MB 物理内存（448 MB / 114,688 帧 PMM）**、**128 MB / 2,048 Inode ZeroFS 2.0 磁盘** 与 **16 通道无锁 `BLIT2D` 硬件 2D GPU 引擎**；从零编写 **x86-64 + SSE2 基本块动态 JIT（`vm/zs32_jit.h`）+ 每核 Direct Software TLB**；将 `VORTEX` 扩展至 **8 核并行**、`System Monitor` 升级至 **16 核监控**。实测 720p 桌面由 `201.45 ms/帧 (5 FPS)` 跃升至 **空载 `8.30 ms/帧 (120 FPS)` / 8 核流体满载 `17.61 ms/帧 (57 FPS)`（11.4×）**，流体单步提速 **25×（`~1,370 ms` → `~55 ms`）**，22 套 68 项全代际回归 100% 通过。 |

---

## 四、核心子系统跨代际演化对照

| 演化维度 | 起点（`ZeroOS 2.0`） | 中期里程碑（`ZeroOS 15.0`） | 高清化跃升（`ZeroOS 25.0.0`） | 当前旗舰（`ZeroOS 26.0.0 HYPERION`） |
| :--- | :--- | :--- | :--- | :--- |
| **CPU 核心与执行引擎** | 1 核解释器 | 2 核单线程轮询 | 8 核单线程轮询 | **16 核真多线程 SMP + x86-64/SSE2 JIT + Direct TLB** |
| **ISA 指令数** | 基础整型 RISC | 53 条（含 8 条 IEEE-754 FPU） | 53 条 + 硬件单步/断点调试 | **53 条（全 8 条 FPU 直译宿主 SSE2）** |
| **物理内存 / PMM** | 4 MB 静态映射 | 16 MB（8 MB / 2,048 帧 PMM） | 64 MB（32 MB / 8,192 帧 PMM） | **512 MB（448 MB / 114,688 帧 PMM）** |
| **显示与 2D 硬件加速** | 320×200×32bpp | 640×400 + 行级 Blitter DMA | 1280×720 HD + 渐变 DMA | **1280×720 HD + 16 通道无锁 `BLIT2D` 硬件 2D GPU** |
| **单窗口最大画布** | 固定小窗 | 256 KB | 768 KB 画布 + 1 MB FB | **768 KB 按需分页画布 + 2 MB 物理 FB（最多 12 窗）** |
| **持久化磁盘** | 扁平扇区 | 4 MB ZeroFS 2.0（128 Inodes） | 16 MB ZeroFS 2.0（512 Inodes） | **128 MB ZeroFS 2.0（2,048 Inodes + 稀疏持久化）** |
| **编译器能力** | `zsc2` 基础编译 | `ZLang 4.0`（浮点 + 4 行窥孔） | `ZLang 4.5`（不动点自举） | **`ZLang 4.5`（JIT 与解释器 SHA-256 位级一致）** |
| **桌面交互与性能** | 全大写紧凑缩写 | 640p 多窗口 + 侧栏缩写 | `AURA` 720p (~5 FPS 满载) | **`AURA 1.2` 720p（120 FPS 空载 / 57 FPS 8 核流体满载）** |
| **端到端回归测试** | 基础手工自检 | 10 套测试套件 | 20 套（62/62 PASS） | **22 套测试套件（`os6..os26`，68/68 PASS）** |

---

## 五、关键工程原则与演化复盘

回顾整个从零演化过程，有四条工程实践直接决定了 ZeroStack 能在高频迭代中保持零崩盘、可维护与高扩展性：

1. **零破坏向后兼容的硬件/内核契约**
   每一次大升级都不抛弃旧能力：例如 `ZS-32 v13.0` 通过 `MMIO_BOOT_DISP` 让交互式启动直入 1280×720 `AURA` 桌面，同时让历史 `--headless` 测试无缝运行在 640×400 兼容模式；窗口缩放重构引入带步幅标记的 `SYS_WIN_BLIT` 兼容新旧应用；新命名体系保留旧 `/bin/*.app` 别名路径。正因如此，**从 `ZeroOS 6.0` 到 `ZeroOS 25.0.0` 跨越 20 代的所有 62 项自动化测试至今仍能一次性全绿通过**。
2. **全代际回归 + 视觉截图复核双保险**
   操作系统 GUI 与并发调度中最隐蔽的 Bug 往往出现在跨代际交互处——例如升级 `AURA` 左侧 Dock 宽度后，全量回归瞬间捕获了 `verify_os12.ps1` 中旧 640×400 模式下 `SHM WR` 窗口 X 坐标偏移 6 像素的边界问题；而在每次 UI 改动后直接读取渲染 PNG 截图人工复核，及时清除了 UTF-8 破折号字模缺失、面板右边界贴边与留白不均等细节瑕疵。
3. **坚持净室第一性原理，拒绝黑盒依赖**
   从 41 条手写机器码、LZ77 滑窗编码、FIPS 180-4 SHA-256、IEEE-754 软数学逼近（`exp`/`tanh`/`ln`）到 3 核并行反向传播与关系型 SQL 引擎，每一行代码都完全掌控在自己的工具链与内存布局内。这种“全栈透明感”使得调试一个跨内核、MMU、编译器与用户态应用的问题时，永远没有不可穿透的黑盒。
4. **命名美学与语义化版本（SemVer）的成熟**
   早期为追求推进速度采用 `z*` / `Zero*` 命名与“每轮主版本号 +1”；进入 `23.0` 与 `25.0.0` 后，系统能力已达到自成体系的独立生态，因此确立 **`STRATA` / `CHRONO` / `SYNAPSE` / `AURA`** 独立命名体系与 **`MAJOR.MINOR.PATCH`** 语义化版本制度，为后续 `25.1.0`、`25.2.0` 的长线演进打下清晰的工程秩序。

---

## 六、孤立自举分支演进（`exp/isolated-bootstrap`，Release 1 → Release 60）

从 `ZeroOS 26.0.0`（`dba0dd1`）分叉出的 **`exp/isolated-bootstrap`** 分支验证了“**完全在 ZeroOS 镜像内自主自举开发**”的极限工程范式：所有内核、编译器、SDK 与应用均由隔离在 `build/zeroos_iso.img` 内的自举工具链独立编译与 A/B 晋升，宿主机仅审核 8 项硬件变更单（`HCR-001 ~ HCR-008`）并归档源码。

| 阶段 | Release 范围 | 核心里程碑 |
| :--- | :---: | :--- |
| **硬件加速与桌面跃升** | R1 ~ R18 | 8 项 HCR 落地（RTC、WinHTTP TLS、128-bit SIMD SSE2、8-Ch FM/DSP、GFX2 毛玻璃、GLYPH 视网膜字体、IMGDEC PNG/JPEG、GPU3D Z-Buffer），诞生 `PRISM`、`SYMPHONY`、`NEBULA`、`ORACLE`、`CHRONICLE`、`LEDGER`、`SPECTRUM`、`TITAN`、`KINETIC` 与 `AURA 4.5` |
| **四大软件生态支柱** | R19 ~ R22 | `ZSO 2.0` 多库 RO W^X 共享、`NEXUS` (`SYS_NEXUS=72`) IPC 总线、`ZLang 5.5` + `FOUNDRY` 增量 DAG 构建、`ATLAS 2.0` 依赖求解/SHA-256 锁与原子回滚 |
| **四大系统基础设施** | R23 ~ R26 | `AEGIS` (`SYS_AEGIS=73`) 能力沙箱、`BRIDGE` 统一内核 VFS（`/proc /tmp /dev`）、`CRONOS` 服务看门狗、`ZLang 6.0` + `LUMEN` 符号化火焰图 |
| **内核瘦身与分布式底座** | R27 ~ R31 | `HELIOS` 内核瘦身回收 `28.8 KB`、`VALENCE` Gas 沙箱字节码 VM、`STRATA 2.0` WAL+B-Tree SQL、`QUORUM` 加密 RPC + Raft-lite、`CANVAS` 声明式 FlexBox UI 2.0 |
| **模块化与彻底解耦治理** | R32 ~ R36 | `ZLang 7.0`（`module/import/ns::sym` 固定点自举）、移除 `k_sched.z` 全部 35 行硬编码应用表改用 `/etc/apps/*.desktop`、全量目录重构为 `apps/<name>/` + `apps/legacy/`、合并 `ATLAS AppHub` & `HELIOS System Map`、修复等比例窗口缩放 |
| **现代 OS 纵深能力爆发** | R37 ~ R50 | `AURA 5.0` 动态 `.desktop` 启动器与 8 向缩放、`SENTINEL` 内核 `/proc/trace`、`RELIC` 加密压缩 CoW 快照卷、`CORTEX` `4.34x` SIMD 本地 AI、`ZLang 8.0 / 9.0`（`defer` + `try` + `module std` Canary 堆与函数式管道）、`POLARIS` Shell 2.0、`MERIDIAN 2.0` API 网关、`PHOTON` 矢量物理动效、`ORION` 异步协程与 Work-Stealing、`HELIX` `153x` BM25 全文检索、`SOLARIS` 容错 MapReduce、`AEGIS 2.0` 可信启动 PCR 链与代码签名、`BOREALIS` 差分压缩 TSDB（**Release 50 里程碑**） |
| **云原生与全栈引擎闭环** | R51 ~ R60 | `ZLang 10.0` 优化器 2.0（`1.82x` / `-732B` 3 阶段固定点自举 + `static_assert`）、`CODEX IDE 2.0`（7 色语法高亮 + 静态诊断）、`VERITAS` 2000+ 模糊测试与 Delta Shrinking、`CONDUCTOR` 持久化菱形 DAG 断点续跑、`RUNE` 线性 Thompson NFA 正则与 UTF-8、`MIRAGE` 虚拟 L3 LPM 路由与状态防火墙、`AETHER` 3 分区流式消息中间件、`VULCAN` Cgroups v2 容器配额与 OOM 熔断、`LATTICE` 属性图数据库（Dijkstra + PageRank）、`TESSERA` 2D 卷积 Sobel 视觉管线（**Release 60 大里程碑！**） |

详细实现设计请参见 [docs/architecture/KERNEL_AND_SUBSYSTEMS.md](architecture/KERNEL_AND_SUBSYSTEMS.md)、[docs/architecture/ZLANG_DESIGN.md](architecture/ZLANG_DESIGN.md) 与 [docs/architecture/APPS_AND_RUNTIMES_DESIGN.md](architecture/APPS_AND_RUNTIMES_DESIGN.md)；面向 OS 用户的操作与接口手册位于虚拟机镜像内 `/docs/`。

---

*本文档随 ZeroStack 主干演进持续更新。关于完整架构细则与规范，请参见 [README.md](../README.md)、[ENGINEERING.md](ENGINEERING.md) 与 [ISA_SPEC.md](ISA_SPEC.md)。*


---

## Release 68 – Release 100 里程碑总览（ZeroOS 26.0 HYPERION）

| 阶段 | 里程碑 | 核心交付 |
| :--- | :--- | :--- |
| **输入修复与语言底座** | Release 68–69, 77, 81 | 修复 20 款应用 `os_win_poll` 轮询与点击位掩码；自举演进至 **`ZLang 13.0`**（`p->field`、`sizeof`、10 项复合赋值、`.zsym` v2 哈希、Peephole 3.0 窥孔优化器、16 层嵌套 `#define/#ifdef` 预处理器与精准行号诊断，3-Stage 逐字节不动点收敛 `101,211 B`） |
| **内核与桌面基础设施** | Release 71, 73, 78, 82, 84, 90 | **`AURA 5.3`**（`248,302 B / 512 KB` = `47.36%`）：全局 `/dev/clip`、硬件滚轮与强类型 `UiEvent` SDK、窗口焦点自愈与 Spotlight 2.0、真实 `512 KB` 物理上限正式化、`SIGSTOP`/`SIGCONT` 进程挂起恢复、`/etc/aura.cfg` 4 主题持久化与 `SNAP` 原生 24-bit BMP 截屏 + `Alt+Arrow` 窗口平铺 |
| **自举开发闭环** | Release 70, 72, 74, 76, 79, 80 | **`CODEX IDE 3.5`**（编辑 + 保存 + 机内 `SYS_BUILD` 真编译 + 原生 `RUN` 输出控制台）、**`POLARIS Shell 3.5`**（历史、Tab 补全、`cd/pwd`、`build`/`exec` 管道闭环）、**`Files 2.0`**（新建/安全删除/关联打开）、**24/24 应用 100% 统一 `UiEvent` + `/dev/clip`** |
| **旗舰交互工作台全面 2.0/3.0 化** | Release 82–98 | `System Monitor 2.0`、`Settings 2.0`、`TITAN 3D 2.0`、`MERIDIAN 3.0`、`SYMPHONY 2.0`、`ORACLE AI 2.0`、`STRATA 3.0`、`KINETIC 2.0`、`VALENCE 2.0`、`CANVAS 2.0`、`CORTEX 2.0`、`LUMEN 2.0`、`QUORUM 2.0`、`PRISM 2.0`（默认 4/4 窗口全交互旗舰化）、`AEGIS 3.0`、`RELIC 2.0` |
| **Release 100 全栈验证** | Release 100 | 新增 `/home/zverify_all.rom` 8 项全栈自动化验证套件（**`8/8 PASS`**），机内 `/docs/README.md` 与宿主机架构文档同步定版，720p 默认 4 窗旗舰实机 **`F: 0`** 零异常验收通过 |

| **结构精炼与应用收拢** | Release 101 | **24 → 19 全旗舰应用收拢**（`sentinel/bridge/cronos/helios` 无损并入 `LUMEN 2.0` 3 标签、`atlas` 无损并入 `Settings 2.0` 2 标签，`/home/zverify_all.rom` `8/8 PASS`）；宿主机 `apps/`、`sdk/`、`kernel/`、`tests/isolated/` 全量分层归档至 `legacy/`，同步升级 `tools/sync_from_iso.ps1` |

| **OS 底座与工具链大合集** | Release 106 | **`ZLang 14.5`**（全局/局部结构体初始化列表 `{...}`、`__ZLANG__=145`、3-Stage 固定点 `107,285 B`）+ `std_core` 公共算法（`fnv1a`/`sort_i32`/`str_find_ci`）+ **`AURA 5.5`**（`260,258 B` `49.64%` `[A/B PASS]`、`Alt+1/2` 与右键跨工作区迁移窗口 + 可选 PIN 增强锁屏）+ **`POLARIS Shell 4.0`**（`free`/`theme`/`open`/`verify` + 分号命令链） |
| **全新生态：原生浏览器** | Release 107 | **`VORTEX Browser`**（`/bin/vortex.app` `55,265 B`，全旗舰矩阵迈入 **20/20**）：支持 `http://`（内置 HTML 门户 + `HCR-002` TCP 联网与离线降级）、`docs://` 与 `file://`、轻量 HTML/Markdown 渲染与可点击超链接跳转、16 级前进/后退历史、持久化书签栏 `/home/bookmarks.cfg`，`zverify_all.rom` `8/8 PASS` |

| **全新生态：办公电子表格** | Release 108 | **`LEDGER Sheet`**（`/bin/ledger.app` `33,658 B`，全旗舰矩阵 **21/21**）：`A..F × 1..10` 可点击编辑网格 + `fx>` 公式栏 + 3 遍依赖重算引擎（`=SUM`/`=AVG`/`=MIN`/`=MAX` 及四则表达式），无缝 `IMPORT` `STRATA 3.0` `/home/export.csv` 与 `EXPORT` `/home/sheet_out.csv` |
| **全新生态：街机游戏厅** | Release 109 | **`ARCADE Hall`**（`/bin/arcade.app` `33,755 B`，全旗舰矩阵 **22/22**）：3 合 1 完整可玩经典街机（俄罗斯方块 `10×18` + 霓虹贪吃蛇 `20×14` + 打砖块 `5×8` 砖墙）、`HCR-004` 8-bit 音效与持久化高分榜 `/home/scores.cfg`，`zverify_all.rom` `8/8 PASS` |

| **高杠杆底座大扫除** | Release 110 | **`zfsck`**（`/home/zfsck.rom` 自动克隆解绑重复 inode + 位图修复 + `fs.z` 防重入拦截）+ **`ZLang 15.0`**（真 8-bit `byte[i]` 读写、块级中置 `var`、局部 `&struct`、模块内前向调用、64B 符号、`#include`、3-Stage 固定点 `112,516 B`）+ **`AURA 5.6`**（`260,570 B` `[A/B PASS]`、`SYS_GLYPH` 256B 缓冲）+ 统一运行库 **`sdk/app_rt.z`** + `LEDGER` 70+ 多色单元格实战升级 |

| **自托管工程工作站 2.0** | Release 111 | 内核 `/proc/last_fault` 结构化崩溃诊断 + `SYS_BUILD` 原地 `#include "path"` 展开（`262,144 B` `50.00%` `[A/B PASS]`）+ 声明式构建器 `zbuild` + 批量回归 `ztest2`（`7/7 PASS`）+ `POLARIS Shell 4.5`（`fsck`/`zbuild`/`faults`）+ `CODEX IDE 5.0` 多文件 `#include` 实时编译运行（`RUN> ZLang 15.0 Multi-File OK: mag2=100 sum=42`） |

| **可编程 Web App 平台** | Release 112 | 共享 24-bit 图像解码 SDK **`sdk/img_codec.z`** + 嵌入式 `VALENCE` 页面脚本引擎 **`mod_script.z`**（`MAX_GAS=256` 死循环安全熔断 + DOM 桥接指令）+ **`VORTEX 2.0`**（`/bin/vortex.app` `109,709 B`：内联真彩 `<img src="/home/prism.bmp">` + 交互式 `<input>`/`<button>` 表单 + `http://zeroos.local/webapp` 实时 DOM 输出 `VALENCE: 5! = 120 | Gas: 79/256`，`4/4 E2E PASS`） |

| **真·机内 2MB 管道自举圣杯** | Release 113 | 内核开辟高位 `2 MB` 编译管道 `BUILD_PIPE_A/B`（`0x03A00000`/`0x03C00000`，`2048 KB` = 旧上限 8×）+ `/proc/buildinfo` + 根治大源码自编译 AP 栈冲突（`zsc3`/`zsasm2` 缓冲迁至 `0x00800000..0x00C00000`）；`POLARIS Shell 5.0` `selfhost` 实机在运行中桌面内直接编译 `zsc3.z`（`116,909 B` → **`298,009 B` 汇编突破原 256 KB 上限** → **`112,516 B` 与 `/sys/zsc3.rom` 逐字节大小一致**，`IN-OS SELF-HOST VERIFIED!`） |

| **全新生态：双栏 Markdown 笔记** | Release 114 | **`CHRONICLE Notes`**（`/bin/chronicle.app` `34,010 B`，全旗舰矩阵 **23/23**）：双栏实时 Markdown 编辑与富文本渲染（H1–H3、勾选清单、引用、代码块）、多笔记 `/home/note_*.md` 持久化及一键 `PUBLISH` 导出 `/home/pub.html` 直通 `VORTEX 2.0` |

| **全新生态：科学计算与绘图仪** | Release 115 | **`SIGMA Math`**（`/bin/sigma.app` `82,385 B`，全旗舰矩阵 **24/24**）：递归下降科学/位运算表达式求值器 + 实时 `DEC/HEX/BIN` 转换 + 软键盘 + 实时 2D 四曲线函数绘图仪（滚轮缩放 + 十字准星 `(x,y)` + 导出 24-bit `/home/plot.bmp`） |

| **个人效率与 3D 轨道引擎套装** | Release 116 | **`PULSE Focus`**（`/bin/pulse.app` `24,999 B`，全旗舰矩阵 **25/25**）：持久化 `/home/todos.cfg` 待办清单 + 25:00/05:00 番茄专注钟（`HCR-004` 提示音）+ `HCR-001` 硬件 RTC 月历；**`TITAN 3D 3.0`**（`/bin/titan.app` `44,655 B`）：新增多物体动态公转 **`ORBITAL`** 场景（240 tris 行星+行星环+卫星 `HCR-008` 硬件 Z-Buffer 遮挡）+ **`WIRE+SOLID`** 混合着色 + 实时 FPS，`zverify_all` `8/8 PASS` |
| **HYPERION 全内核自编译圣杯** | Release 117 | **`zsasm2 2.0`**（64 B 符号表，`13,949 B`）+ **`ZLang 16.0`**（原生 `float` 中缀运算/比较下沉硬件 FPU、`for (var i = 0; ...)` 循环作用域、全局/局部二维数组 `a[r][c]`、`__ZLANG__=160`，3-Stage 逐字节固定点 `115,333 B`）+ **`POLARIS Shell 5.0` `selfhost kernel`**：运行中 ZeroOS 通过 `2 MB` 管道完整自编译全部内核（`253,479 B` 源码 → `668,528 B` 汇编 → `/var/zeroos_selfhost.rom` `263,918 B` 逐字节匹配活跃内核，`test_r117` `4/4 PASS`，`zverify_all` `8/8 PASS`） |
| **LOOM UI 声明式框架与 AURA 5.7** | Release 118 | **`LOOM UI`**（`/src/sdk/ui_kit.z` `4,812 B`，单行声明式 Row/Col 自动排版、命中/悬停/边框与 96 槽延迟 Retina 矢量文字队列，自适应 8 向缩放）+ **`AURA 5.7`**（`267,049 B / 512 KB` = `50.94%` `[A/B PASS]`：新增 `Alt+Tab` 毛玻璃可视化窗口切换浮层与拖拽贴边半透明预览）+ **`Files 3.0`**（`/bin/zfiles.app` `77,070 B`，基于 `LOOM UI` 重构响应式双栏、`NEW`/`REN`/`SEL`+`DEL` 批量删除及右侧 24-bit BMP 缩略图/源码内联预览，`test_r118` `3/3 PASS`，`zverify_all` `8/8 PASS`） |
| **自动化节点流与原生反汇编台** | Release 119 | **`ORCHESTRA Flow`**（`/bin/orchestra.app` `31,984 B`，全旗舰矩阵 **26/26**）：基于 `ZLang 16.0` + `LOOM UI` 的 5 节点可视化 DAG 画布 + 硬件 FPU 三次 Bézier 连线、3 套预设工作流、`NODE INSPECTOR`/`MUTE NODE`、真实 `NEXUS` IPC / `HCR-004` 提示音执行与 `/home/workflow.cfg` 持久化；**`VALENCE 3.0`**（`/bin/valence.app` `41,585 B`）：新增真实 ZS-32 原生 32-bit 机器码反汇编器并直连 `/proc/last_fault` 崩溃 `EPC` 高亮定位，`test_r119` `3/3 PASS`，`zverify_all` `8/8 PASS` |
| **像素动画工作室与多段编曲 DAW** | Release 120 | **`SPECTRA Studio`**（`/bin/spectra.app` `46,598 B`，全旗舰矩阵 **27/27**）：基于 `ZLang 16.0` 二维数组 + `LOOM UI` 的 8 帧 16×16 像素动画编辑器，支持洋葱皮残影（`ONION`）、BFS 油漆桶、12 色盘、4× 实时播放预览、8 帧缩略图胶片条，真实导出 24-bit `/home/sprite_sheet.bmp`（`6,198 B`）与 `/home/sprite.zspr`（`2,092 B`）；**`SYMPHONY 3.0`**（`/bin/symphony.app` `68,248 B`）：新增 `PAT A/B/C/D` 4 乐段串联编曲（`SONG A-D`）、实时 CRT 波形示波器及标准 8 kHz 16-bit PCM RIFF `/home/mix.wav`（`32,044 B`）导出，`test_r120` `2/2 PASS`，`zverify_all` `8/8 PASS` |
| **HYPERION 工具链 2.0 与 LOOM UI 2.0** | Release 121 | **`zld 2.0`**（64 B 外部符号表 + 2048 单元上限 + `1 MB` 高内存源缓冲，`21,533 B`）+ **`ZLang 17.0`**（`__ZLANG__=170`、模块内二维数组、`switch` 范围分支 `case LO .. HI:`、`mod::sym` 64 B 全链路对齐，3-Stage 逐字节固定点 `115,779 B` + `selfhost kernel` 验真）+ **`LOOM UI 2.0`**（`/src/sdk/ui_kit.z` `8,718 B`：80 B Retina 字形队列 + `tabs`/`slider`/`progress`/`textbox` 声明式复合控件）+ **`sdk/fmt.z`** 统一格式化库，`test_r121` `5/5 PASS`，`zverify_all` `8/8 PASS` |
| **UI 与逻辑解耦重构 Wave 1** | Release 122 | 集中现代化 **6 大旗舰应用**至 `ZLang 17.0` + `LOOM UI 2.0` + `sdk/fmt.z`，UI 层总样板代码削减 **`-49.7%`（`-973 行`）**：第一梯队 3 款单文件强耦合应用全部拆出独立业务模块（`procmon/mod_proc.z` `310→158L`、`settings/mod_cfg.z` `297→145L`、`cortex/mod_ai.z` `272→115L`），第二梯队 3 款重交互大面板全面迁移 `LOOM UI 2.0` 复合控件（`strata2` `337→189L`、`lumen/mod_obs.z` `411→188L`、`vortex` `332→200L`），`test_r122` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **UI 与逻辑解耦重构 Wave 2** | Release 123 | 集中迁完剩余 **6 款第二梯队重交互大面板**至 `ZLang 17.0` + `LOOM UI 2.0` + `sdk/fmt.z`，UI 层再削减 **`-45.7%`（`-917 行`）**：`ide`（`392→261L`）、`meridian`（`382→202L`）、`sigma`（`339→172L`）、`canvas`（`300→145L`）、`aegis`（`299→165L`）、`quorum`（`295→145L`），全舰队进度推进至 **17/27**，`test_r123` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **UI 与逻辑解耦 Wave 3（27/27 100% 统一）** | Release 124 | 收官迁移最后 **10 款应用**（`prism` `182→112L`、`shell` `260→166L`、`pulse` `262→136L`、`relic` `280→102L`、`titan` `258→191L`、`arcade` `282→166L`、`chronicle/mod_md2.z` `225→102L`、`ledger/mod_sheet2.z` `250→120L`、`oracle/mod_rag2.z` `227→92L`、`kinetic/mod_maze2.z` `230→112L`，再削减 `-43.9% / -1,077 行`），全舰队 **27/27 = 100%** 全面统一至 **`ZLang 17.0` + `LOOM UI 2.0` + `sdk/fmt.z` + 严格 `mod_*.z`/`main.z` 解耦架构**（三波共削减 `-2,958 行 / -46.1%` UI 样板），`test_r124` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **AURA 5.8 工作站桌面与 Files 3.5** | Release 125 | **`AURA 5.8`**（`268,387 B / 512 KB` = `51.19%` `[A/B PASS]`）：新增 **4 象限四角磁吸分屏**（`SNAP TL/TR/BL/BR`）、顶栏一键 **`TILE`** 自动网格平铺及 **16 核 CPU + PMM RAM 实时迷你仪表**；**`Files 3.5`**（`/bin/zfiles.app` `77,257 B`，`LOOM UI 2.0` + `sdk/fmt.z` + `sdk/img_codec2.z`）：支持 `.wav`（RIFF 头解析 + 实时波形图）/ `.zspr` / `.bmp` 全格式预览与 8 类扩展名智能 `OPEN` 路由，`test_r125` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **原生媒体中心与 2D 游戏工作室** | Release 126 | **`SONIC Media Hub`**（`/bin/sonic.app` `79,619 B`，第 28 旗舰）：基于 `ZLang 17.0` + `LOOM UI 2.0` + `sdk/img_codec2.z` 的 3 合 1 原生媒体中心（RIFF PCM `.wav` 64 柱波形播放与 `HCR-004` 音频输出 / 24-bit `.bmp` 图库 / 8 帧 `.zspr` 精灵动画播放）；**`SPARK 2D Studio`**（`/bin/spark.app` `42,821 B`，全旗舰矩阵 **29/29**）：直接加载 `SPECTRA` `/home/hero.zspr` 动画飞船作为主角的 16×10 瓦片关卡编辑器与可玩试玩引擎（碰撞/金币/陷阱/传送门通关 + `/home/level1.map` 持久化），`test_r126` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **加密消息中心与可视化 VCS 工作台** | Release 127 | **`SIGNAL Messaging`**（`/bin/signal.app` `35,466 B`，第 30 旗舰）：3 频道工作区（`#general`/`#ops`/`#alerts`）、内存流密码端到端加密（`E2EE ON`/`HEX` 实时切换）、`NEXUS` IPC 告警聚合、`/home/chat.log` 持久化与 `TO IDE` 代码段直传；**`ANVIL VCS & CI`**（`/bin/anvil.app` `44,814 B`，全旗舰矩阵 **31/31**，100% 统一 `ZLang 17.0 + LOOM UI 2.0 + sdk/fmt.z`）：FNV-1a 哈希与红绿行级 `+`/`-` Diff、快照提交与基线回滚（`/home/anvil.idx`）、`RUN ZBUILD` 实时构建 CI 看板，`test_r127` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **HYPERION CORE 3.0 地基大升级** | Release 128 | **真盘 `ZFSCK 2.0`**（内核启动 `k_fsck_boot_repair()` 自动扫描多块目录并无损克隆解绑全盘历史别名 inode，`/home/zfsck.rom` 39 文件多块目录压测 `Aliases=0 BmDrift=0 PASS`）+ **`ZLang 18.0`**（原生 `enum`、`typedef`、`__LINE__`/`__FILE__`、`__ZLANG__=180`，3-Stage 逐字节固定点 `118,343 B`，内核 `283,240 B` `[A/B PASS]` + `selfhost kernel` 验真）+ **`LOOM UI 3.0`**（`/src/sdk/ui_kit.z` `10,883 B`：`begin_dirty` 脏帧节流、`scroll_list` 滚轮列表与 `modal` 模态弹窗），`test_r128` `5/5 PASS`，`zverify_all` `8/8 PASS` |
| **AURA 6.0 真 16 核多线程与 VECTOR** | Release 129 | **`AURA 6.0 HYPERION`**（`286,215 B / 512 KB` = `54.59%` `[A/B PASS]`）：内核实现真·共享页表（Shared PTBR）Ring3 SMP 多线程运行时（`SYS_THREAD_SPAWN`/`JOIN` + 独立每线程用户栈，单应用并发调度至 Core 1..15，`F: 0`）；**`VECTOR 16C Lab`**（`/bin/vector.app` `92,641 B`，全旗舰矩阵 **32/32**，100% 统一 `ZLang 18.0 + LOOM UI 3.0 + sdk/fmt.z`）：`256×180` 霓虹 Mandelbrot 分片并行渲染（`1C 80ms → 4C 32ms → 12C` 实时对比）、12 核吞吐热力图、并行 Monte-Carlo π（`3.138`）与 24×24 MatMul，`test_r129` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **日历日程中心与矢量 A* 导航仪** | Release 130 | **`TEMPO Calendar`**（`/bin/tempo.app` `39,302 B`，第 33 旗舰）：基于 `HCR-001` RTC 与 Sakamoto 精确星期算法的交互月历网格、`/home/calendar.cfg` 持久化日程、与 `PULSE` `/home/todos.cfg` 实时同步及 `NEXUS` 提醒；**`COMPASS Vector Map`**（`/bin/compass.app` `34,183 B`，全旗舰矩阵 **34/34**）：20 地标 / 32 道路 2D 矢量城市地图引擎 + 真·A\* 最短路径寻路（`DIST: 4200 m / 7 HOPS` 青金高亮路线、缩放、起终点切换与 `/dev/clip` 路书导出），`test_r130` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **密码库 TOTP 与本地 HTTP 微服务台** | Release 131 | **`KEYSTONE Vault`**（`/bin/keystone.app` `41,060 B`，第 35 旗舰）：流密码本地加密保险箱（`/home/vault.kst`）、16 位强随机密码生成器、`REVEAL/HIDE` 及纯 ZLang FIPS 180-4 SHA-256 + **RFC 6238 6 位动态 TOTP 口令**（结合 `HCR-001` RTC 30 秒倒计时实时刷新）；**`RELAY Microservice`**（`/bin/relay.app` `34,654 B`，全旗舰矩阵 **36/36**，100% 统一 `ZLang 18.0 + LOOM UI 3.0 + sdk/fmt.z`）：`:8080` 4 路 ZeroFS 静态/JSON 路由挂载、实时彩色访问日志流与内建 HTTP/1.1 管线 QPS/延迟压测台，`test_r131` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **AURA 6.5 ATOMIC 与 ZLang 19.0** | Release 132 | **`ZLang 19.0`**（`__ZLANG__=190`，3-Stage 逐字节固定点 **`119,403 B`**）：根治循环体内局部声明与 `break`/`continue` 栈帧泄漏（5,000 次深循环零栈漂移）、支持幂等 `typedef` 与 `#pragma once`；**`AURA 6.5 ATOMIC`**（`290,927 B / 512 KB` = `55.49%` `[A/B PASS]`）：新增 **`win_glyph_busy[12]` 双缓冲原子零闪烁字形提交**（协同 `LOOM UI 3.0` 彻底消灭半帧缺字闪烁）+ **`HORIZON 3.0`** 48 应用启动器（5 大分类胶囊 `ALL/DEV/MEDIA/NET/LIFE` + 实时搜索框 + `Page 1/3` 分页），`test_r132` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **16 核通用线程池与 PRISM/KINETIC 3.0** | Release 133 | **`/src/sdk/mp_pool.z`**（`2,518 B`，基于 `ZLang 19.0` 的通用 16 核 SMP 线程池 SDK，`mp::run(workers, total_items)` 自动分片调度至 Core 1..15）；原地升级桌面常驻 **`PRISM 3.0`**（`/bin/prism.app` `81,511 B`：12 核分片并行实时光追，`1C Base 64 ms → 12C 16 ms` 实测 **4.0× 加速**）与 **`KINETIC 3.0`**（`/bin/kinetic.app` `44,930 B`：104 列高精度 8 核并行 3D 光线投射迷宫，`1 ms/帧`），零新增图标，`test_r133` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **财务预算中心与无损压缩 Hex 工坊** | Release 134 | **`MERCHANT Finance`**（`/bin/merchant.app` `34,113 B`，第 37 旗舰）：4 大财务 KPI 卡片、分类预算进度条（超 90% 红警）、`/home/finance.csv` 账本持久化（无缝互通 `LEDGER Sheet`）及收支录入；**`ARCHIVE & Hex`**（`/bin/archive.app` `62,679 B`，全旗舰矩阵 **38/38**）：真 PackBits-RLE 无损 `.zpak` 多文件打包与 FNV-1a `[OK]` 校验（`/home/hero.zspr` 压至 `36%`）+ 交互式 Hex/ASCII 二进制与魔数搜索浏览器，`test_r134` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **网络雷达与 2D 物理化学沙盒（40/40 里程碑）** | Release 135 | **`BEACON Net Radar`**（`/bin/beacon.app` `28,000 B`，第 39 旗舰）：6 服务实时 TCP 端口雷达（`RELAY :8080` 等）、32 采样延迟抖动波形图与 `HCR-002` DNS/路由诊断；**`ALCHEMIST Sandbox`**（`/bin/alchemist.app` `57,012 B`，**40/40 全旗舰矩阵大里程碑**，100% 统一 `ZLang 19.0 + LOOM UI 3.0 + sdk/fmt.z`）：基于 `mp_pool.z` 8 核并行渲染的 `136×76` 实时 2D 落沙/流体/化学反应物理沙盒（Sand/Water/Fire/Acid/Stone/Wood + Steam 蒸发与酸液腐蚀，2,500+ 活跃粒子 `16 ms/帧`），`test_r135` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **AURA 6.6 物理双缓冲零闪烁翻页** | Release 136 | **彻底根治窗口 UI 刷新整窗闪烁 Bug**（`292,359 B / 512 KB` = `55.76%` `[A/B PASS]`）：零额外 RAM 开销复用每窗 `2 MB` 显存槽（`1 MB` Front 供 Core 0 只读合成 + `1 MB` Back 供 `SYS_WIN_BLIT` 与全部 `SYS_GLYPH` 离屏绘制，`SYS_GLYPH(-1, 0)` 单指令原子翻转 `wins[slot].fb`）；批量重编 38/40 旗舰应用（含 4/4 默认桌面窗）接入 `LOOM UI 3.0` 原子帧协议，`test_r136` `4/4 PASS`，连续多帧 720p 实拍 **0 空白按钮 / 0 闪烁** |
| **ZLang 20.0 大里程碑与 mp_pool 2.0** | Release 137 | **`ZLang 20.0`**（`__ZLANG__=200`，3-Stage 逐字节固定点 **`122,753 B`**）：原生支持**函数指针间接调用 `JALR`**（局部/全局/形参 `cb(a, b)`、分派表 `tbl[i](a, b)`、结构体字段 `box.cb(a, b)` / `obj->cb(a, b)`）、模块内 `&fn` / `&mod::fn` 自动修饰及 **Peephole 4.0** 优化（内核再减 `-28 B` 至 `292,331 B` `[A/B PASS]` + `selfhost kernel` 逐字节匹配）；**`mp_pool 2.0`**（`/src/sdk/mp_pool.z` `3,179 B`：回调式 `mp::parallel_for(w, n, &cb)` + 无锁归约 `reduce_sum()`）并补齐 `zfiles`/`meridian` 达成 **40/40 = 100%** 全量原子双缓冲，`test_r137` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **数字电路仿真与多核星系引力模拟** | Release 138 | **`CADENCE Logic Lab`**（`/bin/cadence.app` `37,692 B`，第 41 旗舰）：基于 **`ZLang 20.0` `JALR` 函数指针门电路分派表**的数字逻辑仿真器（`FULL ADDER` / `HALF ADDER` / `4-BIT SYNC COUNTER`、霓虹高低电平导线、发光 LED 与实时真值表高亮）；**`VOYAGER N-Body`**（`/bin/voyager.app` `55,763 B`，全旗舰矩阵 **42/42**，100% 统一 `ZLang 20.0 + LOOM UI 3.0 + sdk/fmt.z`）：基于 **`mp_pool 2.0` `mp::parallel_for(8, n, &step_forces)`** 的 8 核并行 N-Body 万有引力星系模拟器（`GALAXY RING 36B` / `BINARY STARS` / `SOLAR SYSTEM` 发光尾迹 + 点击发射自定义彗星，`1 ms/步`），`test_r138` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **ZLang 21.0 与 LOOM UI 4.0 底座升级** | Release 139 | **`ZLang 21.0`**（`__ZLANG__=210`，3-Stage 逐字节固定点 **`125,814 B`**）：支持函数内局部 `const`、原生结构体值拷贝（`a = b;` / `struct T c = a;`）与编译期常量折叠；**`sdk/fmt.z`** 新增 **`fmt::sprintf`**（`%d/%x/%s/%c/%%`）；**`LOOM UI 4.0`**（`/src/sdk/ui_kit.z` `13,836 B`）新增 **`loom::toggle`** 胶囊开关、**`loom::file_picker`** 文件选择器与增强滑块，首批落地 **`Settings 3.0`** 与 **`CANVAS 3.0`**，`test_r139` `5/5 PASS`，`zverify_all` `8/8 PASS` |
| **AURA 7.0 桌面视觉与交互大换代** | Release 140 | **`AURA 7.0 HYPERION`**（`303,471 B / 512 KB` = `57.88%` `[A/B PASS]` + `selfhost kernel` 逐字节精确匹配）：新增 **4 模实时动态壁纸引擎**（`Static` / `Cyber Grid` / `Starfield Warp` / `Aurora Wave`，持久化 `/etc/aura.cfg`）、顶栏 **`[CTRL]` 毛玻璃控制中心**（音量/动态壁纸/4 主题/快捷布局一键切换）、**`HORIZON 3.5`**（42/42 全量精准分类计数 + `* PINNED` 6 枚收藏置顶胶囊）与 3 层柔和窗口投影，零新增图标，`test_r140` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **AURA 7.1 与三大算力旗舰重装** | Release 141 | **`AURA 7.1 HYPERION`**（`305,395 B / 512 KB` = `58.25%` `[A/B PASS]`）：扩容 `hor_scan_desktops()` 至 128 原始项 / 64 可见项，使 `HORIZON 3.5` 真正动态显示 **`Total: 42 .desktop Apps`**，并优化顶栏窗口标签与 `[CTRL]` 间距；零新增图标重装升级三大老旗舰至 `mp_pool 2.0` + `LOOM UI 4.0`：**`CORTEX 3.0`**（6 类 8 核并行 MLP 训练 + 学习率滑块 + `/home/model.nn`）、**`TITAN 3D 4.0`**（8 核并行顶点光照 `363 FPS` + 滑块/开关）、**`PRISM 3.5`**（`mp_pool 2.0` 回调光追 + `Soft Shadow` 开关），`test_r141` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **ZLang 22.0 与 SCOPE 符号源码调试器** | Release 142 | **`ZLang 22.0`**（`__ZLANG__=220`，3-Stage 逐字节固定点 **`133,946 B`**）：支持**函数默认参数（`func f(a, b = 10)`）**与 **`__FUNC__`** 内置宏；**`SCOPE Debugger`**（`/bin/scope.app` `46,389 B`，全旗舰矩阵 **43/43**）：解析 `;@ZSYM2` 与 `/proc/last_fault`，提供**源码行号 + ZS-32 真实反汇编双栏对照**、红点断点单步、寄存器/栈帧监视与十六进制机器码转储，联动 **`CODEX IDE 5.5`** 一键 `DEBUG` 跳转，`test_r142` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **16 核人工生命与实时数学着色器（45/45）** | Release 143 | **`BIOME Artificial Life`**（`/bin/biome.app` `61,394 B`，第 44 旗舰）：`mp_pool 2.0` 8 核并行 Conway 生命游戏 / 捕食者-猎物生态 / 4 群落 Langton 蚂蚁（年龄渐变色、鼠标播撒、双色种群图与 `LOOM UI 4.0` 滑块）；**`KALEIDO Shader`**（`/bin/kaleido.app` `81,185 B`，全旗舰矩阵 **45/45**，100% 统一 `ZLang 22.0 + LOOM UI 4.0 + sdk/fmt.z`）：`mp_pool 2.0` 12 核实时程序化着色器工坊（`PLASMA` / `JULIA` / `SDF` / `VORONOI`，`1 ms/帧` + Uniform 滑块 + 24-bit `/home/kaleido.bmp` 导出），`test_r143` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **FPGA 上板前期准备（FPGA-READY）** | Release 144 | 宿主机 **`vm/zsvm.c`** 新增 **`--fpga-mode`**（禁用 HCR-005/006/007/008 宿主机协处理器模拟裸机 FPGA）与 **`--trace-file` / `--trace-max`**（确定性 Verilator 逐指令黄金轨迹导出）；内核 **`AURA 7.1`**（`306,655 B` `[A/B PASS]`）新增 `k_sw_glyph_draw()` 纯软件 `font8x8` 点阵回退与大时钟 4× 缩放，45 款 `LOOM UI` 应用在纯裸机 `--fpga-mode` 下 100% 清晰零闪烁启动（`F: 0`），沉淀 [docs/FPGA_PREP.md](FPGA_PREP.md) |
| **ZLang 23.0、mathf 与 AURA 7.5** | Release 145 | **`ZLang 23.0`**（`__ZLANG__=230`，3-Stage 逐字节固定点 **`136,076 B`**）：支持简洁范围循环 **`for (var i : A..B)`**、硬件无符号除模 **`udiv`/`umod`** 与 Peephole 5.0；新增 **`/src/sdk/mathf.z`**（360° Q10 三角函数、`isqrt`/`dist2d` 与非对齐安全小端读写 `r16le/r32le/w16le/w32le`）；**`AURA 7.5 HYPERION`**（`308,075 B` `[A/B PASS]` + `selfhost kernel` 逐字节精确匹配）：根治 ZeroFS 已删槽位复用失败 + `HORIZON 3.5` 分类胶囊全动态实时计数（`ALL 45 / DEV 11 / MEDIA 13 / NET 10 / LIFE 11`），`test_r145` `5/5 PASS`，`zverify_all` `8/8 PASS` |
| **日常三巨头现代化（LOOM UI 4.0）** | Release 146 | 零新增图标全面升级三大高频日常应用至 `ZLang 23.0` + `LOOM UI 4.0` + `sdk/mathf.z` + `fmt::sprintf`：**`CODEX IDE 6.0`**（`/bin/zide.app` `71,578 B`：`loom::file_picker` + 实时 `OUTLINE` 函数大纲跳转 + `DEBUG` 联动 `SCOPE`）、**`POLARIS Shell 5.5`**（`/bin/wshell.app` `96,046 B`：neofetch 风格 `sysinfo`、`mp_pool 2.0` `1C vs 8C` `bench` 与 Ring3 安全 `fpga-check`）、**`Files 4.0`**（`/bin/zfiles.app` `80,580 B`：`mf::r16le/r32le` 安全头解析、`+ NEW` / `DEL` 闭环、`/home/kaleido.bmp` 真彩预览与 `.rom → SCOPE` 智能路由），`test_r146` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **多核国际象棋 AI 与矢量 SVG 设计室** | Release 147 | **`GAMBIT Chess AI`**（`/bin/gambit.app` `62,670 B`，第 46 旗舰）：完整 8×8 国际象棋合法走法与高亮 + **`mp_pool 2.0` 8 核并行根节点 Alpha-Beta 剪枝 AI**（`D1/D2/D3`，D2 实测 `1016 nodes / 1 ms`）、悔棋与 PGN 导出；**`ORIGAMI Vector Studio`**（`/bin/origami.app` `181,296 B`，全旗舰矩阵 **47/47**）：多图层几何与三次 Bézier 矢量画布、6 色霓虹换色，真实导出 W3C SVG 1.1（`/home/design.svg`）与 24-bit BMP（`/home/design.bmp`），`test_r147` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **物理混沌沙盒与钢琴卷帘合成器（49/49）** | Release 148 | **`PENDULUM Physics Lab`**（`/bin/pendulum.app` `63,905 B`，第 48 旗舰）：3 模式实时物理实验室（混沌双摆 + 96 点彩虹尾迹 + 相空间吸引子图 / `12×8` Verlet 布料风场网格 / `mp_pool 2.0` 4 核 16 球弹性碰撞），配 `LOOM UI 4.0` 重力/风力滑块；**`HARMONIA Piano Roll`**（`/bin/harmonia.app` `69,405 B`，全旗舰矩阵 **49/49**，100% 统一 `ZLang 23.0 + LOOM UI 4.0`）：12×16 交互式钢琴卷帘 + 黑白琴键 & 键盘 `A-K` 实时弹奏（直驱 `HCR-004` FM/DSP）+ 导出 8 kHz 16-bit PCM `/home/harmonia.wav`（`32,044 B`），`test_r148` `4/4 PASS`，`zverify_all` `8/8 PASS` |
| **HYPERION 150 基建总升级** | Release 149 | **ZeroFS Inode 空间回收**（清理 130+ 历史遗留测试残片，空闲 Inode 从 `41 → 174`，`zfsck` `Aliases=0 BmDrift=0`）+ **`ZLang 24.0`**（`__ZLANG__=240`，3-Stage 逐字节固定点 **`136,597 B`**）：新增**编译期函数调用参数个数校验**（兼容默认参数，错参直接编译报错）与 >32B 长符号全链路贯通 + 新增公共 **`/src/sdk/draw2d.z`**（直线/圆/三角形/2×Blit），`test_r149` `4/4 PASS`，`zverify_all`（49/49 舰队）`8/8 PASS` |
| **AURA 8.0 HYPERION（Release 150 里程碑）** | Release 150 | **`AURA 8.0 HYPERION`**（`ZLang 24.0` 编译 **`305,359 B / 512 KB`** = `58.24%`，较 R145 瘦身 `-2.7 KB`，确定性复现 `[A/B PASS]` + 100% `FPGA-READY`）：升级 **4 独立虚拟工作区（`WS 1..4`）**、顶栏窗口最小化 `[_]` 与一键恢复、全局 **`Ctrl+K` `SPOTLIGHT 8.0` 毛玻璃模糊命令面板**（动态检索 `ALL 49` 应用 + `[FILE]` + `[CMD]` 快捷指令 `> TILE / > SNAP / > THEME / > WALLP / > CTRL / > LOCK`），`test_r150` `3/3 PASS`，`zverify_all`（49/49 舰队）`8/8 PASS` |
| **量子电路模拟器与 16 核 3D 地形 GIS（51/51）** | Release 151 | **`QUANTA Quantum #50`**（`/bin/quanta.app` `34,811 B`，突破 50 旗舰里程碑）：完整 4-Qubit 16 复数振幅态矢演化引擎（`H/X/Z/T/CNOT` 门 + 4×6 交互电路 + `4-QUBIT GHZ` / `BELL PAIR` / `GROVER AMP` 预设 + 16 基态测量概率直方图与坍缩采样）；**`TOPO 3D Terrain GIS #51`**（`/bin/topo.app` `220,774 B`，全旗舰矩阵 **51/51**）：`mp_pool 2.0` 8 核并行分形噪声地形（`32 ms`）+ 等轴测 3D 浮雕 / 俯视等高线双视图 + 导出 `/home/terrain.bmp` 与 `/home/scene.obj`，`test_r151` `3/3 PASS`，`zverify_all` `8/8 PASS` |
| **VORTEX 3.0 与 ORACLE AI 3.0 跃迁** | Release 152 | 零新图标升级两大生态主力至 `ZLang 24.0` + `LOOM UI 4.0`：**`VORTEX 3.0`**（`/bin/vortex.app` `125,811 B`）：新增 `mod_json.z` REST/JSON 彩色指标卡片渲染器，直连 `RELAY :8080` 实时微服务路由并保留 `VALENCE` Gas 沙箱；**`ORACLE AI 3.0`**（`/bin/oracle.app` `39,999 B`）：新增 `/src/sdk/` + `/docs/` 多文档代码库 RAG、`ZLang 24.0` 4 套工程模板生成器与一键 `SEND TO CODEX`（写入 `/home/oracle_gen.z` 并拉起 `CODEX IDE 6.0`），`test_r152` `3/3 PASS`，`zverify_all` `8/8 PASS` |
| **安全与密码学双旗舰（53/53 舰队）** | Release 153 | **`ENIGMA Crypto Lab #52`**（`/bin/enigma.app` `36,747 B`）：历史真实 3 转子 Enigma I 密码机（Rotors I/II/III + Reflector B 步进、严格对合加解密还原）+ RC4 256B S-Box 流密码对比 + FIPS 180-4 64 轮 SHA-256（通过 NIST `"abc"` 向量）与 `32×8` 256-bit 雪崩效应热力图（1-bit 翻转实测 `136/256 = 53%`）；**`WATCHDOG Kernel Audit #53`**（`/bin/watchdog.app` `33,437 B`，全旗舰矩阵 **53/53 = 100%** 统一 `ZLang 24.0 + LOOM UI 4.0 + sdk/fmt.z`）：实时 `AEGIS` 沙箱、`/proc/last_fault` 与进程风险审计表，支持一键真实 `SIGSTOP` / `RESUME` / `JAIL` 隔离及 `EXPORT CLIP`，`test_r153` `3/3 PASS`，`zverify_all` `8/8 PASS` |
| **ZLang 25.0 与 64B 全链路 + fs_tool 2.0** | Release 154 | **`ZLang 25.0`**（`__ZLANG__=250`，3-Stage 逐字节固定点 **`140,426 B`**）：新增 `extern func [mod::]name(...)` 跨模块原型参数个数校验与轻量 `string`/`int` 字面量传参防呆（100% 向后兼容）；宿主机与客体全面统一 **64B 符号工具链**（`zsc3` + `zsasm2 2.0` `13,949 B` + `zld 2.0` `21,533 B`）；新增 **`fs_tool 2.0`**（`/src/tools/fs_tool2.z` → `build/fs_tool.rom` `29,234 B`）：合入 R145 已删槽位复用修复并突破目录 32 项上限实现多块目录全量 `L` 扫描，重构 `tools/sync_from_iso.ps1` 彻底移除手工 `$extraPaths` 补丁，`test_r154` `3/3 PASS`，`zverify_all` `8/8 PASS` |
| **AURA 8.5 HYPERION 与 LOOM UI 4.5** | Release 155 | **`LOOM UI 4.5`**（`/src/sdk/ui_kit.z` `17,530 B`）：新增声明式数据组件 `loom::table_header` / `loom::table_row` / `loom::bar_chart` / `loom::sparkline`；**`AURA 8.5 HYPERION`**（`ZLang 25.0` + 64B `zsasm2 2.0` 编译 **`304,246 B / 512 KB`** = `58.03%`，较 R150 再瘦身 `-1.1 KB`，`[A/B PASS]` + 确定性复编逐字节匹配）：彻底移除 48 项硬编码应用分类白名单，改为 100% 动态解析 53/53 `.desktop` 的 `category=` 键（**`DEV 13 + MEDIA 16 + NET 13 + LIFE 11 == ALL 53`**）、新增 `Alt+1..4` 四工作区快捷键并全桌面统一 `AURA 8.5` 视觉标识，`test_r155` `2/2 PASS`，`zverify_all` `8/8 PASS` |
| **核心旗舰换代与跨应用 3D 闭环（零新图标）** | Release 156 | 零新图标重装三大默认主力旗舰至 `ZLang 25.0 + LOOM UI 4.5`（编译期校验同步拦截 2 处历史隐藏传参 bug）：**`STRATA 4.0`**（`/bin/strata2.app` `58,515 B`：新增真实 `GROUP BY` + `AVG`/`SUM`/`COUNT` SQL 聚合与 `loom::table`/`bar_chart` 双视图）、**`TITAN 3D 4.5`**（`/bin/titan.app` `71,433 B`：新增 `mod_obj.z` Wavefront `.obj` 解析器直读 `TOPO` 导出的 `/home/scene.obj` `V:49 F:72`，8 核并行光照 + `HCR-008` 硬件 Z-Buffer 实测 `478 FPS`）、**`System Monitor 3.5`**（`/bin/wprocmon.app` `34,997 B`：新增 `CPU HIST` `loom::sparkline` 历史负载与 `AEGIS` 权限掩码列 `CAP 0x3F`），`test_r156` `3/3 PASS`，`zverify_all`（53/53 舰队）`8/8 PASS` |
| **AURA 9.0 HYPERION 中英双语与 UTF-8 IME** | Release 157 | 宿主机 **`vm/zsvm.c`** 升级 Win32 Unicode 窗口（`RegisterClassW`/`CreateWindowExW`/`PeekMessageW`），`WM_CHAR` 放开 Windows 中文输入法以 `0x01000000 \| cp` 无冲突 32 位事件入队，`HCR-006` 非 ASCII 自动切换 **`Microsoft YaHei UI`** 锐利渲染；新增 **`/src/sdk/utf8.z`**（编码/整字退格/列宽）与 **`LOOM UI 5.0`**（`textbox_key` UTF-8 IME + `badge`）；**`AURA 9.0 HYPERION`**（`311,647 B / 512 KB` = `59.44%`，`[A/B PASS]` + 确定性复编一致）：内核 `win_kbuf` 升级 32-bit 环、`SYS_CFG` bit 24 暴露语言态、顶栏与控制中心支持 **`[EN / 中文]`** 一键实时双语切换并持久化 `/etc/aura.cfg`，`test_r157` `4/4 PASS`，简体中文模式下 `zverify_all` `8/8 PASS` |
| **核心应用双语化与中文输入生态（零新图标）** | Release 158 | 4 款核心旗舰全面接入 `ZLang 25.0 + LOOM UI 5.0 + sdk/utf8.z` 与 `SYS_CFG` bit 24 实时双语态：**`Settings 3.5`**（`/bin/zsettings.app` `39,353 B`：`English / 简体中文` 切换并持久化 `/etc/aura.cfg`）、**`CHRONICLE 3.0`**（`/bin/chronicle.app` `36,621 B`：中文 Markdown 编辑与整字退格、预置 `/home/note_zh.md` 及导出 `<meta charset="utf-8">` `/home/pub.html`）、**`ORACLE AI 3.5`**（`/bin/oracle.app` `43,213 B`：支持中文关键词 RAG 检索、中文摘要与一键 `发送至 IDE`）、**`SIGNAL 2.0`**（`/bin/signal.app` `39,019 B`：中文 UTF-8 端到端流加密通信与持久化 `/home/chat.log`），`test_r158` `3/3 PASS`，`zverify_all`（53/53 舰队）`8/8 PASS` |
