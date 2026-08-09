# Godot MCP 接入 Codex 桌面端 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将上游 Godot MCP 的固定源码副本和项目级 Codex 配置接入当前 Godot 项目。

**Architecture:** 上游源码在临时目录中克隆并构建，再作为非嵌套 Git 的受控副本保存到 `tools/godot-mcp/`。项目级 `.codex/config.toml` 通过启动脚本以 STDIO 启动本地构建产物；脚本从被 Git 忽略的 `tools/godot.local.psd1` 读取本机 Godot 路径并设置 `GODOT_PATH`。

**Tech Stack:** Git、Node.js 18+、npm、Godot 4.5、Codex MCP（STDIO）、TOML。

## Global Constraints

- 源码必须来自 `https://github.com/Coding-Solo/godot-mcp.git` 的提交 `1209744fad78f3998f98c7394fd0f6ef50da5281`。
- `tools/godot-mcp/` 不得包含 `.git/`；根仓库是唯一 Git 仓库。
- `node_modules/` 必须忽略，不能加入版本控制。
- `.codex/config.toml` 必须是项目级配置，且不得设为自动批准任何 Godot 工具。
- 不修改 `project.godot`、场景和游戏逻辑。
- 当前仓库没有初始提交且含用户未追踪文件；本次不创建 Git 提交。

---

### Task 1: 导入并记录上游源码副本

**Files:**
- Create: `tools/godot-mcp/`（上游源码，不含 `.git/`）
- Create: `tools/godot-mcp/UPSTREAM.md`
- Modify: `.gitignore`

**Interfaces:**
- Consumes: 上游 Git 仓库与项目根目录。
- Produces: 可由 npm 构建的本地源码目录，以及可审查的来源提交记录。

- [ ] **Step 1: 在临时目录克隆上游并读取精确提交**

Run:

```powershell
$stage = Join-Path ([System.IO.Path]::GetTempPath()) ("godot-mcp-" + [guid]::NewGuid())
git clone https://github.com/Coding-Solo/godot-mcp.git $stage
git -C $stage checkout --detach 1209744fad78f3998f98c7394fd0f6ef50da5281
git -C $stage rev-parse HEAD
```

Expected: 克隆完成并输出 `1209744fad78f3998f98c7394fd0f6ef50da5281`。

- [ ] **Step 2: 仅复制工作树内容到受控目录**

Run:

```powershell
New-Item -ItemType Directory -Path tools -Force
Get-ChildItem -Force $stage | Where-Object Name -ne '.git' | Copy-Item -Destination tools/godot-mcp -Recurse
Test-Path tools/godot-mcp/.git
```

Expected: 最后一条命令输出 `False`。

- [ ] **Step 3: 使用 `apply_patch` 写入来源与升级说明**

Create `tools/godot-mcp/UPSTREAM.md` with the fixed revision `1209744fad78f3998f98c7394fd0f6ef50da5281`:

```markdown
# 上游来源

- 仓库：https://github.com/Coding-Solo/godot-mcp.git
- 固定提交：1209744fad78f3998f98c7394fd0f6ef50da5281

## 升级

在临时目录检出新的上游提交，比较其与 `tools/godot-mcp/` 的差异；更新工作树、重新执行 `npm ci` 与 `npm run build`，验证 Codex MCP 连接后，再将新的完整 SHA 记录在本文件。
```

- [ ] **Step 4: 忽略依赖和构建期日志，但保留可执行源码与锁文件**

Append to `.gitignore`:

```gitignore
# Local Godot MCP dependencies and diagnostics
tools/godot-mcp/node_modules/
tools/godot-mcp/*.log
```

- [ ] **Step 5: 验证根仓库没有嵌套 Git 目录，且依赖规则生效**

Run:

```powershell
Test-Path tools/godot-mcp/.git
git check-ignore -v tools/godot-mcp/node_modules/example
```

Expected: 依次输出 `False`，以及 `.gitignore` 中 `node_modules/` 对应的匹配规则。

### Task 2: 构建本地 MCP 服务并验证运行时前置条件

