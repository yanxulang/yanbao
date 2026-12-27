# 言包

[![CI](https://github.com/YanXuLang/yanbao/actions/workflows/ci.yml/badge.svg)](https://github.com/YanXuLang/yanbao/actions/workflows/ci.yml)
[![License](https://img.shields.io/badge/license-MIT-c43b2f)](LICENSE)

言包（`yanbao`）是言序的官方工程与包管理工具。自 0.2.0 起，命令层完全由言序语言编写；仓库不包含 Cargo 工程或 Rust 业务代码。言包 1.0 正式版依赖本机安装的言序 1.5.0 或更高版本，全面采用言序原生标准库原语（无外部 `mkdir`/`mv`/`tar`/PowerShell 壳依赖），支持 `并候` 真并发工作区波次调度、统一 `言序.workspace.lock` 同步与带 Bearer 令牌的远程注册表发布/撤回；正式 Release 只包含由言序源码编译的 standalone，不再捆绑另一份运行时。

言包负责命令分派、项目工作流、事务回滚、诊断和用户输出；`言序.toml`、`言序.lock`、完整依赖图、模块导出和 YXB 构建全部通过言序的版本化 JSON 工程协议（`--stdin` 传输）完成。因此，言包不会复制第二套 TOML、语义化版本或依赖选择实现。

## 安装

请先安装言序 1.5.0 或更高版本，并确保`yanxu`在`PATH`中（也可设置`YANXU_BIN`）。安装器会在下载前检查本机言序；缺失或不兼容时立即终止。正式发行包只安装当前平台的`yanbao`独立应用，不会复制或覆盖言序运行时。

macOS / Linux：

```sh
curl -fsSL https://get.yanxu.dev/yanbao | sh
```

Windows PowerShell：

```powershell
irm https://get.yanxu.dev/yanbao/windows | iex
```

安装器按操作系统与 x86-64/ARM64 选择制品，强制验证独立 SHA-256 文件，再用本机言序运行`yanbao --version`确认兼容性。可分别用`YANXU_BIN`、`YANBAO_INSTALL_DIR`、`YANBAO_VERSION`和`YANBAO_GITHUB_TOKEN`覆盖言序路径、安装目录、版本和 GitHub API 凭据。

每个正式 Release 还提供六份确定性的逐目标 CycloneDX 1.5 SBOM、六份逐目标构建元数据、构建来源证明和 SBOM 证明。每份 SBOM 及其签名谓词都绑定对应归档摘要、目标和锁文件摘要；构建元数据固定记录源码提交、目标平台、正式构建配置、言序编译器版本及其官方`refs/tags/v<版本>`提交、清单与锁文件摘要，以及归档和独立应用摘要。Release 在公开前和安装冒烟后都会重新核对全部资产与证明。

## 源码运行

参与开发时先安装言序 1.5.0 或更高版本，再克隆本仓库。Unix 使用`yanbao`，Windows 使用`yanbao.cmd`或`yanbao.ps1`：

```sh
./yanbao --help
./yanbao --version
YANXU_BIN=/自定义路径/yanxu ./yanbao doctor
yanxu src/主.yx -- doctor
```

不需要 Rust。仓库启动器执行源码；Release 启动器会自动识别同目录的已编译应用，两者都调用本机言序提供工程协议。

## 主要命令

```sh
yanbao 新 我的项目 --name 示例
yanbao 加 yanxu-web --official --version "^1.1"
yanbao 加 言验 --官方 --版本 "^1.1"
yanbao 加 json
yanbao 加 yanxu-json
yanbao 加 other-org/yanxu-json
yanbao 新 我的窗口 --name 示例窗口 --gui
yanbao 加 共享工具 --path ../共享工具 --package 共享工具
yanbao 装 --offline
yanbao 树
yanbao 因 共享工具
yanbao 查
yanbao 试
yanbao 行 -- --once
yanbao 构 --release
yanbao 构 --release --standalone
yanbao 构 --release --bundle
yanbao 装 -g . --name yanjian
yanbao 卸载 yanjian
yanbao 应用包
yanbao 审 --deny-level medium
yanbao 审 --suppress 'AUDIT_LICENSE_MISSING@2026-12-31@已复核内部依赖'
yanbao 清
yanbao 诊
```

英文别名分别为 `new/init/add/remove/install/uninstall/update/tree/why/check/test/run/build/bundle/clean/doctor`。`new`与`init`等价；`install -g` / `--global` / `--全局 [目录]` 会编译当前或指定工程为独立可执行文件并安装到全局命令目录（优先级：`--bin-dir` > `YANBAO_BIN_DIR` > `~/.local/bin`，支持 `--name`/`--runtime`/`--force`/`--debug`），配套 `uninstall`（中文别名 `卸载`/`卸`）可安全卸载对应命令。`add`使用`--official`/`--官方`（或`--registry official`/`官方`）可直接从官方只读包注册表`https://get.yanxu.dev/packages/v1`按 SHA-256 校验安装全部 24 个官方生态库；不带来源选项时默认从 GitHub 取包：`json`和`yanxu-json`都解析为`yanxulang/yanxu-json`，`other-org/yanxu-json`则直接使用指定组织和仓库。本地别名会省略`yanxu-`前缀；`--package`/`--包`可覆盖仓库内的实际包名，显式`--git`、`--path`和`--registry`/`--注册表`仍可用于自定义来源。

命令行会在访问工程前严格检查未知选项、缺少的选项值、多余位置参数和互斥选项，并以稳定诊断代码和用法提示失败。`yanbao help <命令>`或`yanbao <命令> --help`可查看子命令选项；只有`run`接受`--`后的原样程序参数。

使用 `--manifest-path <目录>`指定项目；`add/remove`在重新解析失败时恢复清单和锁文件；`--no-lock`可只编辑清单。

`new/init`先在目标的同一文件系统内生成、解析并检查完整项目，再提交到目标；`--force`只替换清单、入口、锁文件和言包新建的忽略文件，不删除其他内容。`add/remove`在修改真实清单前通过核心工程协议预演编辑，并持久记录原清单、原锁文件、期望清单和解析阶段。普通失败会立即回滚；若进程中断后检测到恢复日志，确认没有其他进程后对原命令加`--recover`（或`--恢复`）。恢复只接受原文或日志记录的事务内容；检测到并发修改时以`TXN005`拒绝覆盖。

所有会启动言序子进程的命令都接受`--timeout <毫秒>`（中文别名`--超时`），也可设置`YANBAO_TIMEOUT`；命令行值优先于环境变量，合法范围为 1 至 86400000 毫秒。默认值按工作负载区分：元数据操作 1 分钟，检查与文档 5 分钟，解析、更新及网络审计 10 分钟，测试、打包与辖制 15 分钟，构建与 Bundle 30 分钟，`run`最多运行 24 小时。超时由言序运行时终止并回收子进程。

所有命令支持`--message-format human|json|json-lines`（中文别名`--消息格式`）。`json`只在标准输出写一个最终结果；`json-lines`逐行写消息、诊断、变更、制品与工作区逐项进度（`project`）事件，并以结果事件结束。结果包含 Schema 版本、命令、成功状态、退出码、项目根、阶段、诊断、变更、制品、工作区逐项状态（`projects`）、工作区汇总（`workspace_summary`）和耗时；失败仍以非零进程状态退出，运行时踪迹写入标准错误。正式格式见[`schemas/yanbao-cli-output-v1.json`](schemas/yanbao-cli-output-v1.json)。

`install`、`update`、`check`、`test`、`build`、`bundle`、`clean`、`doctor`、`outdated`、`pack`、`vendor`、`audit`与`publish`均支持工作区批量执行（`--workspace`），并支持：
- 可重复的`--member <名称或路径>`（中文别名`--成员`）按成员包名或相对路径精确过滤工作区子集（缺匹配项以`WORKSPACE_MEMBER_NOT_FOUND`失败，未配合`--workspace`或与`-o`并用时以`CLI004`拒绝）；
- 受控并发参数`-j` / `--jobs` / `--并发 <1..64>`（亦支持`YANBAO_JOBS`环境变量，命令行优先，非法值报`CLI009`，别名冲突报`CLI004`）与基于内部`path`依赖图的确定性拓扑波次调度（`project.wave`与`workspace_summary.jobs`/`effective_jobs`/`waves`），在言序 1.5.0 纤程并发（`并候`）支持下真正并行执行同波次独立成员，同时确保跨运行输出与事件顺序完全可复现；
- `--keep-going`（中文别名`--继续执行`）在单个成员失败后继续执行其余成员并输出完整汇总与`WORKSPACE_PARTIAL_FAILURE`；
- 工作区统一锁文件：工作区级`install`/`update`成功完成后在根目录原子生成`言序.workspace.lock`，汇总全部成员锁文件 SHA-256 摘要，便于 CI 缓存键与完整性校验；
- 进程内工作区与项目元数据缓存，单次批量命令只执行一次`workspace`协议查询，免除每个成员的重复`inspect`子进程开销。

本地与动态远程注册表闭环支持以下写入命令（远程未携带令牌仍 fail-closed 以`PUBLISH_REGISTRY_UNSUPPORTED`拒绝；非环回明文`http://`以`PUBLISH_REGISTRY_INSECURE`拒绝）：
- `yanbao publish --registry <本地目录、file:// 或 https://> [--token/--令牌 <令牌>] [--dry-run] [--offline] [--workspace]`（中文别名`发布`/`发`）：复用核心`pack`协议生成确定性 `.yxp` 归档与 SHA-256，本地模式采用言序原生`字节.Gzip解压`/`字节.Tar解包`零外链工具展开并防覆盖既有版本（`PUBLISH_VERSION_EXISTS`），远程模式携带`--token`/`YANBAO_REGISTRY_TOKEN` Bearer 鉴权执行`PUT /api/v1/packages/<包>/<版本>`；
- `yanbao yank <包名> --version <版本> --registry <本地目录、file:// 或 https://> [--token/--令牌 <令牌>] [--undo] [--reason <原因>] [--dry-run]`（中文别名`撤回`/`撤`）：本地模式原子切换`index.json`中的`yanked`状态，远程模式调用`POST /api/v1/packages/<包>/<版本>/yank`或`/unyank`，与`add --registry`、`vendor`、`install --offline`和`audit`（`AUDIT_YANKED`）构成完整可复现闭环。

`audit`默认拒绝`critical`和`high`发现，`medium`、`low`与`info`只报告而不改变成功状态。可用`--deny-level critical|high|medium|low|info|none`调整门禁；兼容选项`--deny-warnings`等价于`--deny-level medium`。`audit --json`是该命令的 JSON 输出简写，不能与`--message-format`同时使用。

审计覆盖锁定内容 SHA-256、依赖来源、Git 精确修订与符号修订、SPDX 许可证、索引撤回与漏洞元数据、重复版本、目标架构，以及原生制品的 ABI、目标、校验和与签名/来源证明状态。`audit`只接受在工程协议握手和审计响应中完整声明并一致回显上述检查覆盖的核心；旧核心缺少能力字段、覆盖不完整或响应不一致时会以`AUDIT_CAPABILITY_MISSING`非零退出，避免把部分审计误报为通过。未知的扩展检查会被忽略。远程索引、制品和 Git 来源在访问前必须使用 HTTPS 或 SSH；本地路径和`file://`索引不受影响。索引未明确声明撤回或漏洞状态时会报告缺失元数据，不能把“未提供”当作“无风险”。

精确抑制使用可重复的`--suppress CODE@YYYY-MM-DD@reason`（中文别名`--抑制`），必须同时记录诊断代码、原因和 UTC 到期日。漏洞代码包含公告标识，例如`AUDIT_VULNERABILITY_YXSA_2026_0001`，因此一项抑制不会掩盖其他漏洞。抑制在到期当天仍有效；过期项不再掩盖原发现，并额外报告`AUDIT_SUPPRESSION_EXPIRED`。重复代码、空原因、非法日期、未知或畸形核心发现及冲突门禁配置都会以稳定审计代码失败。结构化结果中的`audit_summary`记录各严重度、拒绝数、抑制数和过期数，有效抑制另有`audit_suppressed`变更记录；未抑制且达到门禁的发现始终以`AUDIT_DENIED`和非零状态结束。

`new --gui`（或`init --gui`）会加入官方 `yanxu-gui`（言窗）依赖、图形权限、应用标识与窗口配置；
`build --bundle` 生成 macOS `.app`、Windows GUI 应用目录或 Linux AppDir。开发官方
多仓工作区时可用 `--gui-path /路径/yanxu-gui` 锁定本地言窗包，普通用户无需此选项。

`outdated`与`update --dry-run`只生成更新计划而不改写锁文件；`pack`生成固定时间戳、顺序和元数据的 `.yxp`；`publish`/`yank`面向本地目录、`file://`与鉴权`https://`动态注册表提供原子发布与撤回；`vendor`复制完整锁定图供脱离原始依赖位置恢复；`audit`复核校验和、来源、许可证、重复版本和原生制品，并按上述门禁策略决定退出状态。

## 开发验证

```sh
yanxu check src/主.yx
yanxu test tests
compile_source="$(mktemp -d)"
cp src/*.yx "$compile_source/"
yanxu compile "$compile_source/主.yx" -o build/yanbao --release --standalone
target="$(sed -n 's/^target = "\([^"]*\)"$/\1/p' 言序.lock)"
sh scripts/generate-sbom.sh "$target" build/yanbao "build/yanbao-$target.cdx.json"
rm -rf "$compile_source"
./yanbao doctor
```

发布构建必须先把入口和同级模块复制到清单目录之外再编译。这样言序会把它作为需要宿主文件权限的 CLI，而不是只允许访问仓库目录的普通沙箱应用；言包才能管理用户通过参数明确指定的工程路径。

完整职责和安全边界见[架构说明](docs/ARCHITECTURE.md)，进度见[路线图](docs/ROADMAP.md)。
