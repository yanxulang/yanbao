# 言包稳定化路线图

本文件记录言包已经完成和正在交付的版本边界。已发布行为以变更记录为准，架构与安全边界见[`ARCHITECTURE.md`](ARCHITECTURE.md)。

## 0.5.1：工具链兼容修复（已完成）

- [x] 最低兼容通道固定使用清单声明的最低稳定言序标签；
- [x] 当前稳定通道动态安装最新正式言序 Release；
- [x] 开发联调通道构建言序`main`并按工程协议能力验收；
- [x] 当前稳定版继续执行六目标独立应用、言窗工程和 Bundle 验收；
- [x] 同步版本元数据与变更记录，并接入标签、Release 和安装复验门禁。

## 0.5.0：言序 1.1.7 GUI 工程（已完成）

- [x] 通过共享工程协议生成`yanxu-gui`项目模板、应用元数据和独立 GUI 权限；
- [x] 同时握手 ABI v1/v2，锁定并校验当前目标原生后端；
- [x] `build --bundle`生成 macOS `.app`、Windows GUI 目录或 Linux AppDir；
- [x] 六目标原生运行器分别构建言窗后端并执行 GUI 工程、Bundle 与摘要门禁。

## 0.6.0：CLI、事务与结构化接口（已完成）

- [x] 严格解析子命令、位置参数、选项值、冲突、`--`透传与未知参数；
- [x] `new/init`、依赖编辑和锁文件更新采用可恢复事务；
- [x] 支持分操作超时、中断转发、清理和稳定退出码；
- [x] 提供 human、JSON 与 JSON Lines 输出及正式 Schema；
- [x] `audit`按严重度、抑制原因和到期时间决定退出状态。

## 0.6.1：安全与供应链（已完成）

- [x] 增加依赖漏洞、许可证、来源、校验和、精确修订和原生 ABI 审计；
- [x] 对审计能力和发现对象执行完整 Schema 校验，保留源码位置和结构化核心错误；
- [x] 为六目标生成确定性 SBOM、构建元数据、逐目标锁和构建来源证明；
- [x] 先验验证发行主体与签名者，隔离安装凭据，并保护草稿、预发布、稳定版及 latest 状态转换。

## 0.7.0：大型工作区与性能（已完成）

- [x] 进程内工作区与项目元数据缓存（单次工作区协议查询复用到全部成员，免除重复 `inspect` 子进程）；
- [x] 支持全量 12 个工作区命令（`install`/`update`/`check`/`test`/`build`/`bundle`/`clean`/`doctor`/`outdated`/`pack`/`vendor`/`audit`）、`--keep-going`/`--继续执行`、可重复 `--member`/`--成员` 过滤与稳定 JSON Lines 逐项进度事件；
- [x] 将纯言序 CLI 命令层拆分为独立模块（`工程初始化`/`依赖命令`/`构建命令`/`事务`），入口精简 82% 并保持兼容 `yanxu >= 1.1.17`；
- [x] 建立 105 成员大型工作区压力、缓存回归及 `pack → 本地索引 → add → vendor → offline → 撤回/漏洞 audit` 闭环测试（三通道 CI 接入）并发布 `0.7.0` 正式版。

## 0.8.0：官方只读注册表直连、波次并发与本地注册表闭环（已完成）

- [x] 受控并发参数（`-j`/`--jobs`/`--并发` 与 `YANBAO_JOBS`）与基于内部 `path` 依赖图的确定性拓扑波次调度（`project.wave`、`workspace_summary.jobs`/`effective_jobs`/`waves`）；
- [x] 本地目录与 `file://` 测试注册表原子发布（`publish`/`发布`/`发`）与撤回/恢复（`yank`/`撤回`/`撤` + `--undo`/`--dry-run`），与 `add --registry` → `vendor` → `install --offline` → `audit` 构成完整离线可复现闭环；
- [x] 直连官方只读包注册表 `https://get.yanxu.dev/packages/v1`（24 个官方生态库确定性归档与 SHA-256 索引），新增 `add --official`/`--官方`、`--registry official`/`官方` 及 `--注册表`/`--包`/`--版本` 中文别名；
- [x] 保持 100% 纯言序实现与 `yanxu >= 1.1.17` 最低兼容通道，不复制 TOML/SemVer/依赖选择逻辑，不开放未经安全评审的远程公开注册表写入。

## 0.9.0：全局独立 CLI 安装与卸载（已完成）

- [x] 新增 `install -g`/`--global`/`--全局` 与 `uninstall`/`卸载`/`卸`，支持 `--name`/`--bin-dir`/`--runtime`/`--force`/`--debug`、路径穿越防线与 Windows `.exe` 自动补全；
- [x] `build --standalone` 透传 `--runtime` 并无缝配合言序 1.3.0 精简 `yanxu-runtime`。

## 1.0.0：原生零外链正式稳定版（已完成）

- [x] 最低运行时基线升级至言序 `1.5.0`，工程协议全面迁移至 `yanxu package protocol --stdin`（基于 `标准:进程.执行带输入`），消除长 JSON 命令行参数截断风险；
- [x] 事务锁与原子替换迁移至言序原生 `文件.创建单目录` / `文件.重命名`，本地注册表归档展开迁移至原生 `字节.Gzip解压` / `字节.Tar解包`，彻底移除 `/bin/mkdir`、`/bin/mv`、`tar`、`pwsh`/`powershell.exe` 外部进程依赖；
- [x] 工作区波次调度接入言序 1.5.0 纤程并发（`并候`），同波次独立成员按 `-j`/`--jobs` 真实并行执行并保持确定性事件输出；
- [x] 新增统一工作区锁文件（`言序.workspace.lock`）生成与带 Bearer 令牌鉴权（`--token`/`--令牌`/`YANBAO_REGISTRY_TOKEN`）的 HTTPS 动态注册表 `publish`/`yank` 支持。

## 1.1.0：GitHub-as-Server 去中心化包生态（当前演进线）

- [x] 新增 `yanbao search`（默认 `get.yanxu.dev` 静态索引 + `--live` GitHub API）、`yanbao info`（`.yxp` 快路径检测与 `言序.toml` 权限预览）与 `yanbao publish --github`（一键打包上传 `.yxp`/`.sha256` 至 GitHub Release 并标记 `yanxu-package` topic）；
- [x] 架构长期规格见 [`docs/design/github-package-ecosystem.md`](design/github-package-ecosystem.md)。

## 已完成历史

- `0.4.0`：GitHub 短包名默认映射与第三方仓库引用；
- `0.3.1`：Windows PowerShell 5.1、PowerShell 7 与 CMD 启动链；
- `0.3.0`：复用本机言序，发行制品不再捆绑另一份运行时；
- `0.2.1`：六目标发行、不可移动标签、SHA-256 与安装后复验；
- `0.2.0`：纯言序命令层、工程协议、清单/锁共享语义与工作区命令；
- `0.1.0`：项目初始化、依赖管理和基础工程流程。
