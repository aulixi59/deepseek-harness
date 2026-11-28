# Harness 主目录与存储的数据

[English](harness-home.md) | 中文

## 概述

DSH 把所有用户数据保存在同一个根目录下，即 **harness 主目录**。默认位置是 `~/.dsh`；设置 `DSH_HOME` 环境变量可以改用其他目录。本页从用户角度列出顶层条目及其存储内容。关于会话日志和键值存储的底层机制，见 [会话持久化](../../subsystems/persistence.zh.md) 和 [存储](../../subsystems/storage.zh.md)。

## 目录

- [主目录位置](#where-the-home-is)
- [顶层布局](#top-level-layout)
- [会话](#sessions)
- [Profiles](#profiles)
- [凭据与设置](#credentials-and-settings)
- [附件](#attachments)
- [非会话存储](#non-session-storage)
- [其他条目](#other-entries)
- [备份或迁移主目录](#back-up-or-move-the-home)
- [延伸阅读](#further-exploration)

<a id="where-the-home-is"></a>
## 主目录位置

Harness 主目录按以下顺序解析，优先级从高到低：

1. 显式配置的路径（部分插件接受该参数）。
2. `DSH_HOME` 环境变量。
3. `~/.dsh`（默认）。

空白或仅含空白的 `DSH_HOME` 视为未设置，因此不会把主目录解析到当前工作目录。

<a id="top-level-layout"></a>
## 顶层布局

```text
~/.dsh/
├── sessions/                 Session event logs, grouped by workspace
├── profiles/                 One directory per profile (web, headless, desktop, …)
├── attachments/              Binary attachments and request images
├── storages/                 Non-session key-value data (domains)
├── speech-to-text/           Downloaded speech-to-text model files
├── .credentials.yaml         Encrypted credentials (API keys, …)
├── settings.yaml.imported    Global settings
└── .anonymous-user-id        Anonymous telemetry identity
```

较新的路径使用分类目录（`config/`、`data/`、`state/`、`cache/`、`backup/`），但上述条目保留其当前位置。

<a id="sessions"></a>
## 会话

```text
sessions/<workspace>/<session-id>/session.jsonl.zstd
```

每个会话是其工作区下的一个目录。工作区名由工作区路径派生。目录内的 `session.jsonl.zstd` 是事件日志：每行一个 [`SessionEvent`](../../subsystems/session.zh.md)，用 Zstandard 压缩。会话头部（版本、创建时间、工作目录、来源等）与日志一同存储。

随附的 provider 是 JSONL 后端；还有一个可选的 SQLite 后端。两者都实现抽象的 [`SessionPersistence`](../../subsystems/persistence.zh.md) 服务，因此目录布局是 JSONL provider 的实现细节。

<a id="profiles"></a>
## Profiles

```text
profiles/<name>/
├── package.json          Installed bundles and plugins, plus dsh.profile.bundles
├── cordis.yml            The profile's plugin composition
├── cordis.patch.yml      User patch layer applied on top of bundles
└── pnpm-workspace.yaml   pnpm configuration (allowBuilds, …)
```

一个 profile 是一组有序的插件 bundle 加上一个可选的用户 patch 层。用 `dsh plugin --profile <name> add …` 安装插件会修改 `package.json`；profile 在启动时加载其 bundle 和 patch 层。不要在 `cordis.patch.yml` 中再次注册 bundle 插件——bundle 已经会加载其自带的 patch 层，再次注册会把该插件加载两次。

<a id="credentials-and-settings"></a>
## 凭据与设置

- `.credentials.yaml` 保存 API Key 等密钥。[凭据](../../subsystems/credentials.zh.md)子系统在静态存储时加密值；该文件不可人工阅读。
- `settings.yaml.imported` 是旧版 `settings.yaml` 的改名副本；你在 Web UI 中编辑的设置改为写入当前 profile 的 `cordis.patch.yml`。
- `.anonymous-user-id` 是单个文件，保存用于遥测的匿名身份；它不与你的账户关联。

<a id="attachments"></a>
## 附件

```text
attachments/v1/
├── objects/<2-hex-chars>/<full-hash>     Content-addressed binary objects
├── request-images/                        Images sent in model requests
└── tmp/                                   Temporary upload staging
```

附件使用内容寻址：对象的路径由其哈希派生，因此相同的字节只存储一次。对象永远不会原地修改；新上传会写入新路径。

<a id="non-session-storage"></a>
## 非会话存储

```text
storages/
├── session_projcache.json            Whole-document domain (session projection cache index)
├── session_projcache/sessions/*.json Per-record domain (one projection per session)
└── workspace.json                    Workspace metadata
```

凡是不属于会话事件日志的数据都经过 [存储](../../subsystems/storage.zh.md) 子系统。每个声明它的包注册一个 **domain**，包含名称、版本和记录 schema。随附的后端是 `json`（每个 domain 一个文件）和 `sqlite`（一个数据库）。`session_projcache` domain 使用 `per-record` 布局，因此每个会话的投影是独立的文件。

`storages/` 目录是 JSON 后端的磁盘表示；切换到 SQLite 后端会把相同的 domain 存到一个数据库文件中。

<a id="other-entries"></a>
## 其他条目

- `speech-to-text/` 保存已下载的语音转文本模型文件（例如 SenseVoice）。这些文件较大且可以重新下载，因此类似缓存，但 harness 默认将它们放在主目录下。
- 插件特有数据可能出现在顶层或某个分类目录下；每个插件拥有自己的布局。

<a id="back-up-or-move-the-home"></a>
## 备份或迁移主目录

由于所有用户数据都在同一个根目录下，备份整个 `~/.dsh` 目录即可。要迁移它，把 `DSH_HOME` 设为新位置，并在启动 DSH 之前把目录复制过去。不要在 DSH 运行时复制——会话日志和存储文件在使用过程中会被写入，不完整的副本可能不一致。

<a id="further-exploration"></a>
## 延伸阅读

- [会话持久化](../../subsystems/persistence.zh.md) — `SessionPersistence` 服务、JSONL 后端、刷盘检查点和崩溃恢复。
- [存储](../../subsystems/storage.zh.md) — `ctx.storage` 中心、后端和 domain 声明。
- [凭据](../../subsystems/credentials.zh.md) — 密钥如何加密和存储。
- [直接安装插件](./installing-plugins.zh.md) — 插件如何落到 `profiles/<name>/`。

## 开发备注

无。
