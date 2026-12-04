# ZeroStack (ZS-32 v12.0) & ZeroOS 22.0 — 硬件级符号调试器 `ZeroDBG` + `ZeroAuth` 多用户 SHA-256 权限体系 + `/lib/libgl.zso` 3D 引擎 + `ZeroWM 2.0` 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **四核对称 SMP + 硬件调试单元（单步/断点陷阱）+ 640×400 双模式高清显示 + 硬件 2D Alpha 混合 Blitter DMA + 硬件 IEEE-754 FPU + 4 通道复音音频 + 双向 UDP/TCP Server/TCP Client 虚拟网卡硬件**（ZS-32 v12.0：**4 个独立 CPU/MMU/中断/调试核心 Core 0..3** + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 + 8 路硬件原子自旋锁 + **16MB 物理内存 / 8MB 2048 帧 PMM** + 4KB 硬件分页 MMU/W^X + **640×400×32bpp / 320×200×32bpp 双模式显示控制器** + **硬件 2D Alpha Blitter DMA** + 纯 Win32 Winsock2 UDP / TCP 监听 / **出站 TCP Client 网卡** + 4 通道复音合成器与示波器 + **4MB 块磁盘** + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.5 寄存器分配深度优化编译器 `zsc3`**（`R6..R10` 局部寄存器分配 + 寄存器直达窥孔融合 + 3 代 SHA-256 严格不动点）、**汇编器 `zsasm2`**（960 KB 源码缓冲）与 **自托管链接器 `zld`**，最终构建出拥有 **硬件级实时符号调试器 `ZeroDBG [USR]`（`SYS_PTRACE` 冻结/硬件单步/硬件断点/真 `.zexe` 符号 `FP` 栈回溯/崩溃事后分析）+ `ZeroAuth` 多用户安全体系（纯 ZLang FIPS 180-4 SHA-256 哈希 + ZeroFS UNIX `rwx` 内核强制访问控制 + 毛玻璃锁屏登录界面）+ 多库零拷贝共享库（`/lib/libzero.zso` + `/lib/libgl.zso` 3D 光栅化引擎）+ `ZeroWM 2.0` 透明合成桌面 + POSIX 信号 + `ZeroStore` + `ZeroBrowser 2.0`** 的完整操作系统 **ZeroOS 22.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v12.0 四核 SMP + 硬件单步/断点调试单元 + 640x400 + Alpha Blitter DMA + 16MB RAM + 4MB 磁盘 + FPU + UDP/TCP
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.5 寄存器分配器 + IEEE-754 FPU 全链路支持)
│   ├── compiler/           #   ZLang 4.5 寄存器分配优化编译器 zsc3.z (R6..R10 局部寄存器缓存 + 寄存器直达窥孔融合 + 浮点字面量)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，960 KB 源码缓冲，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 嵌入式函数符号表 + FPU, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 22.0 SDK (libzero_so.z 含 FIPS SHA-256 + libgl_so.z 3D 引擎 + ZeroFS UNIX rwx + SYS_PTRACE/ZeroAuth API)
├── kernel/                 # Layer 5: ZeroOS 22.0 四核对称 SMP 类 UNIX 微内核 (~208 KB, 68 条 ECALL 系统调用)
│   ├── boot.s              #   Core 0 (BSP) + Core 1/2/3 (AP1..3) 独立异常上下文、错峰时钟切片与按需/COW/硬件调试陷阱恢复
│   └── zeroos.z            #   SYS_PTRACE 调试与崩溃栈回溯 + ZeroAuth SHA-256/rwx ACL/毛玻璃锁屏 + 多库 .zso + ZeroWM 2.0 + [OS22] 20 应用菜单
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/调试/ZeroGL/商店/浏览器 2.0/设置/多线程/IDE/3 核光追/跑分/Web/音频生态
│   ├── win_apps/           #   运行在 Core 1..3 PRIV_USER W^X 沙箱中的窗口进程（单窗口最大 256 KB 步长安全画布）:
│   │                       #     zdbg(ZeroDBG: 实时冻结/硬件单步/硬件断点/寄存器变化高亮/53 指令反汇编/真 .zexe 符号调用栈/崩溃事后回溯),
│   │                       #     zgl3d(ZeroGL 3D: 双 .zso 共享库 + 3 核并行分块光栅化 + 32-bit Z-Buffer + 飞船/山脉地形 + Gouraud/纹理/线框),
│   │                       #     zstore(ZeroStore 联网软件商店), zbrowser(ZeroBrowser 2.0 图文/历史/滚动),
│   │                       #     wshell(支持 whoami/id/su/chmod/stat/passwd/lock/sha256/bt/zso/Ctrl+C/spin/sig/zpkg/theme/zget/clip/zip/|管道),
│   │                       #     wprocmon(4 核实时负载柱状图 C0..C3 + 每进程/线程实时 Core ID),
│   │                       #     zray(3 核真并行 FPU 3D 光追 + 分形), zbench(ZLang 4.5 跑分仪 ~2933),
│   │                       #     zsettings(主题/壁纸/init.sh 设置中心), wthread(3+1 跨核并行多线程 + 互斥锁),
│   │                       #     zide(ZIDE 4.0), zhttpd(640x400 ZeroVNC), wvmm, wshm, zsynth, zfiles, zscript, wpipe, wfork, wnet, w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编含 IEEE-754 FPU + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 15.0 (16MB 物理内存图 + 4MB ZeroFS 2.0 4096 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (全屏 ZLang IDE)
│   └── demos/              #   示例源码 (/src/demo_inc.z, /src/inc_math.z, /src/demo_bounce.z, /src/hello.zs 等)
├── tools/                  # 虚拟机内 4MB ZeroFS 2.0 树状镜像打包/权限设定/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 22.0 共 17 套 53 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 完整 ISA/HW-DBG/SYS_PTRACE/ZeroAuth SHA-256/UNIX rwx/多 .zso/libgl/ZeroWM 2.0/FPU/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 22.0 4 核高清桌面 (1280×800 Win32 窗口)
```

## ZeroOS 22.0 核心里程碑

1. **硬件级实时符号调试器 `ZeroDBG [USR]` + `SYS_PTRACE (67)`（[zsvm.c](vm/zsvm.c)、[zeroos.z](kernel/zeroos.z)、[win_dbg.z](apps/win_apps/win_dbg.z)）**
   - **ZS-32 v12.0 硬件调试单元**：为每个 CPU 核心新增 `MMIO_DBG_BP (0x3F01C0)` 硬件指令断点寄存器（触发 `cause=6` 断点陷阱）与 `MMIO_DBG_STEP (0x3F01C4)` 硬件单步寄存器（精确执行 1 条用户指令后触发 `cause=5` 单步陷阱，支持跳过当前断点单步/继续）。
   - **微内核 `SYS_PTRACE (67)` 与崩溃栈回溯**：支持 `PT_ATTACH`/`PT_STOP` 冻结目标进程至 `PROC_STOPPED`、`PT_STEP` 硬件单步、`PT_CONT` 继续运行、`PT_SETBP` 设置硬件断点、`PT_GETREGS` 读取全 16 寄存器与 4 级 `FP` 调用栈、`PT_PEEK` 跨页表安全读内存，以及任意进程触发 W^X/空指针硬件崩溃时自动捕获完整 `FP` 链事后栈回溯（`PT_LAST_CRASH`）。
   - **图形化 `ZERODBG [USR]`（`/bin/zdbg.app`，`[OS22]` 第 20 项）**：实时展示寄存器变化高亮、全部 53 条 ZS-32 指令反汇编、直接读取目标 `.zexe` 符号表解析出真实函数名调用栈（如 `#0 WG_PIXEL+70` → `#1 WG_CHAR+E0` → `#2 WG_TEXT+80` → `#3 MAIN+CC`）、栈内存 Hex Dump，以及一键 `[CR]` 查看崩溃事后符号栈回溯。
