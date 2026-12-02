# ZeroStack (ZS-32 v6.0) & ZeroOS 6.0 — 双核 SMP + ZeroNet 跨机网络 + Zero3D 定点 3D 引擎全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP 虚拟硬件**（ZS-32 v6.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 8 路硬件原子自旋锁 + 8MB RAM + 4KB 单级硬件分页 MMU + W^X 代码写保护 + Kernel/User 双特权级 + **虚拟网卡 MMIO (纯 Win32 Winsock2 UDP 双机直连/环回)** + 320×200×32bpp VRAM + 2MB 块磁盘 + 鼠标键盘 + 芯片音频）出发，由 41 条手写机器码五级自举至 **ZLang 3.0 自托管优化编译器 `zsc3`（支持 `struct`/`switch`/`case`/函数指针回调，Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管模块化链接器 `zld`（调用图 DCE + `.zexe` 分节封装 + 符号表）**，最终构建出 **双核 SMP + 跨虚拟机网络 + 纯软件定点 3D 图形生态的微内核操作系统 ZeroOS 6.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v6.0 双核 SMP + 虚拟网卡硬件 (纯 C + Win32, 零依赖)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链
│   ├── compiler/           #   ZLang 3.0 优化编译器 zsc3.z (switch/case + 函数指针 + struct)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 6.0 SDK (sys/gfx/gfx3d/audio/fs/ui/os_api/win_gfx) + crt/
├── kernel/                 # Layer 5: ZeroOS 6.0 双核 SMP + ZeroNet 微内核 (~91 KB)
│   ├── boot.s              #   Core 0 / Core 1 独立异常栈与上下文、MMU W^X 切换
│   └── zeroos.z            #   硬件自旋锁、双核调度、W^X 页表、ZNET 协议栈、IPC 与合成器
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D 原生应用生态
│   ├── win_apps/           #   全部桌面窗口均在 Core 1 PRIV_USER W^X 下运行:
│   │                       #     wnet(ZeroNet 跨机聊天/PING/文件接收), w3d(交互式 3D 多面体),
│   │                       #     wprocmon(双核监视器), wshell(终端含 netstat/ping/netput),
│   │                       #     wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D 射线投射 FPS 游戏
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编 + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 3.0 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/demo_plasma.z, /src/demo_bounce.z)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (IRQ/MMU/SMP/NIC/ZLang 3.0/Dual-VM Net/Zero3D)
├── docs/                   # 完整 ISA/MMU/SMP/ZeroNet/.zexe/IPC/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 6.0 双核 SMP 桌面
```

## ZeroOS 6.0 核心架构亮点

1. **ZeroNet 虚拟网卡与真实双机 UDP 互联（`vm/zsvm.c` v6.0 + `wnet.app`）**
   - 虚拟机新增 `MMIO_NET_*` (`0x003F0100..0x003F0114`) DMA 虚拟网卡，底层仅使用纯 Win32 `ws2_32` 非阻塞 UDP 套接字（`--net-port` / `--net-peer`），未配置端口时自动退回零配置内部环回，通过 [test_net.s](tests/test_net.s) 验证（`VIRTUAL NIC LOOPBACK PASS!`）。
   - 微内核实现 `ZNET` 帧封装与 16 位校验和及 `SYS_NET_SEND/RECV/INFO` 系统调用；纯用户态 W^X 窗口 **`ZERONET [USR]` (`wnet.app`)** 与 **`SHELL [USR]` (`wshell.app`)** 支持两台同时运行的 `zsvm.exe` 之间实时 `PING/PONG`、聊天消息以及 `netput <src> [dst]` 跨虚拟机文件传输（自动落盘至对端 ZeroFS 2.0 `/home/<dst>` 并回发 `ZNET_FILE_ACK`）。
2. **Zero3D 纯软件定点 3D 引擎 + 双旗舰 3D 应用（`sdk/gfx3d.z` + `w3d.app` + `zero3d.app`）**
   - 全定点整数 3D 图形库 `sdk/gfx3d.z`：256 步插值 `sin1024`/`cos1024`、RGB 亮度着色 `col_shade`、裁剪扫描线三角形填充 `buf_fill_tri` 与 Bresenham 线段光栅化 `buf_line`。
   - **`ZERO3D [USR]` (`w3d.app`)**：运行在 Core 1 `PRIV_USER` W^X 沙箱中的实时光照平面着色 3D 立方体 / 八面体窗口，支持背面剔除、`[SHP]`/空格切换模型与鼠标拖拽实时 3D 旋转。
   - **`CYBERMAZE 3D` (`zero3d.app`)**：全屏 320×200 第一人称纹理 3D 射线投射射击游戏，内置 4 套 16×16 过程化科幻墙面纹理、南北/东西向光照、距离雾效、1D Z-Buffer 遮挡的 `/assets/*.zspr` 3D 敌机、第一人称脉冲激光炮 + 芯片音效与右上角实时 2D 雷达小地图。
3. **双核 SMP 纯用户态微内核 + ZLang 3.0 + ZeroFS 2.0 完整基座**
   - Core 0 运行桌面合成器与全屏应用启动器，Core 1 抢占式轮转调度所有 `PRIV_USER` W^X 窗口进程；8 路硬件原子自旋锁保护内核临界区；2 MB ZeroFS 2.0 树状目录文件系统支持 `/bin` `/sys` `/src` `/assets` `/home` 与机内 `zsc3.tool -> zld.tool` 自举编译。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动单机 ZeroOS 6.0 桌面（支持 Zero3D 窗口、CYBERMAZE 3D 与内部环回 ZeroNet）
D:\ZeroStack\boot_zeroos.bat

# 3. 双虚拟机真实 UDP 联机体验（开两个终端分别启动 VM-A 与 VM-B）
# 终端 A:
D:\ZeroStack\build\zsvm.exe D:\ZeroStack\build\zeroos.rom --disk D:\ZeroStack\build\zeroos.img --net-port 19101 --net-peer 19102
# 终端 B (建议使用独立磁盘副本):
D:\ZeroStack\build\zsvm.exe D:\ZeroStack\build\zeroos.rom --disk D:\ZeroStack\build\zeroos_b.img --net-port 19102 --net-peer 19101

# 4. 运行 ZeroOS 6.0 自动化验收（真实双机 UDP 传输 + w3d 3D 窗口 + CYBERMAZE 3D FPS）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os6.ps1
```

## 更多文档
- [ZS-32 v6.0 双核 SMP、ZeroNet 虚拟网卡、硬件 MMU W^X、.zexe、IPC 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
