# ZeroStack (ZS-32 v11.0) & ZeroOS 19.0 — 四核对称 SMP 并行计算 + ZLang 4.5 寄存器分配优化编译器 + 3 核并行光追 + 主题自启全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **四核对称 SMP + 640×400 双模式高清显示 + 硬件 2D Blitter DMA + 硬件 IEEE-754 FPU + 4 通道复音音频 + 双向 UDP/TCP Server/TCP Client 虚拟网卡硬件**（ZS-32 v11.0：**4 个独立 CPU/MMU/中断核心 Core 0..3** + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 + 8 路硬件原子自旋锁 + **16MB 物理内存 / 8MB 2048 帧 PMM** + 4KB 硬件分页 MMU/W^X + **640×400×32bpp / 320×200×32bpp 双模式显示控制器** + **硬件 2D Blitter DMA** + 纯 Win32 Winsock2 UDP / TCP 监听 / **出站 TCP Client 网卡** + 4 通道复音合成器与示波器 + **4MB 块磁盘** + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.5 寄存器分配深度优化编译器 `zsc3`**（`R6..R10` 局部寄存器分配 + 寄存器直达窥孔融合 + 3 代 SHA-256 严格不动点）、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`**，最终构建出拥有 **四核对称 SMP 调度 + 3 核并行 FPU 3D 光追/分形 + 4 核 `PROCMON` + 实时主题/壁纸与 `/home/init.sh` 自启 + 图形设置中心 + 出站浏览器 `ZeroBrowser` + `zget` 联网编译闭环 + 共享页表多线程/互斥锁 + `ZIDE 4.0` + 双虚拟桌面 + 步长安全缩放 + 全局剪贴板 + `640×400` ZeroVNC** 的完整操作系统 **ZeroOS 19.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v11.0 四核 SMP 硬件虚拟机 (4 Cores + 640x400 + Blitter DMA + 16MB RAM + 4MB 磁盘 + FPU + UDP/TCP)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.5 寄存器分配器 + IEEE-754 FPU 全链路支持)
│   ├── compiler/           #   ZLang 4.5 寄存器分配优化编译器 zsc3.z (R6..R10 局部寄存器缓存 + 寄存器直达窥孔融合 + 浮点字面量)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表 + FPU, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 19.0 SDK (4 核 SMP 遥测 + 双分辨率 gfx + Blitter DMA + 步长安全缩放 + 主题配置 + TCP Client + Thread/Mutex)
├── kernel/                 # Layer 5: ZeroOS 19.0 四核对称 SMP 类 UNIX 微内核 (~166 KB, 61 条 ECALL 系统调用)
│   ├── boot.s              #   Core 0 (BSP) + Core 1/2/3 (AP1..3) 独立异常上下文、错峰时钟切片与按需/COW 缺页恢复
│   └── zeroos.z            #   全局对称 SMP 就绪队列 (Cores 1..3 真并行) + 3 主题/3 壁纸 + /home/sys.cfg & init.sh + [OS19] 17 应用菜单
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/设置中心/浏览器/多线程/IDE/3 核光追/跑分/Web/音频/共享内存/脚本生态
│   ├── win_apps/           #   运行在 Core 1..3 PRIV_USER W^X 沙箱中的窗口进程（单窗口最大 256 KB 步长安全画布）:
│   │                       #     wprocmon(4 核实时负载柱状图 C0..C3 + 每进程/线程实时 Core ID 追踪),
│   │                       #     zray(3 核真并行 296x172 FPU 3D 光追 + 分形缩放，共享 PTBR 无锁分条渲染),
│   │                       #     zbench(ZLang 4.5 硬件基准跑分仪，SCORE 跃升至 ~2933),
│   │                       #     zsettings(图形化设置中心: 3 主题实时预览 + 3 壁纸 + 启动工作区 + /home/init.sh 复选框持久化),
│   │                       #     zbrowser(ZeroBrowser 出站 HTML 浏览器), wthread(3+1 跨核并行多线程 + 内核互斥锁),
│   │                       #     zide(ZIDE 4.0 语法高亮窗口化 IDE + /home/init.sh 编辑 + 一键机内编译运行),
│   │                       #     zhttpd(自适应 640x400 ZeroVNC), wvmm(8MB 2048 帧 PMM 位图), wshell(theme/zget/clip/zip/管道),
│   │                       #     wshm, zsynth, zfiles, zscript, wpipe, wfork, wnet, w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编含 IEEE-754 FPU + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 15.0 (16MB 物理内存图 + 4MB ZeroFS 2.0 4096 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (全屏 ZLang IDE)
│   └── demos/              #   示例源码 (/src/demo_inc.z, /src/inc_math.z, /src/demo_bounce.z, /src/hello.zs 等)
├── tools/                  # 虚拟机内 4MB ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 19.0 共 14 套 44 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 完整 ISA/4 核 SMP/ZLang 4.5/Blitter/640x400/16MB/FPU/Themes+init.sh/TCP Client/Threads/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 19.0 4 核高清桌面 (1280×800 Win32 窗口)
```

## ZeroOS 19.0 核心里程碑

1. **ZS-32 v11.0 四核对称 SMP 硬件与微内核调度器（[zsvm.c](vm/zsvm.c)、[boot.s](kernel/boot.s)、[zeroos.z](kernel/zeroos.z)）**
   - 硬件新增 4 核支持（`MAX_CORES=4`）与 `MMIO_NUM_CORES/SMP_SEL/SMP_ENTRY/SMP_SP/SMP_START/CPU2_CYC/CPU3_CYC (0x003F01A0..B8)`，64 周期细粒度四核交错执行；微内核为 Core 1/2/3 配置独立陷阱栈、独立 `TRAP_SAVE_C1..C3` 与错峰时钟切片（25k/26k/27k），由原子自旋锁保护的全局对称就绪队列确保无重入并行调度与异步 Kill 零误报缺页回收。
   - 新增 `SYS_SMP_INFO (60)` 系统调用，**`PROCMON [USR]`**（[win_procmon.z](apps/win_apps/win_procmon.z)）升级为 **4 核实时负载柱状图（Cyan C0 | Green C1 | Yellow C2 | Magenta C3）** 并实时高亮每个进程/线程所在物理核心。
   - **`FPU RAY3D [USR]`**（[win_ray.z](apps/win_apps/win_ray.z)）升级为 **3 核真并行光追/分形渲染器**：自动派生 2 条共享页表工作线程，与主线程一起在 Core 1/2/3 上无锁交替扫描渲染互不相交的行带（标题栏实时点亮 `3C SMP FPU#`）。
