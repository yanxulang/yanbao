# 言包（Yanbao）GitHub-as-Server 去中心化包生态架构（长期规格）

> **文档角色**：言序包分发与社区生态的长期架构单一真源（Living Spec）。  
> **设计哲学**：**以 GitHub 直接作为包服务器，零自建后端运维成本**；任何开发者发布的合规 `yanxu-xxx` 公开（或私有）GitHub 仓库，均可直接被 `yanbao` 检索、校验、锁定、安装与审计；`get.yanxu.dev` 作为零成本静态 CDN 索引缓存与官方认证目录。  
> **维护规约**：涉及 `yanbao`、`yanxu-package` 或 `get.yanxu.dev` 的包发现/安装/发布/索引变更，合并前必须同步更新本文件并回传 Google Drive 与 `core/yanbao/docs/design/github-package-ecosystem.md`。  
> **最后更新**：2026-12-27

---

## 一、核心架构总览

```mermaid
flowchart LR
    Dev["第三方开发者 / 组织<br/>github.com/owner/yanxu-xxx"] -->|"yanbao publish --github<br/>Tag vX.Y.Z + Release .yxp + topic:yanxu-package"| GH["GitHub 仓库 & Releases CDN<br/>(零成本包存储与鉴权基础设施)"]
    GH -->|"GitHub Actions 定时增量索引<br/>(合规校验 言序.toml + SHA-256)"| Index["get.yanxu.dev 静态索引层<br/>official(24库) + community-index.json"]
    User["终端用户 / CI"] -->|"yanbao search / info (默认秒查静态索引)<br/>或 --live 直连 GitHub API"| Index
    User -->|"yanbao search --live / info --live"| GH
    User -->|"yanbao add foo / owner/yanxu-foo [--version]"| GH
    User -->|"yanbao add foo --official"| Index
    GH -->|"优先下载 Release .yxp<br/>回退 Tag tarball / Git commit"| Lock["言序.lock<br/>锁死 40 位 Commit SHA + 64 位 SHA-256"]
```

### 为什么坚持“GitHub 即包服务器”

1. **零服务器、零数据库、零带宽账单**：天然复用 GitHub 的全球分发网络（Releases CDN）、账号体系与组织权限模型；
2. **天然命名空间隔离（零抢注争议）**：
   - 无前缀短名 `foo` / `yanxu-foo` → 默认映射到官方命名空间 `yanxulang/yanxu-foo`；
   - 社区包一律使用 `owner/yanxu-foo`（或 `owner/repo`）作为全局规范身份，本地依赖别名自动省略 `yanxu-` 前缀（可用 `--alias` / `--package` 覆盖）；
3. **公私一体**：公开包零配置直接装，团队私有包自动复用本机 Git 凭据或 `GITHUB_TOKEN` / `GH_TOKEN`。

---

## 二、社区包合规约定（GitHub 仓库接入标准）

任意 GitHub 仓库只要满足以下 4 条最小约定，即自动成为合法的 `yanbao` 生态包，无需向官方提交人工审批工单：

1. **仓库命名**：推荐以 `yanxu-` 开头（例如 `alice/yanxu-redis`、`acme/yanxu-qrcode`）；
2. **GitHub Topic 标记**：为仓库添加主题标签 **`yanxu-package`**（用于全网精准检索，避免混入非言序项目）；
3. **根目录清单**：仓库根目录存在合法的 `言序.toml`（`[包] 格式 = 2`，含非空 `名称`、`版本`、`许可`（有效 SPDX）、`言序`、`入口` 与 `[导出]`）；
4. **语义化发布标签**：按 `v<MAJOR>.<MINOR>.<PATCH>` 打不可变 Git Tag（例如 `v1.0.0`），并推荐通过 `yanbao publish --github` 在对应 GitHub Release 中附带确定性 `.yxp` 归档与 `.sha256` 校验文件。

---

## 三、`yanbao` 核心命令与行为规格（M6 / `yanbao 1.1.0`）

### 3.1 `yanbao search <关键词>`（中文别名 `搜` / `搜索`）

