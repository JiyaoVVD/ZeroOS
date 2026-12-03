# ZeroStack (ZS-32 v10.0) & ZeroOS 15.0 — 640×400 高清显示 + 硬件 2D Blitter DMA + 16MB RAM / 8MB PMM + 4MB ZeroFS 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP + 640×400 双模式高清显示 + 硬件 2D Blitter DMA + 硬件 IEEE-754 FPU + 4 通道复音音频 + 虚拟 UDP/TCP 网卡硬件**（ZS-32 v10.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 `FADD/FSUB/FMUL/FDIV/FSQRT/ITOF/FTOI/FLT` + 8 路硬件原子自旋锁 + **16MB 物理内存 / 8MB 2048 帧 PMM** + 4KB 硬件分页 MMU/W^X + **640×400×32bpp（Mode 1，Win32 2× 缩放 1280×800）与 320×200×32bpp（Mode 0）硬件双模式显示控制器** + **硬件 2D Blitter DMA（1 周期清屏/拷贝/合成）** + 纯 Win32 Winsock2 UDP/TCP 虚拟网卡 + 4 通道复音合成器与示波器 + **4MB 块磁盘** + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.0 深度优化编译器 `zsc3`（原生浮点字面量 `3.14f` + 4 行滑动窗口窥孔优化 + Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`（调用图 DCE + `.zexe` + 符号表）**，最终构建出支持 **640×400 高清多窗口桌面 + 256 KB 窗口画布 + 640×400 ZeroVNC 远程桌面 + 296×172 高清 FPU 3D 光追/分形 + 8MB 2048 帧 PMM 可视化 + 机内跑分 + POSIX 零拷贝共享内存 + LZ77 无损压缩 + 4 轨复音音频工作站** 的操作系统 **ZeroOS 15.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v10.0 硬件虚拟机 (640x400/320x200 双模式显示 + Blitter DMA + 16MB RAM + 4MB 磁盘 + SMP + FPU + 音频 + 网卡)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.0 全链路支持 IEEE-754 FPU 与浮点字面量)
│   ├── compiler/           #   ZLang 4.0 深度优化编译器 zsc3.z (浮点字面量 + 4 行窥孔栈消除 + 常量折叠)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表 + FPU, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 15.0 SDK (动态双分辨率 gfx + Blitter DMA + 4MB ZeroFS + SYS_DISP_INFO + 4轨BGM + lz77) + crt/
├── kernel/                 # Layer 5: ZeroOS 15.0 640×400 高清 8 并发纯用户态类 UNIX 微内核 (~124 KB)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需/COW 缺页恢复与 SYS_EXEC EPC
│   └── zeroos.z            #   8 页表 + 8×256KB 窗口合成器 + 2048 帧 PMM + [OS15] 菜单 + PRO 高清 Dock + 自动双模式切换
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/光追/跑分/Web/音频/共享内存/脚本应用生态
│   ├── win_apps/           #   最多 8 个同时运行在 Core 1 PRIV_USER W^X 沙箱中的窗口进程（单窗口最大 256 KB 画布）:
│   │                       #     zray(高清 296x172 FPU 3D 光追 + 1x1 分形缩放), zhttpd(自适应 640x400 ZeroVNC 远程桌面),
│   │                       #     wvmm(8MB 2048 帧 64x32 PMM 实时位图), wprocmon(232x132 全 8 进程双核监视器),
│   │                       #     wshell(256x140 12 行高清终端 + |管道 + LZ77 zip/unzip), zbench(硬件基准跑分仪),
│   │                       #     wshm(POSIX 零拷贝共享画布), zsynth(4 轨复音合成器+实时示波器+.zmod),
│   │                       #     zfiles(图形文件管理器+.zspr预览), zscript(ZeroScript REPL), wpipe, wfork, wnet,
│   │                       #     w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM (自动模式切换)
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编含 IEEE-754 FPU + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 15.0 (16MB 物理内存图 + 4MB ZeroFS 2.0 4096 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 4.0 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/hello.zs, /src/demo_inc.z, /src/inc_math.z 等)
├── tools/                  # 虚拟机内 4MB ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 15.0 共 10 套 32 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 完整 ISA/Blitter/640x400/16MB/FPU/ZLang 4.0/PMM/COW/SHM/LZ77/ZeroVNC/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 15.0 高清桌面 (1280×800 Win32 窗口)
```

## ZeroOS 15.0 / ZS-32 v10.0 核心里程碑

1. **硬件双模式高清显示 + 1 周期 2D Blitter DMA（[zsvm.c](vm/zsvm.c)、[gfx.z](sdk/gfx.z)）**
   - 新增 `MMIO_DISP_MODE (0x003F0160)`、`MMIO_DISP_W/H`、`MMIO_RAM_MB` 硬件显示控制器：
     - **Mode 0**（`320×200×32bpp` @ `0x00380000`，Win32 3× 缩放 `960×600`）：冷启动默认模式，完整兼容独立 ROM 与全部 6 款传统全屏应用。
     - **Mode 1**（`640×400×32bpp` @ `0x00C00000`，1 MB VRAM + 1 MB Backbuffer @ `0x00D00000`，Win32 2× 缩放 `1280×800`）：ZeroOS 15.0 桌面默认模式，桌面面积翻 **4 倍**！进入全屏应用（`PLAY/3D/SPR/CODE/ZDB/DISK`）时内核自动降切 Mode 0，退出瞬间无损恢复 Mode 1。
   - 新增 **硬件 2D Blitter DMA**（`MMIO_BLIT_DST/SRC/CNT/CMD = 0x003F0170..7C`，支持 `1=FILL32` / `2=COPY32`），使 `640×400` 整屏渐变、窗口逐行合成、PMM 4KB 页清零与 COW 页分裂均在 **1 周期** 内完成。
2. **整机内存与存储翻倍扩容（16 MB RAM / 8 MB PMM / 256 KB 窗口 / 4 MB ZeroFS）**
   - 物理内存由 `8 MB → 16 MB`，PMM 物理页池翻倍至 **2048 × 4 KB = 8 MB**（`0x00400000..0x00BFFFFF`），8 个并发窗口后备帧缓冲由 `64 KB → 256 KB`（`0x00E00000..0x00FFFFFF`，单窗口上限 **65,536 像素**）。
   - ZeroFS 2.0 磁盘镜像由 `2 MB → 4 MB`（`8192` 扇区 = `4096 × 1 KB` 块，完整利用 Sector 1 全部 512 字节分配位图，磁盘格式 100% 兼容）。
3. **旗舰应用高清适配与自适应 ZeroVNC（`SYS_DISP_INFO = 48`）**
   - **`FPU RAY3D [USR]`（`296×172`）**：4× 像素高清实时三球光追（反射/硬阴影/Phong）+ `296×159` 原生 `1×1` 像素 Mandelbrot 分形缩放。
   - **`HTTPD [USR]`（`220×130`）**：通过 `SYS_DISP_INFO` 自动检测分辨率，实时通过 TCP 流式推送 **`640×400×24bpp`（`768,054 B`）** `/screen.bmp` 并在浏览器端 1:1 精确映射键鼠点击。
   - **`PROCMON [USR]`（`232×132`）**、**`SHELL [USR]`（`256×140` 12 行终端）**、**`VMM/PMM [USR]`（`220×148` 完整 2048 帧 64×32 位图）** 与左侧 `PRO` 快捷 Dock（`+RAY/+WEB/+VMM/+SYN/+BNC/+SHM`）全面适配 `640×400`。
4. **32/32 全代际端到端自动化验收全绿**
   - 覆盖 OS 15.0（`640×400` 高清桌面 + `4 MB` ZeroFS + `768,054 B` ZeroVNC `/screen.bmp` + `640×400 → 320×200 → 640×400` 硬件双模式切换）及 OS 14.0 ~ 6.0 全部 9 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 15.0 640×400 高清桌面（Win32 1280×800 窗口，点击左侧 PRO 栏 +RAY / +WEB / +VMM！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 15.0 ~ 6.0 全套 10 组 32 项端到端自动化验收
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
- [ZS-32 v10.0 / ZeroOS 15.0 640×400 高清显示、Blitter DMA、16MB RAM、双核 SMP、IEEE-754 FPU、ZLang 4.0、ZeroVNC 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
