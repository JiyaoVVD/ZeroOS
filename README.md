# ZeroStack (ZS-32 v10.0) & ZeroOS 17.0 — 主动出网浏览器 (`ZeroBrowser` + `zget`) + 共享页表用户态多线程/互斥锁 + `ZIDE 4.0` + `640×400` 16MB 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP + 640×400 双模式高清显示 + 硬件 2D Blitter DMA + 硬件 IEEE-754 FPU + 4 通道复音音频 + 双向 UDP/TCP Server/TCP Client 虚拟网卡硬件**（ZS-32 v10.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 + 8 路硬件原子自旋锁 + **16MB 物理内存 / 8MB 2048 帧 PMM** + 4KB 硬件分页 MMU/W^X + **640×400×32bpp / 320×200×32bpp 双模式显示控制器** + **硬件 2D Blitter DMA** + 纯 Win32 Winsock2 UDP / TCP 监听 / **出站 TCP Client 网卡** + 4 通道复音合成器与示波器 + **4MB 块磁盘** + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.0 深度优化编译器 `zsc3`**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`**，最终构建出拥有 **出站网页浏览器 (`ZeroBrowser`) + `zget` 联网下载编译闭环 + 原生共享页表用户态多线程 (`PThreads 3+1` + 内核互斥锁) + 高清窗口化 IDE (`ZIDE 4.0`) + 双虚拟桌面 + 窗口缩放/最大化 + 全局剪贴板 + `640×400` ZeroVNC + 296×172 FPU 3D 光追/分形 + POSIX 零拷贝 SHM + LZ77 + 4 轨合成器** 的完整操作系统 **ZeroOS 17.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v10.0 硬件虚拟机 (640x400/320x200 + Blitter DMA + 16MB RAM + 4MB 磁盘 + SMP + FPU + UDP/TCP Server & Client)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.0 全链路支持 IEEE-754 FPU 与浮点字面量)
│   ├── compiler/           #   ZLang 4.0 深度优化编译器 zsc3.z (浮点字面量 + 4 行窥孔栈消除 + 常量折叠)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表 + FPU, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 17.0 SDK (双分辨率 gfx + Blitter DMA + TCP Client + Thread/Mutex + 剪贴板 + 4MB ZeroFS) + crt/
├── kernel/                 # Layer 5: ZeroOS 17.0 640×400 高清类 UNIX 微内核 (~141 KB, 59 条 ECALL 系统调用)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需/COW 缺页恢复与 SYS_EXEC EPC
│   └── zeroos.z            #   8 页表 + 共享 PTBR 线程组调度 + 内核互斥锁 + TCP Client + 双工作区 + 缩放/剪贴板 + [OS17] 16 应用菜单
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/浏览器/多线程/IDE/光追/跑分/Web/音频/共享内存/脚本应用生态
│   ├── win_apps/           #   运行在 Core 1 PRIV_USER W^X 沙箱中的窗口进程（单窗口最大 256 KB 画布）:
│   │                       #     zbrowser(ZeroBrowser 出站 HTML 浏览器 + 可点击超链接 + 保存源码),
│   │                       #     wthread(3+1 共享 PTBR 并发多线程 + 3 轨并行画布 + 内核互斥锁 vs 竞态演示),
│   │                       #     zide(ZIDE 4.0 语法高亮窗口化 IDE + 一键机内编译并排运行),
│   │                       #     zray(高清 296x172 FPU 3D 光追 + 1x1 分形缩放), zhttpd(自适应 640x400 ZeroVNC),
│   │                       #     wvmm(8MB 2048 帧 64x32 PMM 位图), wprocmon(全 8 进程/线程双核监视器),
│   │                       #     wshell(可自适应缩放终端 + zget/clip/paste + |管道 + LZ77 zip/unzip),
│   │                       #     zbench(硬件基准跑分仪), wshm(POSIX 零拷贝共享画布), zsynth(4 轨复音合成器),
│   │                       #     zfiles, zscript, wpipe, wfork, wnet, w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编含 IEEE-754 FPU + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 15.0 (16MB 物理内存图 + 4MB ZeroFS 2.0 4096 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (全屏 ZLang IDE)
│   └── demos/              #   示例源码 (/src/demo_inc.z, /src/inc_math.z, /src/demo_bounce.z, /src/hello.zs 等)
├── tools/                  # 虚拟机内 4MB ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 17.0 共 12 套 38 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 完整 ISA/Blitter/640x400/16MB/FPU/TCP Client/Threads/Mutex/ZLang 4.0/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 17.0 高清桌面 (1280×800 Win32 窗口)
```

## ZeroOS 17.0 核心里程碑

1. **虚拟网卡出站 TCP Client 外设 + `ZeroBrowser` 浏览器 + Shell `zget`（[zsvm.c](vm/zsvm.c)、[win_browser.z](apps/win_apps/win_browser.z)、[win_shell.z](apps/win_apps/win_shell.z)）**
   - `vm/zsvm.c` 新增 `MMIO_TCPC_* (0x003F0180..94)` 非阻塞出站 TCP Client 硬件外设（400 ms 超时保护 + 4 KB DMA `0x00187000`），内核提供 `SYS_TCPC_CONNECT/SEND/RECV/CLOSE (51..54)` 系统调用。
   - **`ZeroBrowser [USR]`（`/bin/zbrowser.app`）**：纯用户态轻量 HTML 浏览器，带可编辑地址栏（`<port>/<path>`）、快捷书签（`HOME/STATS/SRC/ABOUT`）、`<style>/<script>` 过滤、`<h1>`/`<li>` 排版、**青色下划线可点击 `<a href>` 超链接跳转**，并支持 `[SV]` 一键保存下载内容至 `/home/web_dl.z`。
   - **Shell `zget <port> <path> <dst>`**：打通 **“经真实 TCP 从外部拉取 `.z` 源码 → 写入 ZeroFS 2.0 → 机内 `zsc3+zld` 编译 → 同屏运行 W^X 窗口应用”** 的完整联网自托管开发闭环。
2. **原生共享页表用户态多线程 + 内核互斥锁（[zeroos.z](kernel/zeroos.z)、[win_thread.z](apps/win_apps/win_thread.z)）**
   - 内核新增 `SYS_THREAD_CREATE (55)`、`SYS_THREAD_JOIN (56)`、`SYS_MUTEX_LOCK (57)`、`SYS_MUTEX_UNLOCK (58)`：
     - 线程组共享同一份 4 KB 硬件页表（`PTBR` 完全一致、零拷贝共享全局变量与按需分页堆），每条工作线程拥有独立 32 KB 私有栈（自动 `FP` 栈帧链重定位与按需缺页映射）；
     - 线程退出时自动释放持有的互斥锁并转入可回收 `ZOMBIE` 态（不提前释放共享 `PTBR`），由 `SYS_THREAD_JOIN` 回收退出码，主线程退出时统一清理整组线程并回收 `PTBR`。
   - **`THREADS [USR]`（`/bin/wthread.app`）**：实时演示 `1` 主线程 + `3` 并发工作线程（`T1 #4`、`T2 #5`、`T3 #6`）在共享 `PTBR` 下无拷贝并行渲染 3 条色彩条带、经内核互斥锁精确完成 `600/600` 临界区累加（支持 `[MUTEX]` / `[RACE]` 一键对比），并由 `SYS_THREAD_JOIN` 回收退出码 `100/101/102`。
3. **38/38 全代际端到端自动化验收全绿**
   - 覆盖 OS 17.0（真实 TCP `ZeroBrowser` HTML 渲染 + `zget` 联网下载编译运行闭环 + `3+1` 共享页表多线程并行画布与 `600/600 MUTEX OK!`）及 OS 16.0 ~ 6.0 全部 11 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 17.0 640×400 高清桌面（点左侧 +BRW 浏览网页，+THR 体验 3+1 多线程，+IDE 写代码编译！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 17.0 ~ 6.0 全套 12 组 38 项端到端自动化验收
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
- [ZS-32 v10.0 / ZeroOS 17.0 640×400 高清显示、Blitter DMA、TCP Client、用户态多线程/互斥锁、16MB RAM、双核 SMP、IEEE-754 FPU 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