2. **ZLang 4.5 局部寄存器分配优化编译器（[zsc3.z](toolchain/compiler/zsc3.z)）**
   - 新增每函数两阶段预扫描（自动识别 `&x` 取址变量防别名），将前 5 个未取址高频标量局部变量直接分配至被调用者保存硬件寄存器 **`R6..R10`**（仅按需保存/恢复实际使用的寄存器）。
   - 新增寄存器直达窥孔融合规则：`i++` 缩减为单条 `ADDI Rk, Rk, 1`，`a + reg` / `fmul(a, reg)` 4 指令压成单条 `ADD/FMUL R1, R1, Rk`，比较跳转融合为 `BGE/BNE/BEQ/BLT R1, Rk, L`，且 **Gen2 == Gen3 100% SHA-256 严格不动点自举**。
   - `ZBENCH` 实测总分飙升至 **`2933`（`4/4 OK`）**，`FPU 754` 仅耗时 `544K` 周期。
3. **44/44 全代际端到端自动化验收全绿**
   - 覆盖 OS 19.0（ZLang 4.5 寄存器分配不动点与融合计数、4 核 `PROCMON` 全核心满载 + 3 核并行 `FPU RAY3D`、`ZBENCH 2933` 跑分与 4 核 `THREADS` 并行互斥锁）及 OS 18.0 ~ 6.0 全部 13 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 19.0 4 核 640×400 高清桌面（点 +RAY 看 3 核并行光追、+BNC 看 ZLang 4.5 跑分、[OS19] -> SETTINGS 实时换肤！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 19.0 ~ 6.0 全套 14 组 44 项端到端自动化验收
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
- [ZS-32 v11.0 / ZeroOS 19.0 四核对称 SMP、ZLang 4.5 寄存器分配、主题壁纸持久化、640×400 高清显示、Blitter DMA、TCP Client、用户态多线程/互斥锁、16MB RAM、IEEE-754 FPU 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
