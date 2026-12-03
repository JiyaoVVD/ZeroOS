# ZeroStack (ZS-32 v7.0) & ZeroOS 10.0 — 原生 HTTP Web 服务器（真浏览器直连！）+ 8 并发纯用户态 W^X 桌面 + 完整类 UNIX 全自举生态

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP + 虚拟 UDP/TCP 网卡硬件**（ZS-32 v7.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 8 路硬件原子自旋锁 + 8MB RAM + 4KB 硬件分页 MMU/W^X + 纯 Win32 Winsock2 UDP/TCP 虚拟网卡 + 320×200×32bpp VRAM + 2MB 块磁盘 + 鼠标键盘 + 芯片音频）出发，由 41 条手写机器码五级自举至 **ZLang 3.5 自托管窥孔优化编译器 `zsc3`（Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`（调用图 DCE + `.zexe` + 符号表）**，最终构建出支持 **真浏览器直连 HTTP/1.0 服务器 + 8 并发纯用户态 W^X 窗口 + 完整 UNIX 进程/内存原语** 的操作系统 **ZeroOS 10.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v7.0 双核 SMP + UDP/TCP 虚拟网卡硬件 (纯 C + Win32, 零依赖)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链
│   ├── compiler/           #   ZLang 3.5 窥孔优化编译器 zsc3.z (#define/#include + 强度削弱 + 分支融合)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 10.0 SDK (sys/gfx/gfx3d/audio/fs/ui/os_api/win_gfx) + crt/
├── kernel/                 # Layer 5: ZeroOS 10.0 8 并发纯用户态类 UNIX 微内核 (~113 KB)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需/COW 缺页恢复与 SYS_EXEC EPC
│   └── zeroos.z            #   8 页表 + 8 窗口合成器 + [OS10] 菜单 + PMM/COW/UNIX/Pipe/UDP/TCP
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/Web/脚本应用生态
│   ├── win_apps/           #   最多 8 个同时运行在 Core 1 PRIV_USER W^X 沙箱中的窗口进程:
│   │                       #     zhttpd(原生 HTTP/1.0 Web 服务器), zfiles(图形文件管理器+.zspr预览),
│   │                       #     zscript(ZeroScript 交互式脚本 REPL + 画布), wpipe + exec_worker,
│   │                       #     wfork(硬件 COW fork), wvmm(PMM 1024 帧位图), wprocmon, wshell(|管道),
│   │                       #     wnet(双机 UDP), w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D 射线投射 FPS 游戏
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编 + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 3.5 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/hello.zs, /src/demo_inc.z, /src/inc_math.z 等)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 10.0 共 17 项端到端验收 + 底层硬件测试)
├── docs/                   # 完整 ISA/MMU/PMM/COW/UNIX/ZeroNet/ZeroHTTP/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 10.0 桌面
```

## ZeroOS 10.0 核心里程碑

1. **ZeroHTTP 原生 Web 服务器（真浏览器直连 ZeroOS！[win_httpd.z](apps/win_apps/win_httpd.z)）**
   - [zsvm.c](vm/zsvm.c) v7.0 新增纯 Win32 Winsock2 非阻塞 TCP 监听虚拟网卡（`MMIO_TCP_STATUS/ADDR/LEN/CMD/PORT`，支持 `--http-port <port>`）；微内核封装 `SYS_TCP_LISTEN/POLL/RECV/SEND/CLOSE (37..41)`。
   - 纯用户态 W^X 进程 **`HTTPD [USR]` (`/bin/zhttpd.app`)** 实时响应宿主机浏览器或 `curl` 请求（默认 `http://127.0.0.1:8080`）：
     - `GET /`：实时动态生成暗黑赛博风 HTML 仪表盘（双核 SMP IRQ、1024 帧 PMM/按需分页/COW 状态、全量活动进程表及 ZeroFS 2.0 文件直链）；
     - `GET /api/stats`：实时输出标准 JSON 遥测数据；
     - `GET /fs/<path>`：直接读取 ZeroFS 2.0 磁盘文件并返回（如 `/fs/home/readme.txt`、`/fs/src/hello.zs`），未知路径规范返回 `404 Not Found`。
2. **8 并发纯用户态 W^X 进程 + `[OS10]` 统一启动菜单 + 窗口最小化/还原**
   - 进程与窗口槽由 4 翻倍至 **8 并发用户态进程**（`PT[0..7]` 32 KB + 8×64 KB 窗口帧缓冲 512 KB）；实测 8 个独立 W^X 窗口（`WPR` `WBO` `WSH` `W3D` `WNE` `ZFI` `ZSC` `WVM`）同时在 Core 1 运行仅消耗 **165/1024 物理页帧（660 KB）**。
   - 新增顶部 **`[OS10]` 9 应用悬浮启动菜单**、每窗口标题栏 **`[_]` 最小化按钮** 与任务栏 8 槽位点击最小化/还原切换（后台进程继续在 Core 1 运行）。
3. **17/17 全代际端到端自动化验收全绿**
   - 覆盖 OS 10.0（真实宿主机 HTTP 客户端直连 + 8 并发 + 最小化）、OS 9.0（UNIX `fork+exec+pipe+waitpid` + Shell `|` + ZeroScript + 文件浏览器）、OS 8.0（硬件 COW `fork()`）、OS 7.0（动态 PMM + 按需分页 + 机内 `#include`）、OS 6.0（真实双机 UDP 传文件 + Zero3D FPS）。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 10.0 桌面（点击左上角 [OS10] -> HTTPD WEB，然后用本机浏览器访问 http://127.0.0.1:8080 ！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 10.0 ~ 6.0 全套 17 项端到端自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os10.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os9.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os8.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os7.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os6.ps1
```

## 更多文档
- [ZS-32 v7.0 / ZeroOS 10.0 双核 SMP、Virtual TCP NIC、8 并发 W^X、UNIX 进程/管道、COW fork() 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
