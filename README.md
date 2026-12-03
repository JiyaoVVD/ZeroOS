# ZeroStack (ZS-32 v9.0) & ZeroOS 13.0 — 硬件 IEEE-754 单精度 FPU + 实时 3D 光线追踪器与分形 + ZeroVNC + POSIX SHM 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP + 硬件 IEEE-754 FPU + 4 通道复音音频 + 虚拟 UDP/TCP 网卡硬件**（ZS-32 v9.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 `FADD/FSUB/FMUL/FDIV/FSQRT/ITOF/FTOI/FLT` + 8 路硬件原子自旋锁 + 8MB RAM + 4KB 硬件分页 MMU/W^X + 纯 Win32 Winsock2 UDP/TCP 虚拟网卡 + 4 通道复音合成器与示波器 + 320×200×32bpp VRAM + 2MB 块磁盘 + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 3.5 自托管窥孔优化编译器 `zsc3`（Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`（调用图 DCE + `.zexe` + 符号表）**，最终构建出支持 **硬件 FPU 实时 3D 光线追踪/分形 + ZeroVNC 浏览器键鼠远程桌面 + POSIX 零拷贝共享内存 + LZ77 无损压缩 + 4 轨复音音频工作站 + 8 并发纯用户态 W^X 窗口** 的操作系统 **ZeroOS 13.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v9.0 双核 SMP + IEEE-754 FPU + 4 通道音频 + UDP/TCP 网卡 (纯 C + Win32)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (全链路支持 IEEE-754 FPU 指令)
│   ├── compiler/           #   ZLang 3.5 窥孔优化编译器 zsc3.z (#define/#include + 窥孔优化 + FPU 零开销内联)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表 + FPU, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 13.0 SDK (sys/gfx/gfx3d/audio 4轨BGM/lz77/fs/ui/os_api/win_gfx) + crt/
├── kernel/                 # Layer 5: ZeroOS 13.0 8 并发纯用户态类 UNIX 微内核 (~122 KB)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需/COW 缺页恢复与 SYS_EXEC EPC
│   └── zeroos.z            #   8 页表 + 8 窗口合成器 + [OS13] 菜单 + PMM/COW/SHM/UNIX/Pipe/VNC/4ChAudio
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/光追/Web/音频/共享内存/脚本应用生态
│   ├── win_apps/           #   最多 8 个同时运行在 Core 1 PRIV_USER W^X 沙箱中的窗口进程:
│   │                       #     zray(硬件 FPU 实时 3D 光线追踪器 + Mandelbrot 分形缩放),
│   │                       #     zhttpd(ZeroVNC 浏览器实时键鼠远程桌面与编译中心), wshm(POSIX 零拷贝共享画布),
│   │                       #     zsynth(4 轨复音合成器工作站+实时示波器+.zmod), zfiles(图形文件管理器+.zspr预览),
│   │                       #     zscript(ZeroScript REPL + 画布), wpipe + exec_worker, wfork(硬件 COW fork),
│   │                       #     wvmm(PMM 1024 帧位图), wprocmon, wshell(|管道+LZ77 zip/unzip), wnet(双机 UDP),
│   │                       #     w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编含 IEEE-754 FPU + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 3.5 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/hello.zs, /src/demo_inc.z, /src/inc_math.z 等)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 13.0 共 26 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 完整 ISA/FPU/MMU/PMM/COW/SHM/LZ77/ZeroVNC/4ChAudio/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 13.0 桌面
```

## ZeroOS 13.0 核心里程碑

1. **ZS-32 v9.0 硬件 IEEE-754 单精度 FPU 全垂直栈打通（`zsvm.c` → `zsasm2` → `zld` → `zsc3` → `zdb`）**
   - 采用类 RISC-V `Zfinx` 架构：复用 32 位通用寄存器直接承载 IEEE-754 单精度浮点比特，零改动 116 B `PCB` 上下文切换与抢占调度。
   - 新增 8 条硬件单精度浮点 R-type 指令（`0x2D..0x34`）：`FADD`、`FSUB`、`FMUL`、`FDIV`、`FSQRT`、`ITOF`、`FTOI`、`FLT`。
   - [zsc3.z](toolchain/compiler/zsc3.z) 新增零函数调用开销内联原语 `fadd/fsub/fmul/fdiv/fsqrt/itof/ftoi/flt/fneg`，继续通过 **Gen2 == Gen3 SHA-256 定点自举** 与 `zsasm2` 位级一致校验，并在构建流水线中集成 [test_fpu.z](tests/test_fpu.z) 硬件浮点比特级自检；[zdb.z](apps/zdb/zdb.z) 同步支持全部 FPU 指令反汇编。
2. **纯用户态硬件 FPU 实时 3D 光线追踪器 + 交互式 Mandelbrot 分形浏览器（[win_ray.z](apps/win_apps/win_ray.z)）**
   - **`FPU RAY3D [USR]` (`/bin/zray.app`, 21.5 KB)** 100% 运行在 Core 1 `PRIV_USER` W^X 沙箱中：
     - **RAY3D 模式**：3 个金属反射球体 + 无限棋盘格透视地面 + 真实光线追踪硬阴影 + 1 次弹跳镜面反射（球体曲面与地面实时互映）+ Phong 16 次方镜面高光与距离雾，实测单帧输出 **149 种真彩 Phong 渐变**；
     - **FRACT 模式**：全分辨率 `174×78` IEEE-754 Mandelbrot 分形集合与 16 色赛博逃逸色带，支持在画面任意位置点击实现 **实时 2× 居中放大**（亦可经 ZeroVNC 在浏览器里远程点击缩放）。
3. **26/26 全代际端到端自动化验收全绿**
   - 覆盖 OS 13.0（硬件 IEEE-754 FPU 自检 + 3D 光线追踪器 + Mandelbrot 分形 2× 点击缩放）及 OS 12.0 ~ 6.0 全部 7 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 13.0 桌面（点 [OS13] -> FPU RAY3D 欣赏实时 3D 光追与点击缩放 Mandelbrot 分形！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 13.0 ~ 6.0 全套 26 项端到端自动化验收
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
- [ZS-32 v9.0 / ZeroOS 13.0 双核 SMP、IEEE-754 FPU、ZeroVNC、POSIX SHM、LZ77、4 通道复音音频与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