- **默认模式（零限流秒查）**：拉取并本地缓存 `https://get.yanxu.dev/packages/v1/community-index.json`（含官方 24 库与全网定时同步的 `yanxu-package` 社区包），按包名、仓库名、中文简介、关键词、作者本地过滤并排序（官方库带 `[官方]` 标记）；
- **实时模式（`--live` / `--实时`）**：直接请求 GitHub Search API：
  - `GET https://api.github.com/search/repositories?q=<关键词>+topic:yanxu-package+archived:false&sort=stars&per_page=<limit>`
  - 若无结果且用户传入 `yanxu-` 前缀关键词，自动补充检索 `q=yanxu-<关键词>+in:name+archived:false`；
- **鉴权与限流保护**：自动读取 `GITHUB_TOKEN` / `GH_TOKEN`（通过 `Authorization: Bearer <token>` 将额度从 60 次/小时提升至 5,000 次/小时）；遇到 HTTP `403`/`429` 限流时输出稳定诊断码 `GITHUB_RATE_LIMITED` 并提示设置 `GITHUB_TOKEN` 或改用默认索引模式；
- **结构化输出**：支持 `--message-format human|json|jsonl` 与 `--limit <1..50>`、`--official-only` / `--仅官方`。

### 3.2 `yanbao info <包名或 owner/repo>`（中文别名 `详` / `详情`）

- 支持三种输入：短名（`json` → `yanxulang/yanxu-json`）、带前缀名（`yanxu-json`）或完整社区仓库（`owner/yanxu-foo`）；
- 读取仓库元数据、最新合法 `v*` 标签列表、GitHub Release `.yxp` 资产可用性，以及仓库根目录 `言序.toml`（通过 GitHub raw/contents API 解析包名、版本、SPDX 许可、所需 `言序` 最低版本与声明权限 `[权限]`）；
- 让用户在执行 `yanbao add` 前就能一眼看清该社区包申请了哪些沙箱权限（文件/网络/进程/原生扩展），守住言序零权限安全底线。

### 3.3 `yanbao add <owner/yanxu-xxx> [--version "^1.2"]`（GitHub Release `.yxp` 加速 + 不可变锁定）

- **现有能力保持 100% 兼容**：`yanbao add foo`、`yanbao add owner/yanxu-foo`、`yanbao add foo --official`、`--git`、`--path`、`--registry` 全部保留；
- **M6 增强（`yanxu-package` 协议协作）**：
  - 当不带 `--official` 且指定了 `--version <SemVer 范围>`（或默认选最新稳定版）指向 GitHub 仓库时：
    1. 查询目标仓库的 `vX.Y.Z` Tags / Releases，选出满足范围的最高非撤回 SemVer 版本；
    2. **快路径**：若该 Release 附带 `<包名>-<版本>.yxp`（及可选 `.sha256`），直接经 HTTPS 流式下载 `.yxp` 并校验 SHA-256，免去 `git clone` 整仓历史；
    3. **回退路径**：若作者仅打了 `vX.Y.Z` Tag 未上传 `.yxp`，无缝回退至该 Tag 对应的精确 **40 位 Commit SHA** 拉取并锁定；
  - 无论快路径还是回退路径，`言序.lock` 均强制记录 **精确 Commit SHA + 归档 SHA-256**，彻底杜绝上游删除或强推篡改 Tag 造成静默供应链投毒。

### 3.4 `yanbao publish --github`（零自建后端一键发布社区包）

- 面向第三方开发者的标准发布流（仍保留本地目录/`file://` 与自定义 HTTPS Bearer 动态注册表模式）：
  1. 校验当前仓库 Git 工作区干净且存在 `github.com` `origin` 远端（支持 `--repo owner/repo` 显式覆盖）；
  2. 执行 `check` + `test` + 核心 `pack` 生成确定性 `<包名>-<版本>.yxp` 与 64 位 SHA-256 摘要；
  3. 校验 `言序.toml` 版本 `X.Y.Z`、检查远端是否已存在 `vX.Y.Z` Release（防覆盖，报 `PUBLISH_VERSION_EXISTS`）；
  4. 支持 `--dry-run` 全程演练不发远端请求；
  5. 正式发布时携带 `--token` / `GITHUB_TOKEN` / `GH_TOKEN`：
     - 确保 Tag `vX.Y.Z` 指向当前 HEAD；
     - 调用 GitHub Releases API 创建 Release `vX.Y.Z` 并上传 `<包名>-<版本>.yxp` 与 `<包名>-<版本>.yxp.sha256`；
     - 若仓库尚未包含 `yanxu-package` topic，调用 GitHub Topics API 自动追加（或权限不足时给出明确单行提示）；
  6. 同样支持 `yanbao yank --github`：将对应 Release 标记为预发布/在发布说明写入标准撤回声明或生成撤回元数据，提示下游审计告警。

