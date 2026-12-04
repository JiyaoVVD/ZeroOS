# ZeroStack (ZS-32 v10.0) & ZeroOS 18.0 — 主题壁纸持久化引擎 + `/home/init.sh` 自启 + 图形设置中心 + `ZeroBrowser` + 多线程 + `ZIDE 4.0` 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP + 640×400 双模式高清显示 + 硬件 2D Blitter DMA + 硬件 IEEE-754 FPU + 4 通道复音音频 + 双向 UDP/TCP Server/TCP Client 虚拟网卡硬件**（ZS-32 v10.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 + 8 路硬件原子自旋锁 + **16MB 物理内存 / 8MB 2048 帧 PMM** + 4KB 硬件分页 MMU/W^X + **640×400×32bpp / 320×200×32bpp 双模式显示控制器** + **硬件 2D Blitter DMA** + 纯 Win32 Winsock2 UDP / TCP 监听 / **出站 TCP Client 网卡** + 4 通道复音合成器与示波器 + **4MB 块磁盘** + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.0 深度优化编译器 `zsc3`**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`**，最终构建出拥有 **实时可定制桌面主题/壁纸引擎 + 持久化 `/home/sys.cfg` 与 UNIX `/home/init.sh` 开机自启脚本 + 图形化设置中心 (`SETTINGS [USR]`) + 出站网页浏览器 (`ZeroBrowser`) + `zget` 联网下载编译闭环 + 原生共享页表用户态多线程 (`PThreads 3+1` + 内核互斥锁) + 高清窗口化 IDE (`ZIDE 4.0`) + 双虚拟桌面 + 步长安全缩放/最大化 + 全局剪贴板 + `640×400` ZeroVNC + 296×172 FPU 3D 光追/分形 + POSIX 零拷贝 SHM + LZ77 + 4 轨合成器** 的完整操作系统 **ZeroOS 18.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v10.0 硬件虚拟机 (640x400/320x200 + Blitter DMA + 16MB RAM + 4MB 磁盘 + SMP + FPU + UDP/TCP Server & Client)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.0 全链路支持 IEEE-754 FPU 与浮点字面量)
│   ├── compiler/           #   ZLang 4.0 深度优化编译器 zsc3.z (浮点字面量 + 4 行窥孔栈消除 + 常量折叠)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表 + FPU, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 18.0 SDK (双分辨率 gfx + Blitter DMA + 步长安全缩放 + 主题配置 + TCP Client + Thread/Mutex + 4MB ZeroFS) + crt/
├── kernel/                 # Layer 5: ZeroOS 18.0 640×400 高清类 UNIX 微内核 (~150 KB, 60 条 ECALL 系统调用)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需/COW 缺页恢复与 SYS_EXEC EPC
│   └── zeroos.z            #   3 套主题+3 种壁纸 + /home/sys.cfg & /home/init.sh + 8 页表 + 共享 PTBR 线程组 + [OS18] 17 应用菜单
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/设置中心/浏览器/多线程/IDE/光追/跑分/Web/音频/共享内存/脚本应用生态
│   ├── win_apps/           #   运行在 Core 1 PRIV_USER W^X 沙箱中的窗口进程（单窗口最大 256 KB 步长安全画布）:
│   │                       #     zsettings(图形化设置中心: 3 主题实时预览 + 3 壁纸 + 启动工作区 + /home/init.sh 复选框持久化),
│   │                       #     zbrowser(ZeroBrowser 出站 HTML 浏览器 + 可点击超链接 + 保存源码),
│   │                       #     wthread(3+1 共享 PTBR 并发多线程 + 3 轨并行画布 + 内核互斥锁 vs 竞态演示),
│   │                       #     zide(ZIDE 4.0 语法高亮窗口化 IDE，支持直接编辑 /home/init.sh 与一键机内编译运行),
│   │                       #     zray(高清 296x172 FPU 3D 光追 + 1x1 分形缩放), zhttpd(自适应 640x400 ZeroVNC),
│   │                       #     wvmm(8MB 2048 帧 64x32 PMM 位图), wprocmon(全 8 进程/线程双核监视器),
│   │                       #     wshell(可自适应缩放终端 + theme/zget/clip/paste + |管道 + LZ77 zip/unzip),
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
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 18.0 共 13 套 41 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 完整 ISA/Blitter/640x400/16MB/FPU/Themes+init.sh/TCP Client/Threads/Mutex/ZLang 4.0/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 18.0 高清桌面 (1280×800 Win32 窗口)
```

## ZeroOS 18.0 核心里程碑

1. **实时主题与壁纸引擎 + ZeroFS 2.0 持久化配置（[zeroos.z](kernel/zeroos.z)、[os_api.z](sdk/os_api.z)）**
   - 内核新增 `SYS_THEME_CFG (59)` 系统调用，支持实时无闪烁切换 3 套主题（`0=CYBER BLUE` 赛博蓝、`1=MATRIX GREEN` 黑客帝国绿、`2=SYNTHWAVE PURPLE` 蒸汽波紫，全桌面渐变、顶栏、侧边 Dock、开始菜单、状态栏与窗口标题栏联动换肤）和 3 种壁纸图案（`0=BLUEPRINT GRID` 经典网格、`1=MATRIX DOTS` 发光点阵、`2=RETRO HORIZON` 复古透视地平线 + 星空）。
   - 自动将配置持久化至 `/home/sys.cfg`（`theme=`、`grid=`、`ws=`），跨完整冷重启零丢失恢复。
2. **UNIX 风格开机自启脚本 `/home/init.sh`（[zeroos.z](kernel/zeroos.z)、[win_ide.z](apps/win_apps/win_ide.z)）**
   - 内核冷启动挂载 ZeroFS 2.0 后自动解析并执行 `/home/init.sh`，支持 `#` 注释与 `ws <1|2>`、`theme <0..2>`、`grid <0..2>`、`spawn <alias_or_path>`、`toast <msg>` 指令（默认启动 `procmon` + `bounce`）。
   - `ZIDE 4.0` 的 `[FILE]` 循环已内置 `/home/init.sh`，可直接可视化编辑开机脚本；Shell 新增 `theme <0|1|2> [grid]` 命令支持终端秒切并落盘。
