# ZeroStack (ZS-32 v8.0) & ZeroOS 11.0 — 4 通道硬件复音音频工作站 + ZeroWeb 2.0 双向远程桌面与编译控制中心

**ZeroStack** 是一个完全从零造轮子、零第三方库、零现成代码的垂直自举计算机生态：从自定义 32 位 **双核 SMP + 4 通道复音音频/示波器 + 虚拟 UDP/TCP 网卡硬件**（ZS-32 v8.0：Core 0 + Core 1 独立寄存器/MMU/中断 + 8 路硬件原子自旋锁 + 8MB RAM + 4KB 硬件分页 MMU/W^X + 纯 Win32 Winsock2 UDP/TCP 虚拟网卡 + 4 通道方波/锯齿/三角/LFSR 噪声合成器与 64 点混合示波器 + 320×200×32bpp VRAM + 2MB 块磁盘 + 鼠标键盘）出发，由 41 条手写机器码五级自举至 **ZLang 3.5 自托管窥孔优化编译器 `zsc3`（Gen2==Gen3 SHA-256 定点自举）**、**汇编器 `zsasm2`** 与 **自托管链接器 `zld`（调用图 DCE + `.zexe` + 符号表）**，最终构建出支持 **4 轨复音音序器工作站 + ZeroWeb 2.0 双向远程控制/实时 `/screen.bmp` 远程桌面 + 8 并发纯用户态 W^X 窗口 + 完整 UNIX 进程/内存原语** 的操作系统 **ZeroOS 11.0**。

## 工程化目录结构

```
ZeroStack/
├── vm/                     # Layer 0: ZS-32 v8.0 双核 SMP + 4 通道复音音频 + UDP/TCP 虚拟网卡 (纯 C + Win32)
├── bootstrap/              # Layer 1-4: 原始自举链 (hex0 -> asm0 -> zsasm -> zsc -> zsc2)
├── toolchain/              # Layer 4b: 生产级自托管工具链
│   ├── compiler/           #   ZLang 3.5 窥孔优化编译器 zsc3.z (#define/#include + 强度削弱 + 分支融合)
│   ├── assembler/          #   ZLang 托管汇编器 zsasm2.z (位级一致校验)
│   └── linker/             #   ZLang 自托管链接器 zld.z (DCE + .zexe + 符号表, 含 /sys/zld.tool)
├── sdk/                    # ZeroOS 11.0 SDK (sys/gfx/gfx3d/audio 4轨BGM/fs/ui/os_api/win_gfx) + crt/
├── kernel/                 # Layer 5: ZeroOS 11.0 8 并发纯用户态类 UNIX 微内核 (~116 KB)
│   ├── boot.s              #   Core 0 / Core 1 异常上下文、可重入按需/COW 缺页恢复与 SYS_EXEC EPC
│   └── zeroos.z            #   8 页表 + 8 窗口合成器 + [OS11] 菜单 + PMM/COW/UNIX/Pipe/UDP/TCP/4ChAudio/FB
├── apps/                   # Layer 6: 纯用户态 W^X 窗口进程与 2D/3D/Web/音频/脚本应用生态
│   ├── win_apps/           #   最多 8 个同时运行在 Core 1 PRIV_USER W^X 沙箱中的窗口进程:
│   │                       #     zsynth(4 轨复音合成器工作站+实时示波器+.zmod), zhttpd(ZeroWeb 2.0 远程桌面与控制中心),
│   │                       #     zfiles(图形文件管理器+.zspr预览), zscript(ZeroScript REPL + 画布), wpipe + exec_worker,
│   │                       #     wfork(硬件 COW fork), wvmm(PMM 1024 帧位图), wprocmon, wshell(|管道),
│   │                       #     wnet(双机 UDP), w3d, wpaint, wipc, wbounce, wwave, wplasma, wfault, wwxfault
│   ├── zero3d/             #   CYBERMAZE 3D: 全屏 320x200 第一人称纹理 3D FPS + 4 轨赛博朋克 BGM
│   ├── zdb/                #   ZDB 3.5 (.zexe 符号反汇编 + PCB + W^X 硬件页表检查)
│   ├── sysmon/             #   SysMon 4.0 (8MB RAM + ZeroFS 2.0 块位图与 Inode 树)
│   ├── star_vanguard/      #   Star Vanguard 纵向弹幕射击游戏 (/assets/*.zspr + 4 轨太空街机 BGM)
│   ├── spredit/            #   Sprite Editor (.zspr 像素画编辑器)
│   ├── codeedit/           #   Code Studio (机内 ZLang 3.5 IDE + zsc3/zld 编译)
│   └── demos/              #   示例源码 (/src/hello.zs, /src/demo_inc.z, /src/inc_math.z 等)
├── tools/                  # 虚拟机内 ZeroFS 2.0 树状镜像打包/读取与精灵初始化工具
├── tests/                  # 全链路自动化测试 (OS 6.0 ~ 11.0 共 20 项端到端验收 + 底层硬件测试)
├── docs/                   # 完整 ISA/MMU/PMM/COW/UNIX/ZeroNet/ZeroWeb 2.0/4ChAudio/ZeroFS 2.0 规范文档
├── build.ps1               # 一键 7 阶段全量自举构建流水线 (输出至 build/)
└── boot_zeroos.bat         # 一键启动 ZeroOS 11.0 桌面
```