---

## 四、`get.yanxu.dev` 零成本全网索引层规格

在现有 `yanxulang/get`（GitHub Pages）基础上新增定时工作流 `.github/workflows/sync-community-index.yml`（每 6 小时运行一次 + 支持 `workflow_dispatch`）：

1. **官方 24 库优先**：保留既有 `packages/v1/<pkg>/index.json` 与 `catalog.json`，全部标记 `"tier": "official"`；
2. **全网社区仓库自动发现与清洗**：
   - 使用 GitHub Actions 内置 `GITHUB_TOKEN` 检索 `topic:yanxu-package archived:false fork:false` 的公开仓库；
   - 逐仓校验根目录 `言序.toml`（必须满足 `[包] 格式 = 2`、有效名称、有效 SPDX 许可、有效版本），自动剔除空仓、测试垃圾仓与无清单仓库；
   - 读取其最新稳定 `v*` Release/Tag、Star 数、更新时间、简介、所需权限摘要与 `.yxp` 资产 URL；
   - 生成确定性静态索引 `packages/v1/community-index.json`（含 `schema_version: 1`、`generated_at`、`official_count`、`community_count`、`packages: [...]`），同时更新 `get.yanxu.dev/packages/` 交互网页支持 **「全部 / 官方认证 / 社区生态」** 筛选与实时搜索。

---

## 五、安全与供应链防线

| 风险场景 | 防护机制 |
| --- | --- |
| **GitHub 匿名限流（60 req/h）** | `search`/`info` 默认读 `get.yanxu.dev` CDN 静态缓存，仅 `--live` 直连 GitHub API；直连时自动支持 `GITHUB_TOKEN`/`GH_TOKEN` |
| **作者删库或强推篡改 Tag** | `言序.lock` 锁死 40 位 Commit SHA + 64 位 SHA-256；篡改即触发 `audit` / `install` 硬失败；推荐生产项目执行 `yanbao vendor` 离线备份 |
| **恶意或垃圾 `yanxu-*` 仓库污染搜索** | 索引器与 `info`/`add` 双重校验 `yanxu-package` topic + 合法 `言序.toml`；`info` 明确高亮显示包声明的 `[权限]`（文件/网络/进程/原生扩展）；安装与运行永远受言序沙箱权限交集保护 |
| **包名抢注与混淆** | 短名 `foo` 永久保留给 `yanxulang/yanxu-foo` 官方命名空间；社区包强制携带 `owner/repo` 前缀，永不劫持官方短名 |
| **明文传输与凭证泄漏** | 强制 HTTPS；令牌仅通过环境变量或 `--token` 传递、严禁写入 `言序.toml` / `言序.lock` / 日志输出 |

---

## 六、分期实施顺序

1. **M6.1（`yanbao 1.1.0`）**：落地 `yanbao search`、`yanbao info`（支持静态索引 + `--live` GitHub API + `GITHUB_TOKEN` + 权限预览）与 `yanbao publish --github`（确定性 `.yxp` 打包 + GitHub Release API 上传 + `yanxu-package` topic 自动标记 + `--dry-run`），补齐离线环回 Mock 端到端测试；
2. **M6.2（`yanxulang/get`）**：落地 `scripts/build-community-index.py` + 定时同步工作流，上线 `community-index.json` 与 `get.yanxu.dev/packages/` 官方+社区双轨目录页，同步为 24 个官方仓补齐 `yanxu-package` topic；
3. **M6.3（`yanxu-package` + `yanbao 1.2.0`）**：在 `yanxu-package` 协议中增加 GitHub Release `.yxp` 快路径解析（`add owner/yanxu-xxx --version "^1.2"` 免全量 `git clone`，回退精确 40 位 Commit SHA 锁定）。