**Files:**
- Modify: `tools/godot-mcp/build/`（上游构建输出）
- Modify: `tools/godot-mcp/package-lock.json`（仅当上游 `npm ci` 必要时；正常情况下不变）

**Interfaces:**
- Consumes: Task 1 的源码副本、`package-lock.json`、本机 Node.js 和 Godot。
- Produces: `tools/godot-mcp/build/index.js`，并在 `tools/godot.local.psd1` 中配置供启动脚本读取的 `GodotPath`。

- [ ] **Step 1: 验证 Node.js 的可用版本**

Run:

```powershell
node --version
npm --version
```

Expected: Node.js 主版本至少为 18，npm 可执行。

- [ ] **Step 2: 定位并验证 Godot 可执行文件**

Run:

```powershell
$godot = & .\tools\get-godot-path.ps1
& $godot --version
```

Expected: `tools/godot.local.psd1` 中的 Godot 可执行文件输出 `4.5.1.stable.custom_build.f62fdbde1`，并由 Task 3 的启动脚本读取该配置。

- [ ] **Step 3: 用锁文件安装依赖并构建**

Run:

```powershell
npm ci
npm run build
Test-Path build/index.js
```

Working directory: `E:\github\godot_3d_test\tools\godot-mcp`

Expected: 两个 npm 命令以退出码 0 结束，最后输出 `True`。

- [ ] **Step 4: 验证 MCP 服务能够被 Node 启动**

Run:

```powershell
node build/index.js
```

Working directory: `E:\github\godot_3d_test\tools\godot-mcp`

Expected: 进程保持运行并等待 STDIO MCP 请求；在 10 秒内以 Ctrl+C 正常终止，不出现模块加载错误或未处理异常。

### Task 3: 配置项目级 Codex MCP 并验证接入

**Files:**
- Create: `.codex/config.toml`
- Create: `.codex/start-godot-mcp.ps1`
- Create: `tools/get-godot-path.ps1`
- Create: `tools/godot.local.psd1.example`
- Local only (Git ignored): `tools/godot.local.psd1`

**Interfaces:**
- Consumes: Task 2 确认的 Node.js 命令、`build/index.js` 与 Godot 绝对路径。
- Produces: 名称为 `godot` 的项目级 STDIO MCP 服务，Codex 在打开或重启该项目时可加载。

- [ ] **Step 1: 使用 `apply_patch` 创建项目级 MCP 配置**

Create `.codex/config.toml` with the following exact content:

```toml
[mcp_servers.godot]
command = "powershell"
args = ["-NoLogo", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", ".codex/start-godot-mcp.ps1"]
cwd = "."
startup_timeout_sec = 20
tool_timeout_sec = 60
```

Do not add `default_tools_approval_mode`, `enabled_tools`, or per-tool auto-approval configuration.

- [ ] **Step 2: 从项目根目录检查 Codex 可识别该服务器**

Run:

```powershell
codex mcp list
```

Working directory: `E:\github\godot_3d_test`

Expected: 输出包含 `godot`，其传输方式为 STDIO 且配置状态无解析错误。

- [ ] **Step 3: 重启 Codex 桌面端并确认服务状态**

In Codex desktop: restart after saving configuration, then enter `/mcp` in the composer.

Expected: `godot` appears as an enabled connected server.

- [ ] **Step 4: 运行低风险连接验证**

In Codex desktop: invoke the Godot version or project information tool with project path `E:\github\godot_3d_test`.

Expected: 返回本机 Godot 版本或包含 `project.godot` 的有效项目结构；不调用创建、修改、运行或停止项目的工具。

- [ ] **Step 5: 进行最终工作树审计**

Run:

```powershell
git status --short
git check-ignore -v tools/godot-mcp/node_modules/example
Test-Path tools/godot-mcp/.git
```

Expected: 源码、构建产物、`UPSTREAM.md`、`.codex/config.toml` 与 `.gitignore` 均由根仓库可见；依赖目录被忽略；最后输出 `False`。
