[English](README.md) | **简体中文**

# dsh-superagent

> **仅供参考的研究原型，不是 DeepSeek 的官方产品。** 这份代码脱胎于团队日常开发，大量工程由编码 agent 完成。请把它当研究代码，不要当生产就绪的软件：里面仍可能有 bug，编码风格与工程实践也不统一。用之前先自己读、自己改。
>
> 对外发布时做过适配，因此它与内部版本、也与《Exploring Super-agent Design: Towards a More Autonomous Agent System》里描述的实现在细节上不同；文章中有些设计是未来方向，这个原型里并没有实现。

dsh-superagent 是面向**单个 GitHub 仓库**的主动式编码 agent，打包成 [DeepSeek Harness](https://www.deepseek.com/en/harness/) 的 bundle。它监听 GitHub（可选再加飞书），当被允许的人向它派活时，开一张工单、在自己的 agent 会话和自己的目录里干活，然后回到原来的对话里交付——通常是一个 pull request。管理面板只显示需要人来处理的东西。

它同时也是一种与 agent 共事的方式：**占用尽量少的人类注意力，交付尽量多的价值。** 一个能替整个团队动手的 agent，也能消耗整个团队的注意力。所以它只在你要求它、或团队写下的规则允许时才动手；只在必须有人行动、或有人能用上结果时才说话。原则与它对操作者的要求见 [docs/000-philosophy.md](docs/000-philosophy.md)。

本仓库是 `deepseek-ai/dsh-superagent-prototype` 的本地副本，额外打了 5 处 Windows 兼容补丁；本机已按 `superagent` profile 配好，面板在 `http://127.0.0.1:3082`（见下文「在本机运行」与「本副本的 Windows 改动」）。

## 它怎么工作

一条消息进来，先分清「这是不是在对 agent 说话」：被 @ 到机器人账号，或者直接私信，才算 addressed；再对照每个 Source 自己的 allowed list 判断发言者身份。Gate 给出 `explicit` / `inferred` 强度，模型侧的 Assessment 给出 `accept` / `stop` / `ignore` / `unavailable` 四种 Decision。只有 `accept` 才会原子地创建 Ticket、Mandate、Subscription 和第一个 Assignment，然后交给执行器。

执行器为每张 Ticket 起一个独立的 DSH Session、一个独立的工作目录，worker 干活、上报（`progress` / `waiting` / `ready` / `blocked` / `failed` / `dropped`），结果经 Outbox 回到原 Thread——回复、或者开 PR。过程中它不出声，除非需要人做决定。

主动工作被单独关着闸：默认 accept mode 是 `observe`，模型判为「该接」的活只被记成 ignore 并标 `would accept`，不真的开工；团队复核记录后，由人把它切成 `auto`。

## 核心概念

| 概念 | 一句话 |
| --- | --- |
| Source | 事件来源（GitHub、飞书）。kind 是可复用实现，instance 是一份具体配置 |
| Trigger | Source 产出的一条不可变事件；同一 Trigger 被多次 accept 也只生成一张 Ticket |
| Thread | 按时间排序的 Trigger；同一时刻最多一个 Eval 在其上运行 |
| Eval | 两层：Gate（确定性准入）+ Assessment（模型研判），本身无状态 |
| Mandate | accept 授予的东西：Policy 版本、scope、强度、命中的规则、发送者身份 |
| Ticket | 被授权的工作单元，只有 Eval 能创建；人再说话可以把它从 `ended` 拉回 `open` |
| Assignment | Ticket 与一个执行器实例的绑定，`pending` → `running` → `ended` |
| Report | worker 的回报：`progress` / `waiting` / `ready` / `blocked` / `failed` / `dropped` |

Human 本身不是领域概念：所有人通过 Trigger 与 Mandate 进入系统。

## 在本机运行（Windows）

`package.json` 里钉死了三件事：Node.js `^22.19.0 || >=24`、DSH `^0.2.1-alpha.2`（`engines.dsh`）、包管理器 `pnpm@11.7.0`。另外需要一个对目标仓库有写权限的 GitHub 账号和 `gh` CLI（文档要求 2.48 以上，且不支持 GitHub Enterprise Server）。飞书是可选项，要用就得装 `lark-cli` 并把 strict-mode 设成 `bot`——host 会拒绝一个能以用户身份动作的 CLI。

本机的 profile 是 `superagent`，配置文件在 `D:\Deepseek-harness\.dsh\profiles\superagent\cordis.patch.yml`：webserver 监听 `127.0.0.1:3082`，`stateDir` 指向 `D:\DS_SA\.state`。

启动：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File 'D:\DS_SA\start-superagent.ps1'
```

它等价于设好 `DSH_HOME=D:\Deepseek-harness\.dsh` 后跑 `dsh --profile superagent`。起来之后打开 `http://127.0.0.1:3082`，在左侧边栏点 **Superagent** 进管理面板。

仓库里那个 `scripts/dsh-superagent` 是 POSIX 版：它用 `python3` + `tmux` + `fcntl` 管进程，Windows 上跑不了，本机才改用上面那个 ps1。别在 Windows 上试着调它。

第一次接入要做的事：面板里 **Settings → Sources** 填 `owner/name` 和 `gh`（或其 wrapper）的绝对路径，**Eval** 里加 allowed list 并选 accept mode，**Execution** 里填目录根与 prepare 命令。上游把整套流程写成了给 agent 读的脚本，见 [SETUP.md](SETUP.md)。

## 配置

`dsh-superagent` 插件入口只认四个键，多写会直接报错（`machineOf` 会拒绝未知键并指出老键搬去了哪）：

| 键 | 说明 |
| --- | --- |
| `stateDir` | 必填，绝对路径。数据库、锁、worker 垫片、agent 的 git 配置以及默认的 ticket 目录都在这下面。改它等于重挂插件 |
| `promptMaxChars` | 保存的提示词配置上限，默认 `100000` 字符 |
| `admissionContextMaxPages` | 单次 assessment 最多读几页 Thread 上下文，默认 `10` |
| `admissionContextTimeoutMs` | 单次上下文读取超时，默认 `15000` 毫秒 |

除 `stateDir` 外都是 volatile 字段，改了即时生效，不用重启。

Source 侧的键很少：GitHub 是 `repository` 与 `cli`，飞书只有 `cli`。策略、提示词、执行参数都在面板里配，不落在 `cordis.patch.yml`（bundle 层只 `insert` 插件，不带配置；profile 层负责给 `stateDir`）。

## 面板

六个页签：Overview（待处理工单、系统问题、24 小时活动与执行器负载）、Source（各 Source 状态与 24 小时计数）、Trigger（Thread 按 Subscribed / Evaluating / 新触发 / 全部过滤）、Eval（Decision 与理由、命中规则）、Execution（执行器状态、暂停处理、工单按 Open / Pending / Working / Waiting for a Trigger / Ended 过滤）、Settings（Sources / Eval / Execution / Prompts / Deployment，每组带保存历史）。界面有中文，`locale/zh.json`。

面板的设计约束是「安静」：健康状态不占空间，只有确实需要人动手的事才被推到前面。

## 架构与目录

| 路径 | 职责 |
| --- | --- |
| `src/core/` | 领域层。`Engine` 是 Triggers / Threads / Decisions / Tickets / Assignments 的唯一写者，方法同步、每命令一个事务；内部拆成 Intake、Evals、Tickets、Assignments、Replies |
| `src/app/` | `Runtime` 是组合根（先取目录锁再开库），以及 Store（SQLite）、Effects（持久副作用队列）、Sessions、Settings、Prompts、Setup、Notices、迁移 |
| `src/executor/` | `DshExecutor`：每张 Ticket 一个 DSH Session、一个目录，`WorkerSlots` 限并发 |
| `src/sources/` | Source 扩展面：registry / kind / host，以及 `github.ts`、`feishu*.ts` 两个实现 |
| `src/client/` | React 管理面板，构建产物是 `lib/client.js` |
| `src/infra/` | CLI 传输、进程环境与 worker 垫片、健康看板 |
| `prompts/` | 提示词原文（admission、dispatch、handoff、replies、team/communication…）。面板里能改，带版本与回落 |
| `skills/` | 内置 skill：`dsh-superagent-github`、`dsh-superagent-feishu` |
| `locale/` | 面板文案，`en.json` / `zh.json` |
| `docs/` | 000–008 的设计文档，英文，按序号读 |
| `tests/` | vitest 用例 |

bundle 里还挂了两个专用 agent preset，都不供手动选择：`dsh-superagent-worker`（执行器 Session）和 `dsh-superagent-router`（主 Session，负责评估与路由）。两者都把前台命令与任务等待压到 5 秒——超时就转后台，免得一个长命令挡住下一条候选。

一次请求的完整链路（术语保持原文）：Source 产出 `Trigger` → `Engine.receive` → `Intake` 入库并投给订阅的 Ticket、进 `Eval` → Gate 定强度与 MandateBasis（`addressed` / `followup` / `admission` / `bot`）→ Assessment 经 `assessment` effect 进主 Session → `Decision` → accept 时原子建 Ticket + Mandate + Subscriptions + Assignment → `launch` effect → `DshExecutor` 起 Session → Inputs 经 `delivery` → worker 的 Report / question → `Replies` → `Outbox.send` → `reply` effect → `SourceRegistry.send` → Channel 回 `sent` / `gone`。

## 数据与状态

全部落在 `stateDir` 下：

- `orchestrator.sqlite`——唯一的库，只有 Store 打开。表有 `trigger`、`disposition`、`trigger_thread`、`thread`、`ticket`、`decision`、`effect`、`outbox`、`kv`。`SCHEMA_VERSION` 只增，当前 11，`src/app/migration.ts` 负责 10 → 11 的一次性迁移，更老的库直接拒启。
- `worker-bin/`——worker 用的垫片，Windows 下是 `gh.cmd` 和 `lark-cli.cmd`：先把自己从 PATH 里剔掉，再 exec 真实 CLI，避免自我递归，也顺手挡住 `blockedCommands` 里的命令。
- `worker-gitconfig`——替代全局 git 配置，GitHub 凭证走 `gh auth git-credential`。
- 目录锁、以及默认放在这里的各 Ticket 工作目录。

配置快照也存在 `kv` 里：`settings-revision`、`settings-block-revision:<block>`、`prompt-revision`、`prompt-version:<n>` 等等。读缓存是内存里的 `TextCache`，重启就没了。

## 本副本的 Windows 改动

相对 origin 只有 5 个文件有实质差异（其余 diff 是 CRLF 换行噪声）：

1. `src/app/sessions.ts`——`noWait` 同时识认 `pwsh`；主 Session 的工具白名单按实际注册到的工具过滤（`bash` 换成 `pwsh` 后不能硬写死名单）。
2. `src/deployment.ts`——`workerProbe` 在 Windows 下把 POSIX 的 `env VAR=VAL ...` 前缀改成 env 字典透传，`.cmd` / `.bat` 经 `cmd.exe /d /s /c` 调用。
3. `src/executor/dsh.ts`——prepare 命令在 Windows 上用 `pwsh -NoProfile -Command`，不再用 `sh -c`。
4. `src/infra/commands.ts`——`.cmd` / `.bat` 走 `shell: true`，否则 Node 直接 exec 批处理会失败。
5. `src/infra/environment.ts`——worker 垫片在 Windows 写成 `.cmd`（PATH 剔除改成 `set "PATH=%PATH:dir;=%"`）；识别自有文件时兼容 CRLF 与 `REM` 前缀；credential helper 的路径转正斜杠（Git for Windows 用内置 sh 执行 `!` 开头的 helper，反斜杠会被吃掉）；`verifyEnvironment` 在 Windows 下归一化路径比较。

## 安全与权限

两个 agent preset 都以 `danger-full-access`、按操作者的 OS 用户身份运行。wrapper 只决定 agent 用哪套凭证，**它不隔离进程**——真要隔离，得给它一个专用 OS 账户。

setup 会剥掉名字里含 `KEY` / `PASSWORD` / `SECRET` / `TOKEN` 的环境变量，`GH_TOKEN` 和 `GITHUB_TOKEN` 会被移除；worker 看到的是 `worker-gitconfig`，个人的 git 配置（例如 HTTP proxy）在 worker 里不生效。管理 API 在 `/orchestrator/api/` 下，请求必须带 `x-orchestrator-request: 1`，跨站 Origin 一律 403。

面板里能改的东西等于能改 agent 的行为边界，**allowed list 从短开始，accept mode 从 `observe` 开始**，看几轮记录觉得对了再放宽。

## 已知限制

- 旧记录不删。`trigger`、`disposition`、`decision`、已结束的 Ticket、outbox receipts 以及 `kv` 里的版本快照都无界增长。
- `DomainEvents` 除 `ticket.ended`、`trigger.requeued`、`thread.unsubscribed` 外没有消费者。
- 通用模块里仍有对 GitHub / 飞书的硬引用：Outbox 的飞书字数限制、`links.ts` 的飞书链接、`resources.ts` 的 `feishu/` + `github/`、`cards.ts` 的 PR 解析。
- 新增一个 Source kind 不会自动获得内置 skill、原始服务记录资源或 PR 绑定，这些都得自己接。
- 升级会迁移数据库，旧版本打不开迁移过的库；回滚只能靠升级前备份 `orchestrator.sqlite`。

## 文档

英文，按序号读，每篇只依赖前面出现过的概念。

- [000 Philosophy](docs/000-philosophy.md)
- [001 Domain model](docs/001-domain.md)
- [002 Authorization](docs/002-authorization.md)
- [003 Execution](docs/003-execution.md)
- [004 Prompts](docs/004-prompts.md)
- [005 Panel](docs/005-panel.md)
- [006 Deployment](docs/006-deployment.md)——手工安装、配置、升级与排障
- [007 Architecture](docs/007-architecture.md)
- [008 Cookbook](docs/008-cookbook.md)——新增一个 Source

## 开发

```powershell
pnpm install
pnpm check     # typecheck + vitest + tsdown 构建
```

`pnpm build` 的产物在 `lib/`，profile 以 `link:` 方式指向本目录，所以改完重跑构建、重启 profile 就生效。

## 许可

[MIT](LICENSE)