3. **图形化设置中心 `SETTINGS [USR]`（[win_settings.z](apps/win_apps/win_settings.z)）**
   - 从 `[OS18]` 开始菜单（或 `spawn settings` / Web 控制台 `[+Cfg]`）打开：点击 3 张主题预览卡、3 种壁纸胶囊与 `WS1/WS2` 启动工作区即刻实时预览；勾选 `PROCMON`/`BOUNCE`/`SHELL`/`ZIDE`/`RAY3D`/`HTTPD` 复选框后点击 `[SAVE]`，一键同步写入 `/home/sys.cfg` 与 `/home/init.sh`。
4. **41/41 全代际端到端自动化验收全绿**
   - 覆盖 OS 18.0（图形设置中心实时换肤与落盘、零人工干预冷重启自动恢复 Matrix Green + Retro Horizon + 自启 `SHELL [USR]`、Shell `theme 2 1` 切换 Synthwave Purple + Dots）及 OS 17.0 ~ 6.0 全部 12 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 18.0 640×400 高清桌面（点 [OS18] -> SETTINGS 实时换肤/配置自启，或 +BRW/+THR/+IDE！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 18.0 ~ 6.0 全套 13 组 41 项端到端自动化验收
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
- [ZS-32 v10.0 / ZeroOS 18.0 主题壁纸持久化、/home/init.sh、640×400 高清显示、Blitter DMA、TCP Client、用户态多线程/互斥锁、16MB RAM、双核 SMP、IEEE-754 FPU 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
