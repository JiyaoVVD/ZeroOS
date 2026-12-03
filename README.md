# ZeroStack (ZS-32 v10.0) & ZeroOS 16.0 — 高清窗口化机内 IDE (`ZIDE 4.0`) + 多虚拟桌面/拖拽缩放/全局剪贴板 + `640×400` 16MB 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP + 640×400 双模式高清显示 + 硬件 2D Blitter DMA + 硬件 IEEE-754 FPU + 4 通道复音音频 + 虚拟 UDP/TCP 网卡硬件**（ZS-32 v10.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 53 条 ISA 指令含 `Zfinx` 风格硬件单精度浮点 + 8 路硬件原子自旋锁 + **16MB 物理内存 / 8MB 2048 帧 PMM** + 4KB 硬件分页 MMU/W^X + **640×400×32bpp / 320×200×32bpp 双模式显示控制器** + **硬件 2D Blitter DMA** + 纯 Win32 Winsock2 UDP/TCP 虚拟网卡 + 4 通道复音合成器与示波器 + **4MB 块磁盘** + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 4.0 深度优化编译器 `zsc3`（原生浮点字面量 `3.14f` + 4 行窥孔优化 + Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`**，最终构建出拥有 **高清语法高亮窗口化 IDE (`ZIDE 4.0`) + 双虚拟桌面 (`WS1/WS2`) + 窗口自由拖拽缩放与最大化 + 全局跨窗口剪贴板 (`SYS_CLIP`) + 640×400 ZeroVNC 远程桌面 + 296×172 FPU 3D 光追/分形 + 8MB PMM + POSIX 零拷贝共享内存 + LZ77 + 4 轨合成器** 的完整操作系统 **ZeroOS 16.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v10.0 硬件虚拟机 (640x400/320x200 双模式显示 + Blitter DMA + 16MB RAM + 4MB 磁盘 + SMP + FPU + 音频 + 网卡)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链 (ZLang 4.0 全链路支持 IEEE-754 FPU 与浮点字面量)
│   ├── compiler/           #   ZLang 4.0 深度优化编译器 zsc3.z (浮点字面量 + 4 行窥孔栈消除 + 常量折叠)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (53 条指令含 FPU，位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表 + FPU, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 16.0 SDK (动态双分辨率 gfx + Blitter DMA + 自动重绘尺寸 win_gfx + 剪贴板/显示 API + 4MB ZeroFS) + crt/
├── kernel/                 # Layer 5: ZeroOS 16.0 640×400 高清 8 并发类 UNIX 微内核 (~132 KB)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需/COW 缺页恢复与 SYS_EXEC EPC
│   └── zeroos.z            #   8 页表 + 8×256KB 窗口合成器 + 双虚拟桌面 WS1/WS2 + 窗口缩放/最大化 + 全局剪贴板 + [OS16] 14 应用菜单
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/IDE/光追/跑分/Web/音频/共享内存/脚本应用生态
│   ├── win_apps/           #   最多 8 个同时运行在 Core 1 PRIV_USER W^X 沙箱中的窗口进程（单窗口最大 256 KB 画布）:
│   │                       #     zide(ZIDE 4.0 语法高亮窗口化 IDE + 一键机内编译并排运行 + 剪贴板),
│   │                       #     zray(高清 296x172 FPU 3D 光追 + 1x1 分形缩放), zhttpd(自适应 640x400 ZeroVNC),
│   │                       #     wvmm(8MB 2048 帧 64x32 PMM 位图), wprocmon(232x132 全 8 进程双核监视器),
│   │                       #     wshell(可自适应缩放终端 + clip/paste/Ctrl+V + |管道 + LZ77 zip/unzip),
│   │                       #     zbench(硬件基准跑分仪), wshm(POSIX 零拷贝共享画布), zsynth(4 轨复音合成器),
│   │                       #     zfiles(图形文件管理器), zscript(ZeroScript REPL), wpipe, wfork, wnet,
│   │                       #     w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM (自动模式切换)
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编含 IEEE-754 FPU + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 15.0 (16MB 物理内存图 + 4MB ZeroFS 2.0 4096 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (全屏 ZLang IDE)
│   └── demos/              #   示例源码 (/src/demo_inc.z, /src/inc_math.z, /src/demo_bounce.z, /src/hello.zs 等)
├── tools/                  # 虚拟机内 4MB ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 16.0 共 11 套 35 项端到端验收 + FPU/SMP/MMU/NIC 底层测试)
├── docs/                   # 完整 ISA/Blitter/640x400/16MB/FPU/ZLang 4.0/Workspaces/Clipboard/ZeroVNC/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 16.0 高清桌面 (1280×800 Win32 窗口)
```

## ZeroOS 16.0 核心里程碑

1. **高清窗口化机内自托管 IDE（`ZIDE 4.0 [USR]` / `/bin/zide.app`，[win_ide.z](apps/win_apps/win_ide.z)）**
   - 运行在 Core 1 纯用户态 W^X 沙箱中的多行代码编辑器（默认 `328×196`，支持自由缩放/最大化自适应行列数；64 行 × 124 列缓冲按需分页）。
   - **实时 ZLang 4.0 语法高亮**：注释（绿）、`#include/#define`（品红）、关键字（青）、SDK/FPU 函数（亮绿）、字符串（橙）、数字/浮点字面量（黄）+ 双位行号槽 + 光标点击定位。
   - **真·同屏编写 → 编译 → 运行闭环**：点击 `[FILE]` 切换 `/src/*.z`，`[SAVE]` 写入 ZeroFS 2.0，`[BLD]` / `F5` 调用机内 `/sys/zsc3.tool + /sys/zld.tool` 编译为 `/bin/ide_out.app`，`[RUN]` 直接在同屏无重叠象限拉起新编译的 W^X 窗口进程（与 `PROCMON`、`BOUNCE`、`SHELL`、`ZIDE` 五窗并行）。
2. **现代桌面交互体系（[zeroos.z](kernel/zeroos.z)、[win_gfx.z](sdk/win_gfx.z)、[win_shell.z](apps/win_apps/win_shell.z)）**
   - **动态窗口缩放与一键最大化（`[^]` / `[v]` + 右下角 8×8 拖拽手柄）**：自动按 `256 KB`（`65,000 px`）画布上限约束尺寸，并通过 `SYS_WIN_POLL` bit 16 实时通知用户态 `wg_poll()` 自动同步 `(wg_w, wg_h)` 重排界面。
   - **全局跨窗口剪贴板（`SYS_CLIP_SET = 49` / `SYS_CLIP_GET = 50`）**：256 B 内核剪贴板，`ZIDE` 支持 `[CPY]`/`[PST]` 与 `Ctrl+C`/`Ctrl+V`，`SHELL` 支持 `clip <文本>`、`paste` 与 `Ctrl+V`，底部状态栏实时显示 `CLIP:xxB`。
   - **双虚拟桌面工作区（任务栏 `[W1]` / `[W2]`）**：各工作区独立过滤合成与任务栏标签，后台工作区的进程仍在 Core 1 抢占式并行运行，随时一键无缝切换。
3. **35/35 全代际端到端自动化验收全绿**
   - 覆盖 OS 16.0（`ZIDE 4.0` 语法高亮 + 机内编译并排运行 + `ZIDE <-> SHELL` 双向剪贴板 + `SHELL` 一键最大化 `340×190` + `[W2]` 独立工作区零串扰渲染 `RAY3D`）及 OS 15.0 ~ 6.0 全部 10 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 16.0 640×400 高清桌面（点左侧 +IDE 写代码一键编译运行，或点顶部 W1/W2 切换工作区！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 16.0 ~ 6.0 全套 11 组 35 项端到端自动化验收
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
- [ZS-32 v10.0 / ZeroOS 16.0 640×400 高清显示、Blitter DMA、16MB RAM、双核 SMP、IEEE-754 FPU、ZLang 4.0、ZIDE、Workspaces、Clipboard 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
