# ZeroStack (ZS-32 v8.0) & ZeroOS 12.0 — ZeroVNC 浏览器实时键鼠远程桌面 + POSIX 零拷贝共享内存 + 原生 LZ77 无损压缩

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP + 4 通道复音音频/示波器 + 虚拟 UDP/TCP 网卡硬件**（ZS-32 v8.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 8 路硬件原子自旋锁 + 8MB RAM + 4KB 硬件分页 MMU/W^X + 纯 Win32 Winsock2 UDP/TCP 虚拟网卡 + 4 通道方波/锯齿/三角/LFSR 噪声合成器与 64 点混合示波器 + 320×200×32bpp VRAM + 2MB 块磁盘 + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 3.5 自托管窥孔优化编译器 `zsc3`（Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`（调用图 DCE + `.zexe` + 符号表）**，最终构建出支持 **ZeroVNC 浏览器实时键鼠交互远程桌面 + POSIX 零拷贝跨进程共享内存 + 原生 LZ77 无损压缩 + 4 轨复音音频工作站 + 8 并发纯用户态 W^X 窗口** 的操作系统 **ZeroOS 12.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v8.0 双核 SMP + 4 通道复音音频 + UDP/TCP 虚拟网卡 (纯 C + Win32)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链
│   ├── compiler/           #   ZLang 3.5 窥孔优化编译器 zsc3.z (#define/#include + 强度削弱 + 分支融合)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 12.0 SDK (sys/gfx/gfx3d/audio 4轨BGM/lz77/fs/ui/os_api/win_gfx) + crt/
├── kernel/                 # Layer 5: ZeroOS 12.0 8 并发纯用户态类 UNIX 微内核 (~121 KB)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需/COW 缺页恢复与 SYS_EXEC EPC
│   └── zeroos.z            #   8 页表 + 8 窗口合成器 + [OS12] 菜单 + PMM/COW/SHM/UNIX/Pipe/VNC/4ChAudio
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/Web/音频/共享内存/脚本应用生态
│   ├── win_apps/           #   最多 8 个同时运行在 Core 1 PRIV_USER W^X 沙箱中的窗口进程:
│   │                       #     zhttpd(ZeroVNC 浏览器实时键鼠远程桌面与编译中心), wshm(POSIX 零拷贝共享画布),
│   │                       #     zsynth(4 轨复音合成器工作站+实时示波器+.zmod), zfiles(图形文件管理器+.zspr预览),
│   │                       #     zscript(ZeroScript REPL + 画布), wpipe + exec_worker, wfork(硬件 COW fork),
│   │                       #     wvmm(PMM 1024 帧位图), wprocmon, wshell(|管道+LZ77 zip/unzip), wnet(双机 UDP),
│   │                       #     w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编 + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 3.5 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/hello.zs, /src/demo_inc.z, /src/inc_math.z 等)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 12.0 共 23 项端到端验收 + 底层硬件测试)
├── docs/                   # 完整 ISA/MMU/PMM/COW/SHM/LZ77/ZeroVNC/4ChAudio/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 12.0 桌面
```

## ZeroOS 12.0 核心里程碑

1. **ZeroVNC 浏览器实时键鼠交互远程桌面（ZeroWeb 3.0，[win_httpd.z](apps/win_apps/win_httpd.z)）**
   - 微内核新增 `SYS_INPUT_INJ (45)`，支持 Core 1 用户态进程向 Core 0 桌面合成器安全注入远程鼠标点击/移动以及向焦点窗口键盘 FIFO 注入实时按键。
   - 纯用户态 **`HTTPD [USR]` (`/bin/zhttpd.app`)** 新增 `GET /api/click?x=<X>&y=<Y>`、`GET /api/type?text=<url_encoded>` 与零依赖 HTML5 交互画布：在宿主机浏览器直接点击画面操控桌面/按钮/应用、远程输入 Shell 命令，并开启 `[Live:ON]` 实时刷新 `/screen.bmp`！
2. **POSIX 零拷贝跨进程共享内存（`SYS_SHM_MAP (46)` / `SYS_SHM_INFO (47)`，[win_shm.z](apps/win_apps/win_shm.z)）**
   - 内核提供 4 段 × 16 KB（每段 4 个 4 KB PMM 物理页帧）共享内存段，直接映射到各独立 `PRIV_USER` W^X 进程页表的 `VA 0x00280000..0x0028FFFF`（共享可写、非 COW、集成 `pmm_refcnt` 引用计数，`fork` 保留共享属性，进程退出/exec/kill 零泄漏回收）。
   - 纯用户态双窗口演示 **`SHM WR [USR]` + `SHM RD [USR]` (`/bin/wshm.app`)** 实测 `PID 3` 与 `PID 4` 映射同一物理帧 `PA:0x429000`，零系统调用零拷贝 100% 像素级同步实时绘制。
3. **原生 LZ77 无损压缩与 CRC16 校验（[lz77.z](sdk/lz77.z) + Shell `zip`/`unzip`）**
   - 纯 ZLang 滑动窗口 LZ77（支持 RLE 重叠匹配 + 12 字节 `ZLZ1` 文件头 + 16 位完整性校验），接入 `wshell.app` 的 `zip <src> <dst.zlz>` 与 `unzip <src.zlz> <dst>` 命令，实测将 `/src/demo_plasma.z` 压至 **56%**（`1133 B -> 636 B`）、`/src/demo_inc.z` 压至 **57%**（`860 B -> 494 B`）并 100% 字节级无损还原。
4. **23/23 全代际端到端自动化验收全绿**
   - 覆盖 OS 12.0（ZeroVNC 浏览器远程点击+打字+LZ77+抓屏、POSIX 零拷贝 SHM 双进程同步、LZ77 基准校验）及 OS 11.0 ~ 6.0 全部 6 代历史回归测试。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 12.0 桌面（点 [OS12] -> HTTPD WEB 后浏览器打开 http://127.0.0.1:8080 直接用键鼠远程操作，或点 SHM 0-COPY -> +PEER 体验零拷贝共享画布！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 12.0 ~ 6.0 全套 23 项端到端自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os12.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os11.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os10.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os9.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os8.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os7.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os6.ps1
```

## 更多文档
- [ZS-32 v8.0 / ZeroOS 12.0 双核 SMP、ZeroVNC、POSIX SHM、LZ77、4 通道复音音频、8 并发 W^X 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