2. **`ZeroAuth` 多用户安全体系 + 纯 ZLang FIPS 180-4 SHA-256 + UNIX `rwx` 内核权限隔离（[libzero_so.z](sdk/libzero_so.z)、[fs.z](sdk/fs.z)、[zeroos.z](kernel/zeroos.z)、[win_shell.z](apps/win_apps/win_shell.z)）**
   - **真 FIPS 180-4 SHA-256**：纯 ZLang 无状态实现并导出至 `/lib/libzero.zso` Slot 8（`zso_sha256`，实测 `sha256 abc` 严格命中 NIST 标准向量 `BA7816BF8F01CFEA...`），同时内置于内核用于 `/etc/passwd` 加盐密码核验与修改。
   - **ZeroFS 2.0 UNIX `uid` + `rwx` 权限位**：复用 Inode `+60` 保留字零破坏扩展 `uid`（`root=0` / `zero=1000`）与 9 位 `rwxrwxrwx` 权限位，内核在 `SYS_FS_READ/WRITE/DELETE` 强制校验访问权限（非 `root` 读取 `0600` 文件 `/etc/secret.txt` 立即返回 `-2 / EACCES: PERMISSION DENIED!`），新增 `SYS_AUTH (64)`、`SYS_CHMOD (65)`、`SYS_FS_PERM (66)` 与 Shell `whoami`/`id`/`su`/`chmod`/`stat`/`passwd`/`lock`/`sha256`/`bt`。
   - **毛玻璃锁屏/登录界面**：点击底栏常驻 `[LCK]` 或 Shell 输入 `lock` 弹出全屏半透明毛玻璃登录框，支持 `ROOT (0)` / `ZERO (1000)` 切换、掩码口令输入、实时 SHA-256 核验（错密红字拦截，正密无缝解锁并切换桌面会话 UID）。
3. **53/53 全代际端到端自动化验收全绿**
   - 覆盖 OS 22.0（`ZeroDBG` 硬件单步/断点/崩溃符号回溯、`ZeroAuth` FIPS SHA-256 + `0600` `EACCES` 越权拦截 + `su root` 提权、毛玻璃锁屏错密拒绝与正密解锁）及 OS 21.0 ~ 6.0 全部 16 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 22.0 4 核高清桌面（点 [OS22] -> ZERODBG 调试进程，或点右下角 [LCK] 体验 SHA-256 锁屏！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 22.0 ~ 6.0 全套 17 组 53 项端到端自动化验收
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
- [ZS-32 v12.0 / ZeroOS 22.0 硬件调试单元、SYS_PTRACE、ZeroAuth SHA-256、UNIX rwx 权限、多共享库 .zso、libgl 3D 引擎、ZeroWM 2.0、四核对称 SMP、ZLang 4.5 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
