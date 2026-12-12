# ZLang 5.5 → 11.0 编译器与标准库实现设计（Host Design Doc）

> 面向编译器与工具链开发者的实现级设计文档（对应源码 [zsc3.z](file:///D:/ZeroStack/toolchain/compiler/zsc3.z) 与 [std_core.z](file:///D:/ZeroStack/sdk/std_core.z)）。  
> 用户侧语法与 API 速查请参见虚拟机镜像内的 `/docs/ZLANG_GUIDE.md`。

---

## 1. 自举链路与固定点验证

- **独立 ROM 格式**：`/sys/zsc3.rom`（链接 `/src/crt/crt0.s`，`.org 0x00000000`，退出执行 `HALT`），由 [isolated_bridge.ps1](file:///D:/ZeroStack/tools/isolated_bridge.ps1) 的 `Get-GuestZsc3()` 在每次 `compile-app` / `compile-rom` 时直接从镜像导出执行，实现 100% 镜像内全自举闭环。
- **当前规模（ZLang 11.0，Release 63）**：Stage 1 == Stage 2 == Stage 3 == **`95,118 B`**（3 阶段逐字节固定点一致）。
- **固定点自举保证**：每次编译器大版本升级均强制验证 `Stage 1 == Stage 2`（由新编译器编译自身源码，产出的二进制与 Stage 1 逐字节完全一致）。

---

## 2. 编译器代际演进与内部实现机制

| 版本 | Release | 新增特性 | 编译器内部实现要点 |
| :--- | :---: | :--- | :--- |
| **ZLang 5.5** | R21 | 有符号 `>>` vs 无符号 `>>>`、`?:`、`do/while` | 区分发射 `SAR`（算术右移）与 `SHR`（逻辑右移）；三元表达式发射短跳转标签 |
| **ZLang 6.0** | R26 | `enum`、`switch/case/default`、`.zsym` 符号 | `enum` 常量表自动递增绑定；`switch` 降级为比较跳转链；函数入口发射 `;@ZSYM <name> <line>` 元数据 |
| **ZLang 7.0** | R32 | `module`、`import`、`<mod>::<sym>` 命名空间 | 词法/语法级确定性 Name Mangling：`__mod_<mod>__<sym>`；模块内声明自动登记并优先解析本模块符号，未命中则无缝回退全局系统 API |
| **ZLang 8.0** | R41 | `defer <stmt>;` 作用域清理 | **Source-Span Replay**：记录每个 `defer` 语句在源码缓冲区的 `(start_pos, end_pos)` 跨度；在函数内所有 `return` 与函数末尾自动保存/恢复 `R1`（`PUSH R1` / `POP R1`）并按 **LIFO** 逆序重放解析发射清理代码 |
| **ZLang 9.0** | R45 | `try <expr>` 结构化错误传播 | 新增 `TK_TRY`（支持语句、`var x = try expr;`、赋值）；求值至 `R1` 后发射 `CMP R1, 0 / JGE ok_lbl`，负值分支直接触发当前函数的 **LIFO `defer` 展开** 并保持 `R1` 错误码早退返回 |
| **ZLang 10.0** | R51 | 后端优化器 2.0 + `static_assert` | 强度削减（`*2..4096→SHLI`、`*-1→SUB`）、代数化简（`+0/-0/*1/*0/<<0/&0/\|0/^0`）、窥孔融合 2.0（`PUSH R0/Rk`、`MOV R2,R1`、常量移位折叠）与编译期 `static_assert(expr)`（0 B 发射，失败中止），自举自优化 `-732 B`、热点循环提速 `1.82x` |
| **ZLang 11.0** | R63 | 增强编译期复合 `const` 表达式 | `const` 与 `static_assert` 完整支持 `^`/`!`/`&&`/`\|\|`、括号优先级与已定义 `const` 递归展开，零运行时开销（Stage 1==2==3 == `95,118 B`） |

---

## 3. `module std` 动态堆与通用容器设计（`sdk/std_core.z`）

- **Arena + Slab 动态分配器**：
  - 管理 32 KB 对齐静态堆池，块元数据结构为 `[head_canary(0xCAFEBABE) | size | flags | payload... | tail_canary(0xDEADBEEF)]`；
  - `std::alloc(sz)` 按 4 字节对齐切分并支持空闲块复用；
  - `std::free(ptr)` 校验头/尾 Canary 魔数与分配标志，捕获越界写或重复释放立即递增 `canary_errs` 并返回 `-21 (CANARY_CORRUPT)`；
  - 与 `ZLang 8.0/9.0` 的 `defer` / `try` 联动，实现任意错误路径下的 `live_blocks == 0` 零泄露保障。
- **动态容器与高阶函数管道**：
  - `Vec<int>`：头部存储 `[data_ptr, len, cap]`，容量满时自动 2× 扩容迁移并释放旧缓冲区；
  - `HashMap<int,int>`：开放寻址线性探测哈希表；
  - `StrBuf`：动态扩容 NUL 结尾字节缓冲；
  - `std::vec_map(v, fn)`、`std::vec_filter(v, pred)`、`std::vec_reduce(v, init, acc_fn)`：直接利用 ZLang 一等函数指针实现无拷贝/自动清理的函数式数据管道。


---

## 五、ZLang 12.0（Release 69）：指针成员、编译期 `sizeof` 与 `.zsym` v2

- **结构体指针成员与任意深度链式访问**：`parse_top_struct()` 提前注册自引用 `struct` ID，支持 `struct T*` 指针字段与内嵌值字段；`emit_field_read()` 与 `parse_simple_stmt()` lvalue 链完整追踪目标 `struct_id`，支持 `p->field`、`p->next->val += 25`、`p->sub.y ^= 0x0F` 等链式读写与复合赋值，无二次求值问题。
- **编译期 `sizeof(...)` 常量求值（`eval_sizeof()`）**：支持内建标量类型（`byte`/`char`=1、`short`=2、`var`/`int`/`float`=4）、`struct` 类型以及局部/全局变量，可在 `const`、数组长度、`static_assert(...)` 与运行期表达式中统一展开。
- **完整 10 项复合赋值运算符**：补齐 `%=`、`<<=`、`>>=`，全量覆盖局部/全局变量、`arr[i]`、`s.f`、`p->f` 与链式成员。
- **`.zsym` v2 校验哈希**：头部输出确定性 32-bit FNV-1a 内容哈希 `;@ZSYM2 hash=0xXXXXXXXX`，100% 向后兼容 `zsasm2`/`zld`。
- **3-Stage 逐字节不动点自举**：Stage 1 = Stage 2 = Stage 3 = `98,665 B` 完全收敛。


---

## 六、ZLang 12.5（Release 77）：代码生成与窥孔优化器 3.0

- **死尾声消除（Dead Trailing Epilogue Elimination）**：通过控制流完备的 `last_was_ret` 追踪（在 `do`/`if`/`while`/`for`/`switch` 出口严格清零），消除无条件 `return` 结尾函数的不可达尾部 `MOV R1, R0` + `epilogue`。
- **Peephole 3.0 窥孔管线**：`JMP _Lx` 直落 `_Lx:` 消除、同帧槽 `STW R1, [FP+off]` → `LDW R1, [FP+off]` 冗余重载消除、`MOV Rk, R1` → `MOV R1, Rk` 寄存器回读消除、死零加载 `MOV R1, R0` 消除、`PUSH R1 / POP R1` 往返与自搬运/`+0`/`|0`/`^0` 空操作过滤。
- **3-Stage 固定点自举与实测收益**：`/sys/zsc3.rom` Stage 2 = Stage 3 = `99,525 B`（同步更新机内 `/sys/zsc3.tool` `99,269 B`）；零源码改动下 `zide.app` 缩减 `-2,036 B (-3.79%)`、`wshell.app` 缩减 `-1,884 B (-3.59%)`。


---

## 七、ZLang 13.0（Release 81）：词法级预处理器与精准行号诊断

- **单遍词法级预处理器**：支持全局或函数体内 `#define NAME`、`#define NAME <int|0xhex|-neg|ident_alias>`、`#undef NAME` 以及最多 16 层嵌套的 `#ifdef` / `#ifndef` / `#else` / `#endif`（跳过分支安全丢弃非法语法与注释），并自动预定义内置版本宏 `__ZLANG__ = 130`。
- **精准行号与符号诊断**：`expect(tk)` 与错误路径输出 `[zsc3] ERR L<line>: <msg> near '<tok>'`（例如 `[zsc3] ERR L3: expected ';' near 'return'`），直通 `CODEX IDE 3.5` 与 `POLARIS Shell 3.5`。
- **3-Stage 固定点自举**：Stage 1 = Stage 2 = Stage 3 = `101,211 B` 逐字节收敛，同步安装 `/sys/zsc3.rom` 与机内 `/sys/zsc3.tool`（`100,955 B`）。


---

## 八、ZLang 14.0（Release 102）：全局/局部数组初始化列表与长度自动推导

- **全局与局部数组初始化列表**：支持 `var a[N] = { e0, e1, ... };`、`byte b[N] = { ... };` 及省略长度自动推导 `var a[] = { ... };`、`byte b[] = { ... };`（全局支持负数/十六进制/`#define`/`const`/`sizeof`/字符字面量，局部支持任意运行期表达式；尾项自动零填充，超长报错 `too many initializers`）。
- **编译期 `sizeof(arr)` 增强**：`eval_sizeof()` 支持全局与局部数组精确字节数求值；更新内置版本宏 `__ZLANG__ = 140`。
- **3-Stage 逐字节不动点自举**：Stage 1 = Stage 2 = Stage 3 = `105,860 B` 完全收敛，同步安装 `/sys/zsc3.rom` 与机内 `/sys/zsc3.tool`（`105,604 B`）。
