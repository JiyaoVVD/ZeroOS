# ZeroOS 26.0 应用架构与用户态运行时实现设计（Host Design Doc）

> 面向系统与应用开发者的工程架构文档（截至 **Release 46**）。  
> 用户侧操作与命令手册请参见虚拟机镜像内的 `/docs/APPS_MANUAL.md`。

---

## 1. 应用与内核彻底解耦规范（Release 33 ~ 35）

- **独立目录结构**：所有活跃应用统一组织在 `apps/<name>/` 下（虚拟机对应 `/src/apps/<name>/`），早期基线原型与压测 demo 统一归档至 `apps/legacy/`：
  ```text
  apps/<name>/
    main.z         # 应用入口与 UI/事件循环
    mod_*.z        # 可选：ZLang 7.0+ 独立命名空间业务模块（module <name>）
    app.desktop    # 声明式启动清单（同步部署至 /etc/apps/<name>.desktop）
  ```
- **零内核修改接入流程**：新增独立应用只需编译输出 `/bin/<name>.app` 并写入 `/etc/apps/<name>.desktop`（含 `exec`、`x/y/w/h`、`accent`、`title`、`name`），**无需修改或重编内核 1 个字节**，即可被 `AURA 5.0 HORIZON` 自动扫描发现并启动。
- **宿主/镜像同步链路**：[sync_from_iso.ps1](file:///D:/ZeroStack/tools/sync_from_iso.ps1) 将镜像 `/src/` 下的内核、工具链、SDK、应用目录与测试源码单向导出到宿主机 Git 仓库存档，同时跳过已归档的旧目录。

---

## 2. 核心用户态运行时与平台子系统实现总览

### A. 开发、构建与治理生态
| 子系统 | 源码目录 / SDK | 关键实现架构 | CLI 验证 |
| :--- | :--- | :--- | :--- |
| **`ATLAS AppHub`** | `apps/atlas/` + `sdk/atlas_v2.z` | Kahn 拓扑依赖求解、版本约束冲突拦截、纯 ZLang FIPS 180-4 SHA-256 `/etc/atlas.lock` 审计、`/var/atlas/rollback/` 原子回滚，融合 `mod_desktop.z` `.desktop` 扫描器 | `tests/isolated/test_atlas2.z` |
| **`FOUNDRY`** | `apps/foundry/` + `sdk/foundry_ci.z` | `/etc/foundry.cfg` DAG 依赖图 + FNV-1a 内容哈希缓存与精准脏传递重编 + 6/6 生态回归矩阵 | `tools/guest/foundry.z` |
| **`CRONOS`** | `apps/cronos/` + `sdk/cronos_svc.z` | 解析 `/etc/cronos.d/*.svc` 拓扑启动、同步 `/proc/procs`、崩溃退避自愈看门狗与 `/var/log/journal.log` 结构化日志 | `tests/isolated/test_cronos.z` |
| **`LUMEN`** | `apps/lumen/` + `sdk/lumen_prof.z` | 解析 `ZLang 6.0` 导出的 `.zsym` 符号表，基于硬件周期采样渲染水平火焰图并将裸 PC 反解为 `func() :line` 调用栈 | `tests/isolated/test_zlang60.z` |
| **`HELIOS System Map`** | `apps/helios/` | 读取 `/proc/modules` 与 `ZSO 2.0` 物理页映射，可视化呈现 256 KB 内核 ROM 瘦身余量与共享库映射 | `tests/isolated/test_helios.z` |
| **`SENTINEL`** | `apps/sentinel/` | `module sentinel` 解析内核 `/proc/trace` 64 槽事件环、PID 过滤与 4 档延迟直方图 / `P50-P95-P99` 估算 | `tests/isolated/test_sentinel.z` |
| **`POLARIS Shell 2.0`** | `apps/shell/` | `module polaris` 乒乓缓冲多级管道 `\|`、`>`/`>>` 重定向、`$VAR` 环境变量表与 `for`/`if` 批处理解释器 | `tests/isolated/test_polaris.z` |
| **`CODEX IDE 2.0`** | `apps/ide/` | `module codex` 4 标签真实源码/文档加载、7 色 `ZLang 10.0` 实时词法语法着色、侧栏项目树与括号平衡静态诊断器 | `tests/isolated/test_codex.z` |
| **`VERITAS`** | `apps/veritas/` | `module veritas` 多策略变异 Fuzzer、2,000+ 组 `RELIC`/`BOREALIS` 往返属性轰炸、隐藏 Bug 猎杀与二分/单字节 Delta Shrinking（`31B → 4B`） | `tests/isolated/test_veritas.z` |
| **`CONDUCTOR`** | `apps/conductor/` | `module conductor` 声明式菱形 DAG（`/etc/conductor/nightly.dag`）、Kahn 拓扑检测、持久化检查点 `/var/conductor/state.chk` 零重跑断点续跑与跨模块 `photon::aa_line` 拓扑图 | `tests/isolated/test_conductor.z` |
| **`RUNE`** | `apps/rune/` | `module rune` Thompson NFA 线性时间 $O(N\cdot M)$ 正则编译器（支持 `{N}`/`[a-z]`/`\|`/`()`/`^$`，免疫 ReDoS）与 RFC 3629 UTF-8 1~4 字节编解码及非法序列拦截 `-31` | `tests/isolated/test_rune.z` |
| **`MIRAGE`** | `apps/mirage/` | `module mirage` RFC 1071 IPv4 校验和、CIDR 最长前缀匹配（LPM）路由表、五元组状态防火墙（`conntrack` + 扫描/黑名单 `DROP`）与令牌桶限流 QoS | `tests/isolated/test_mirage.z` |
| **`AETHER`** | `apps/aether/` | `module aether` 3 分区持久化追加日志 `/var/aether/topic.log`、双消费者组独立 Offset/Lag（`/var/aether/offsets.chk`）、Offset 0 全量回放与非阻塞毒丸 DLQ 隔离 | `tests/isolated/test_aether.z` |
| **`VULCAN`** | `apps/vulcan/` | `module vulcan` 声明式容器配额 `/etc/vulcan/containers.ctr`、CPU 配额节流（`THROTTLED`）、内存硬上限 OOM 熔断（`-88`）、I/O 限额（`-89`）与 `/var/log/vulcan_cgroups.log` | `tests/isolated/test_vulcan.z` |
| **`LATTICE`** | `apps/lattice/` | `module lattice` 属性图持久化 `/var/lattice/graph.ltc`、Dijkstra 最短路径（`0→2→1→3→5=11ms`）、20 轮 PageRank、DFS 环路检测与跨模块 `photon::aa_line` 拓扑图 | `tests/isolated/test_lattice.z` |
| **`CIPHER`** | `apps/cipher/` | `module cipher` 大素数防溢出模幂 Diffie-Hellman 公开信道密钥协商、HKDF-SHA256、前向保密棘轮（`K0→K1`）与 Eve/旧密钥拦截（`-41/-42`） | `tests/isolated/test_cipher.z` |
| **`PACK`** | `apps/pack/` | `module pack` Protobuf 级 TLV/ZigZag Varint 二进制序列化（`-69%` 体积 / `1.7x` 加速）、嵌套消息、IEEE CRC32 校验（`-51`）与 `v2→v1` 未知字段跳过 | `tests/isolated/test_pack.z` |

### B. 存储、通信、脚本与计算引擎
| 子系统 | 源码目录 / SDK | 关键实现架构 | CLI 验证 |
| :--- | :--- | :--- | :--- |
| **`STRATA Data Studio`** | `apps/strata2/` + `sdk/strata_db.z` | Order-4 B-Tree + WAL 崩溃恢复 SQL 引擎 + `mod_lsm.z`（MemTable→L0/L1 SSTable Compaction `-50%` 回收、墓碑清理与 256-bit 双哈希 Bloom Filter 零磁盘负查拦截） | `test_strata2.z` / `test_lsm.z` |
| **`RELIC`** | `apps/relic/` | `module relic` 无损块级 RLE/LZ 压缩 + 派生 Keystream 静态加密（0 明文泄露）+ FNV-1a 内容寻址 CoW 块去重池 + 快照回滚（`/var/relic/vault.rlc`） | `tests/isolated/test_relic.z` |
| **`QUORUM Distributed Suite`** | `apps/quorum/` + `sdk/quorum_mesh.z` | Encrypt-then-MAC（HMAC-SHA256）+ 3 节点 Raft-lite 强一致故障切换 + `mod_crdt.z`（3 副本 G-Counter / LWW-Set / LWW-Reg 离线合并，数学实证交换/结合/幂等律 100% 收敛） | `test_quorum.z` / `test_crdt.z` |
| **`MERIDIAN Net Gateway`** | `apps/meridian/` | `module meridian` HTTP/1.1 + JSON + Bearer 401 鉴权 + `mod_lb.z`（128 虚节点一致性哈希环 `33% vs 73%` 低抖动 + 三态熔断器 `CLOSED→OPEN(-61)→HALF→CLOSED`） | `test_meridian2.z` / `test_lb.z` |
| **`VALENCE`** | `apps/valence/` + `sdk/valence_vm.z` | `.val` 递归下降编译器、15 指令栈式沙箱 VM、指令级确定性 Gas 熔断器（`-7`）与 FNV-1a 运行期热重载 | `tests/isolated/test_valence.z` |
| **`CORTEX`** | `apps/cortex/` | `module cortex` 直调 Ring3 `HCR-003` 128-bit `VDOT4` 指令实现 `4.34x` FP32 GEMM、微型 MLP（`8→8→4`）与持久化向量库 `/var/cortex/docs.vec` 余弦 Top-K 检索 | `tests/isolated/test_cortex.z` |
| **`ORION`** | `apps/orion/` | `module orion` 128 槽状态机协程池、4-Worker Chase-Lev Work-Stealing 双端队列、有界 MPSC Channel（`cap=8` 背压）与协作式 Timer | `tests/isolated/test_orion.z` |
| **`HELIX`** | `apps/helix/` | `module helix` 小写归一化分词、1024 槽持久化倒排索引 `/var/helix/index.hlx`、整型定点 BM25 相关性排序与 `153x`+ 加速检索 | `tests/isolated/test_helix.z` |
| **`SOLARIS`** | `apps/solaris/` | `module solaris` 4 阶段 MapReduce（`Split(4)→Map(M0..M3)→Hash Shuffle(R0/R1)→Reduce`）、故障节点 `M2` 容错迁移重算（0 diff）与 `/var/solaris/mr_out.txt` 持久化 | `tests/isolated/test_solaris.z` |
| **`BOREALIS`** | `apps/borealis/` | `module borealis` Gorilla-lite Delta-of-Delta + ZigZag Varint 无损压缩（`71%` 节省，`/var/borealis/metrics.tsdb`）、Z-Score 异常峰值告警与跨模块复用 `photon::aa_line` 折线图 | `tests/isolated/test_borealis.z` |

### C. UI、图形与多媒体生态
| 子系统 | 源码目录 / SDK | 关键实现架构 | CLI 验证 |
| :--- | :--- | :--- | :--- |
| **`CANVAS` (`libui 2.0`)** | `apps/canvas/` + `sdk/canvas_ui.z` | 7 类声明式组件节点、递归 FlexBox 自动布局引擎、Dark Neon / Frost Light 双主题 Design Token 与 FNV-1a 脏矩形 Diffing（98% 像素节省） | `tests/isolated/test_canvas.z` |
| **`PHOTON`** | `apps/photon/` | `module photon` Xiaolin Wu 亚像素抗锯齿线段、三次贝塞尔曲线、整型 SDF 抗锯齿环形仪表盘与阻尼谐振子弹簧物理求解器 | `tests/isolated/test_photon.z` |
| **`TESSERA`** | `apps/tessera/` | `module tessera` 24-bit BMP 编解码（直读 `/home/prism.bmp`、导出 `/tmp/prism_sobel.bmp`）、3×3 空间卷积（Sobel / Gaussian / Sharpen）与 16-Bin RGB 直方图 | `tests/isolated/test_tessera.z` |
| **`ECHO`** | `apps/echo/` | `module echo` 64 点 Radix-2 Cooley-Tukey FFT（Q10 定点 6 级蝶形）、7-Tap 线性相位 FIR 低通滤波（`-96%` 噪声衰减 / `+27 dB` SNR 提升）与跨模块 `PHOTON` 双示波器 | `tests/isolated/test_echo.z` |
| **`PRISM` / `NEBULA` / `TITAN` / `KINETIC`** | `apps/{prism,nebula,titan,kinetic}/` | 分别基于 `HCR-003` 128-bit SIMD（光追 `1.53x`、N-Body `1.78x`）与 `HCR-008` GPU3D 硬件 Z-Buffer（576 三角形环面与 3D 迷宫） | 实机 720p 渲染验真 |
| **`SYMPHONY` / `SPECTRUM` / `ORACLE` / `LEDGER` / `CHRONICLE`** | `apps/{symphony,spectrum,oracle,ledger,chronicle}/` | 分别覆盖 `HCR-004` 8 通道 FM/DSP 音频与剪贴板、`HCR-007` PNG/JPEG 图库、云端 AI 助手、电子表格与 `SYS_GLYPH` 视网膜 Markdown 阅读器 | 实机 720p 渲染验真 |


---

## 五、CODEX IDE 3.0 实时编辑与一键构建诊断（Release 70）

- **源码路径**：`apps/ide/mod_codex.z` + `apps/ide/main.z` → `/bin/zide.app`（`49,810 B`）。
- **编辑内核**：内存源码缓冲区 + 行偏移索引重建，支持鼠标点击定位 `(cur_line, cur_col)`、实时字符插入 / `Backspace` 删字与行合并 / `Enter` 拆行 / `Tab` 缩进及 `ZLang 12.0` 关键字与 `->` 运算符语法高亮。
- **保存与构建闭环**：通过纯 Ring3 `os_fs_write()` 实现 `SAVE`（`Ctrl+S`）落盘至 ZeroFS（默认可编辑页 `/home/hello.z` 可由 `ZLang 12.0` 实编为 `/home/hello.rom`），`BUILD` 按钮执行词法/括号/引号/符号闭环诊断并实时在底部状态栏输出绿显 `BUILD OK` 或红显精确行号错误。
- **E2E 验证**：`tests/isolated/test_codex3.z`（插入/拆行/退格、保存、合法代码与注入语法错误检出全部 PASS）。


---

## 六、POLARIS Shell 3.0 真交互终端控制台（Release 72）

- **源码路径**：`apps/shell/mod_polaris.z` + `apps/shell/main.z` → `/bin/wshell.app`（`52,519 B`）。
- **交互与桌面融合**：全面接入 `AURA 5.1` `ui_poll_event(&uev)`（零手写位掩码）与 `/dev/clip`，提供 32 行回滚缓冲与 `uev.wheel` 滚轮翻阅，顶部集成 `HIST^`/`HISTv`/`TAB`/`PASTE`/`CLR` 交互按钮及 `Ctrl+P/N`、`Tab`、`Ctrl+V`、`Ctrl+L` 快捷键。
- **Shell 核心能力**：有状态 `cd`/`pwd`（同步 `$PWD` 并解析相对路径，动态提示符 `zero@zeroos:<cwd>$`）、16 条命令历史环与 `history`、19 项命令与路径前缀 `Tab` 自动补全、`run <app>` 进程启动、`clip`/`help`/`clear` 内建命令。
- **E2E 验证**：`tests/isolated/test_polaris3.z`（4/4 PASS）及 720p 实机跨进程 `/dev/clip` 联动 `SYMPHONY DAW` 验证。


---

## 七、Files 2.0 文件管理器与跨应用打开闭环（Release 74）

- **源码路径**：`apps/files/mod_files.z` + `apps/files/main.z` → `/bin/zfiles.app`（`29,627 B`），同步升级 `apps/ide/mod_codex.z` & `apps/ide/main.z` → `/bin/zide.app`（`51,841 B`）。
- **核心能力**：全面接入 `AURA 5.1` `ui_poll_event(&uev)` 与滚轮滚动，提供 `NEW`（创建 `ZLang 12.0` 模板 `/home/note_N.z`）、`DEL`（内置 `/sys/` & `/bin/` 路径保护）、`COPY`（复制完整路径至 `/dev/clip`）、`OPEN`（按扩展名分发：`.z/.md/.txt/.sh/.desktop` 写 `/tmp/open_file.txt` + `/dev/clip` 并拉起 `CODEX IDE 3.0`，`.app` 直接 `os_spawn`，`.bmp` 联动 `PRISM`）及 6 枚快捷目录胶囊与右侧多行预览。
- **端到端闭环**：`CODEX IDE 3.0` 启动时自动读取并清空 `/tmp/open_file.txt`，完整打通 `Ctrl+K` Spotlight 2.0 与 `Files 2.0` → `CODEX IDE 3.0` 跨应用打开；E2E 回归 `tests/isolated/test_files2.z` 4/4 PASS。


---

## 八、CODEX IDE 3.5 真·机内自举编译与运行闭环（Release 76）

- **内核与工具链闭环**（`kernel/k_auth_ecall.z`，内核 `248,633 B`，余量 `13.2 KB`）：激活 `SYS_BUILD = 7` 的 `kernel_build_z(src_name, out_path)`（复用 `MMIO_PIPE_*` 通道，零新增系统调用）——`BUILD` 模式调度机内 `ZLang 12.0` `/sys/zsc3.tool`（`98,409 B`）+ `/sys/zsasm2.tool` 产出可执行二进制 `/tmp/codex_out.rom` & `/var/codex_out.rom`；`RUN` 模式加载至 `TOOL_LOAD_ADDR` 原生执行并捕获 `MMIO_SER_OUT` 标准输出至 `/tmp/codex_run.log`。
- **IDE 升级**（`apps/ide/main.z` → `/bin/zide.app`，`53,783 B`）：侧边栏新增 `RUN (Ctrl+R)`，底部升级为 2 行 **Build & Run Output Console**，实时绿显编译产物字节数、青显 `RUN>` 运行输出；通过修改 `/home/hello.z` 常量 `30 → 50` 重编运行（`sum=104` / `sum=84`）验证 100% 真实自举闭环。


---

## 九、POLARIS Shell 3.5 终端原生编译与管道执行闭环（Release 79）

- **源码路径**：`apps/shell/mod_polaris.z` + `apps/shell/main.z` → `/bin/wshell.app`（`53,601 B`，`ZLang 12.5` 编译）。
- **核心能力**：接入 `pol_io_build` → `SYS_BUILD (7)`，新增 `build <src.z> [out.rom]`（按 `cwd` 解析相对路径并调用机内 `ZLang 12.5` 工具链真编译）与 `exec [rom_path]`（原生执行并捕获 stdout 接入 `polaris` 管道缓冲，原生支持 `exec /var/codex_out.rom | grep PASS`、`| wc -l`、`> /dev/clip` 与 `.sh` 脚本）；`Tab` 补全新增 `build`/`exec` 与 `/var/codex_out.rom`。

---

## 十、全系统 24/24 应用 `AURA 5.1 UiEvent` + `/dev/clip` + `ZLang 12.5` 收口（Release 80）

- 完成剩余 13 款核心应用（`bridge`、`canvas`、`cortex`、`cronos`、`helios`、`kinetic`、`lumen`、`prism`、`procmon`、`relic`、`settings`、`titan`、`valence`）的强类型 `ui_poll_event(&uev)` + 硬件滚轮 + `Ctrl+C` `/dev/clip` 迁移并使用 `ZLang 12.5` 重编。
- 全系统审计：**`ui_poll_event = 24/24`**、**`/dev/clip = 24/24`**、**`raw_os_win_poll_left = 0`**，彻底清零输入层技术债。


---

## 十一、TITAN 3D 2.0 交互式 3D 引擎工作台（Release 83）

- **源码路径**：`apps/titan/mod_scene.z`（`ZLang 13.0` `#define` + `module scene`）+ `apps/titan/main.z` → `/bin/titan.app`（`50,989 B`）。
- **核心能力**：基于 `HCR-008` 硬件 32-bit Z-Buffer 提供 4 套程序化 3D 网格（`TORUS` 576T、`CUBE` 48T、`PYRAMID` 8T、`TERRAIN` 128T）、3 种实时着色模式（`GOURAUD` / `FLAT` / `WIRE`）与动态方向光旋转；支持视口鼠标按住拖拽轨道旋转（`Drag-to-Orbit`）、硬件滚轮缩放、`WASD` / `AUTO` 切换，以及通过 Ring3 `os_fs_write` 导出真实 Wavefront `/home/scene.obj`（`1,663 B`，含 `v` 与 `f` 记录）并同步至 `/dev/clip`。


---

## 十二、MERIDIAN 3.0 交互式 HTTP API 调试工作台（Release 85）

- **源码路径**：`apps/meridian/mod_lb.z` + `apps/meridian/mod_api.z` + `apps/meridian/main.z` → `/bin/meridian.app`（`40,802 B`，`ZLang 13.0` 编译）。
- **核心能力**：双 Tab 架构——Tab 0 `HTTP CLIENT` 提供 `GET`/`POST` 切换、可编辑 URL 地址栏（键盘输入 / `Backspace` / `Enter` 发送 / `Ctrl+V` 粘贴 `/dev/clip`）、3 快捷预设（`local/sys`、`local/lb`、`example.com` 真实 TCP 客户端 + 离线安全降级）、滚轮翻阅响应正文及 `SAVE`（`/tmp/http_resp.txt`）/`COPY`（`/dev/clip`）；Tab 1 完整保留 128-VNode 一致性哈希负载均衡与三态熔断器看板。


---

## 十三、SYMPHONY 2.0 16 步交互式多轨电子编曲机（Release 86）

- **源码路径**：`apps/symphony/mod_seq.z`（`ZLang 13.0` `#define` + `module seq`）+ `apps/symphony/main.z` → `/bin/symphony.app`（`21,985 B`）。
- **核心能力**：4 轨（`LEAD`/`BASS`/`PAD`/`DRUM`）× 16 步可点击音序矩阵 + 实时播放头驱动 `HCR-004` 8 声道 FM/DSP 合成 + 16 段硬件频谱柱；支持 `PLAY/STOP`（`Space`）、3 套曲目预设（`Synthwave`/`Cyber Arp`/`Ambient`）、鼠标滚轮调 BPM（`80..180`）及 `/home/track.sym`（`73 B`）保存/加载与 `/dev/clip` 联动。


---

## 十四、ORACLE AI 2.0 机内本地 RAG 与编程副驾驶（Release 87）

- **源码路径**：`apps/oracle/mod_rag.z`（`ZLang 13.0` `#define` + `module rag`）+ `apps/oracle/main.z` → `/bin/oracle.app`（`46,488 B`）。
- **核心能力**：实时经 Ring3 `os_fs_read` 索引真实 ZeroFS 文档（`/docs/ZLANG_GUIDE.md`、`/docs/SYSTEM_GUIDE.md`、`/docs/APPS_MANUAL.md`、`/docs/README.md`、`/proc/meminfo`、`/etc/aura.cfg`，`6 docs / 13 KB`），大小写无关多词相关性打分返回带文件名与行号的 Top-K 片段；提供可编辑提问栏、`1: ZLang13` / `2: Kernel` / `3: Gen Code` 快捷预设、滚轮翻阅与 `-> IDE` 一键写 `/home/hello.z` 并拉起 `CODEX IDE 3.5`（生成代码经 `ZLang 13.0` 实编实跑输出 `total=99 PASS`）。


---

## 十五、STRATA 3.0 交互式 SQL + 实时图表数据工作台（Release 88）

- **源码路径**：`apps/strata2/mod_sql.z`（`ZLang 13.0` `#define` + `module sqldb`）+ `apps/strata2/main.z`（配合 `mod_lsm.z`）→ `/bin/strata2.app`（`43,157 B`，较旧版净瘦身 `-12,941 B`）。
- **核心能力**：交互式 `SQL>` 查询栏实时执行 `SELECT * [WHERE val>=N|val<=N] [ORDER DESC|ASC]`、`INSERT <name> <val>` 与 `COMPACT`；3 标签页工作台（`SQL/WAL` 表格+右侧实时水平霓虹柱状图、`CHART VIEW` 全宽垂直柱状图+均值线、`LSM/BLOOM` 压缩与布隆看板，滚轮无缝切换）；`+INS` 一键插行、`CSV` 导出真实 `/home/export.csv`（`118 B`）与 `/dev/clip` 联动。


---

## 十六、KINETIC 2.0 可玩 3D 第一人称迷宫探险游戏（Release 89）

- **源码路径**：`apps/kinetic/mod_maze.z`（`ZLang 13.0` `#define` + `module maze`）+ `apps/kinetic/main.z` → `/bin/kinetic.app`（`28,473 B`）。
- **核心能力**：3 套 12×12 霓虹迷宫关卡（`LV1: Neon Grid` 4 宝石、`LV2: Cyber Vault` 5 宝石、`LV3: Core Labyrinth` 6 宝石）、轴分离滑动碰撞物理、深度缓冲 3D 宝石/传送门信标、右侧实时 12×12 2D 小地图与玩家视线锥；支持 `WASD`/方向键移动、滚轮转向、`AUTO:ON`/`NEXT LV`/`RESET`/`COPY` 工具栏及 `HCR-004` 拾取（`+100`）与通关（`+500`）音效。


---

## 十七、VALENCE 2.0 交互式字节码单步调试器（Release 91）

- **源码路径**：`apps/valence/mod_vm.z`（`ZLang 13.0` `#define` + `module bvm`）+ `apps/valence/main.z` → `/bin/valence.app`（`26,170 B`，较旧版净瘦身 `-12,368 B`）。
- **核心能力**：14 指令栈式字节码 ISA + 可读反汇编器 + 真单步执行 `bvm::step()`，内置 3 套程序（`Fibonacci(10) -> 55`、`Factorial(7) -> 5040`、`SumSq(1..8) -> 204`）；左侧高亮当前 `-> PC` 指令并支持滚轮滚动，右侧实时展示 `PC/SP/Cyc`、操作数栈 `Stack`、局部变量 `L0..L5` 与 `PRINT` 输出控制台；工具栏提供 `STEP`/`RUN`/`RESET`/`PROG`/`COPY`（`/dev/clip`）。


---

## 十八、CANVAS 2.0 交互式像素画板与 BMP 滤镜工作室（Release 92）

- **源码路径**：`apps/canvas/mod_paint.z`（`ZLang 13.0` `#define` + `module paint`）+ `apps/canvas/main.z` → `/bin/canvas.app`（`104,171 B`）。
- **核心能力**：128×76 像素画布（3× 高清缩放 384×228），支持 `BRUSH`（自由插值画笔）、`RECT`、`ERASE`、`CLR`、滚轮调画笔粗细（`1..4 px`）与 8 色霓虹色板；内置 3 套空间滤镜（3×3 Sobel 边缘检测、RGB 反色、亮度灰度）；支持加载 `/home/prism.bmp` 与 `AURA 5.3` 截屏 `/home/shot.bmp`，并编码导出标准 24-bit `/home/art.bmp`（`29,238 B`）同步至 `/dev/clip`。


---

## 十九、CORTEX 2.0 交互式 8×8 神经网络手绘推理与训练实验室（Release 93）

- **源码路径**：`apps/cortex/mod_nn.z`（`ZLang 13.0` `#define` + `module nn`）+ `apps/cortex/main.z` → `/bin/cortex.app`（`27,616 B`，较旧版净瘦身 `-3,214 B`）。
- **核心能力**：64→12→4 Q8 定点 ReLU MLP + 真·梯度下降反向传播（25 Epoch 内 Loss `1075 → 293`，4 类 `0/1/+/X` 100% 识别）；三栏交互界面提供 8×8 手绘输入网格（拖拽即实时推理）、12 神经元隐层热力图 + 4 类置信度进度条、实时 Loss 下降曲线及 `TRAIN +10`/`SAMPLE`/`CLEAR`/`RESET`/`COPY`（`/dev/clip`）。


---

## 二十、LUMEN 2.0 实时 16 核性能热力图与 PMM 剖析器（Release 94）

- **源码路径**：`apps/lumen/mod_prof.z`（`ZLang 13.0` `#define` + `module prof`）+ `apps/lumen/main.z` → `/bin/lumen.app`（`27,242 B`）。
- **核心能力**：实时采样 `os_proc_info` 与 PMM 页帧，绘制 **16 核 × 10 时间片滚动热力图**（`IDLE..HOT` 五级色标）、**进程火焰式 `CPU%` 堆叠与逐行占比条** 及 **512 MB PMM / 512 KB 内核预算面板**；支持 `LIVE/FROZEN`（`Space` 冻结）、`FAST/MED/SLOW`（滚轮调采样频率）、`EXPORT`（导出性能报告至 `/tmp/lumen_prof.txt`，`301 B`）与 `COPY`（`/dev/clip`）；同步加固内核 `SNAP` 为纯按需触发（`248,302 B`，`[A/B PASS]`）。


---

## 二十一、QUORUM 2.0 交互式 5 节点 Raft 故障注入与 CRDT 沙盒（Release 95）

- **源码路径**：`apps/quorum/mod_cluster.z`（`ZLang 13.0` `#define` + `module qraft`）+ `apps/quorum/main.z` → `/bin/quorum.app`（`27,147 B`）。
- **核心能力**：5 节点可点击五边形集群拓扑（`N0..N4`），支持点击任意节点 `KILL / REVIVE` 模拟宕机与 Leader 重选（多数派 `< 3` 拒绝提交）、`PART` 切换 `{N0,N1,N2} | {N3,N4}` 红线网络分区与愈合后 `STEP` 自动追平日志、`CRDT` G-Counter 向量时钟汇聚（`100% CONVERGED`）及 `APPEND / PART / STEP / CRDT / RESET / COPY` 工具栏（`/dev/clip`）。


---

## 二十二、PRISM 2.0 交互式实时光线追踪工作室（Release 96）

- **源码路径**：`apps/prism/mod_ray.z`（`ZLang 13.0` `#define` + `module ray`）+ `apps/prism/main.z` → `/bin/prism.app`（`54,496 B`）。
- **核心能力**：纯 Ring3 定点实时光追（128×64 = 8,192 光线，2× 高清缩放 256×128），支持三球 + 棋盘格地板、硬阴影射线、Phong 高光与 1-Bounce 镜面反射；支持 `MAT`（`Neon`/`Chrome`/`Solar`）、`LIGHT`/滚轮动态光照旋转、`CAM` 俯仰及 `SAVE` 导出标准 24-bit `/home/prism.bmp`（`24,630 B`，直通 `CANVAS 2.0`）。至此默认开机 4/4 窗口实现 100% 真·交互旗舰化。


---

## 二十三、AEGIS 3.0 交互式进程能力矩阵与内核沙箱中心（Release 97）

- **源码路径**：`apps/aegis/main.z`（配合 `mod_trust.z`）→ `/bin/aegis.app`（`40,916 B`，`ZLang 13.0` 编译）。
- **核心能力**：实时读取活跃进程表与 6-bit 能力掩码（`FSR/FSW/NET/NEX/AUD/ADM`）及 `OPEN/JAIL` 状态，支持点击/滚轮选中进程并直接下发 Ring0 `SYS_AEGIS` 权限切换；`SIM ATTACK` 真实剥离 `CAP_FS_WRITE` 发起 `/etc/passwd` 越权写入探测，触发内核实阻断（`rc=-13`，`Kernel Blocks` 递增并记录 `Last Deny`）后自动恢复；集成 TPM `PCR0..2` 度量链、`HMAC-SHA256 4/4 VERIFIED` 与 1-Bit 篡改闸门（`RC=-14`）。

---

## 二十四、RELIC 2.0 真实 `/home/` 快照与 FNV-1a 恢复中心（Release 98）

- **源码路径**：`apps/relic/mod_snap.z`（`ZLang 13.0` `#define` + `module snap`）+ `apps/relic/main.z` → `/bin/relic.app`（`44,310 B`）。
- **核心能力**：保护 ZeroFS 6 份独立 inode 真实文件（`/home/oracle_chat.md`、`/home/oracle.cfg`、`/home/track.sym`、`/home/ledger_bench.csv`、`/etc/aura.cfg`、`/home/init.sh`）；支持 `SNAPSHOT` 打包 `RLC2` 备份卷至 `/var/relic_snap.bin`（`1,364 B`）、`VERIFY` 逐文件 FNV-1a 比对标示 `CLEAN / MODIFIED / MISSING`、`SIM DRIFT` 模拟篡改漂移、`RESTORE` 逐字节还原自愈与 `COPY`（`/dev/clip`）。


---

## 二十五、多媒体图像生态闭环：Files 2.0 真彩 BMP 缩略图与 CANVAS 2.0 联动（Release 104）

- **源码路径**：`apps/files/main.z` + `mod_files.z` → `/bin/zfiles.app`（`31,387 B`）；`apps/canvas/main.z` → `/bin/canvas.app`（`105,111 B`，均由 `ZLang 14.0` 编译）。
- **核心能力**：`Files 2.0` 选中任意 `.bmp` 时实时解析标准 24-bit BMP 头并在右侧 `INSPECTOR & PREVIEW` 渲染 `200×120` 真彩缩放缩略图；点击 `OPEN` / `Enter` 写入 `/tmp/open_img.txt` 与 `/dev/clip` 并拉起 `CANVAS 2.0` 自动加载该图；`CANVAS 2.0` 的 `LOAD` 支持 `/home/prism.bmp` → `/home/shot.bmp` → `/home/art.bmp` 三源循环切换。


---

## 二十六、CODEX IDE 4.0 源码查找、报错自动定位与 `ZLang 14.0` 新建模板（Release 105）

- **源码路径**：`apps/ide/mod_codex.z` + `apps/ide/main.z` → `/bin/zide.app`（`57,476 B`，`ZLang 14.0` 编译）。
- **核心能力**：新增 `FIND`（`Ctrl+F`）大小写不敏感循环查找与自动滚屏高亮；`BUILD` 失败时通过 `codex::parse_err_ln()` 解析 `ERR L<n>` 自动滚屏跳转并以深红背景带（`0x3A1018`）高亮报错行；新增 `NEW` 按钮一键生成可编译的 `ZLang 14.0` 模板 `/home/app_N.z`（使用 `var nums[] = { 10, 20, 30 };`）并载入 Tab 0，机内真编译运行输出 `RUN> ZLang 14.0 OK (sum=60)`。