## ZeroOS 11.0 核心里程碑

1. **ZeroSynth 4 通道硬件复音音频 + 赛博朋克音序器工作站（[win_synth.z](apps/win_apps/win_synth.z)）**
   - [zsvm.c](vm/zsvm.c) v8.0 音频硬件由单声道升级为 **4 路独立复音通道**（`Ch0` 兼容 `0x003F0040/44`，`Ch1..3` 位于 `0x003F0140..54`），支持 **方波 / 锯齿波 / LFSR 噪声 / 三角波** 混音，并新增 64 点实时硬件混音示波器读回寄存器（`MMIO_AUD_WAVE_IDX = 0x003F0158`，GUI 与 `--headless` 下均实时刷新）；内核封装 `SYS_AUDIO_CH (42)` 与 `SYS_AUDIO_SCOPE (43)`。
   - 纯用户态 W^X 工作站 **`SYNTH [USR]` (`/bin/zsynth.app`)** 集成实时 64 点硬件混音示波器、4 轨×16 步可点击霓虹音序器矩阵（`SQ`/`TR`/`SW`/`NS` + 独立静音 + 4 声部动态 VU 指示灯）与 `/assets/cyber.zmod`（72 B）ZeroFS 2.0 持久化存读。
   - [sdk/audio.z](sdk/audio.z) 新增 4 轨游戏 BGM 引擎（Ch1 三角琶音 + Ch2 锯齿低音 + Ch3 噪声鼓组，Ch0 独立保留给音效），已原生接入 **CYBERMAZE 3D** 与 **Star Vanguard**。
2. **ZeroWeb 2.0 双向 Web 控制中心 + 实时 `/screen.bmp` 远程桌面（[win_httpd.z](apps/win_apps/win_httpd.z)）**
   - 内核新增 `SYS_FB_ROW (44)`，将 `320×200×32bpp` VRAM 按行安全打包为 24-bit BGR（960 B/行）并拷贝至用户态。
   - 纯用户态 W^X 进程 **`HTTPD [USR]` (`/bin/zhttpd.app`)** 升级为双向远程控制系统：
     - `GET /screen.bmp`：以 4 行（3840 B）流式分块直出完整 `192,054 B` 实时 320×200×24bpp 桌面图像，浏览器首页 `GET /` 内嵌 `<img src="/screen.bmp">` 实时观看 ZeroOS 桌面；
     - `GET /api/spawn?app=<name>` / `GET /api/kill?pid=<N>`：从宿主机浏览器远程启动或终止 Core 1 用户态 W^X 进程；
     - `GET /api/write?path=<p>&data=<url_encoded>`：从浏览器远程写入 ZeroFS 2.0 文件；
     - `GET /api/build?src=<s>&out=<o>`：通过 HTTP 远程触发机内自托管 `/sys/zsc3.tool -> /sys/zld.tool` 编译生成 `.zexe`！
3. **20/20 全代际端到端自动化验收全绿**
   - 覆盖 OS 11.0（4 通道复音示波器 + `.zmod` 持久化 + 浏览器真实 HTTP 拉取 `/screen.bmp` + 远程 spawn/write/build/kill + 3D 游戏 BGM）及 OS 10.0 ~ 6.0 全部历史回归套件。

## 快速开始

```powershell
# 1. 一键 7 阶段全量自举构建（生成 build/zsvm.exe, build/zeroos.rom, build/zeroos.img）
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\build.ps1

# 2. 启动 ZeroOS 11.0 桌面（点击 [OS11] -> SYNTH 4CH 听 4 轨合成器，或 HTTPD WEB 后浏览器打开 http://127.0.0.1:8080 远程控制！）
D:\ZeroStack\boot_zeroos.bat

# 3. 运行 ZeroOS 11.0 ~ 6.0 全套 20 项端到端自动化验收
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os11.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os10.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os9.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os8.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os7.ps1
powershell -ExecutionPolicy Bypass -File D:\ZeroStack\tests\verify_os6.ps1
```

## 更多文档
- [ZS-32 v8.0 / ZeroOS 11.0 双核 SMP、4 通道复音音频、ZeroWeb 2.0、8 并发 W^X、UNIX 进程/管道、COW fork() 与 ZeroFS 2.0 完整规范](docs/ISA_SPEC.md)
