# 运行时配置文件

[English](configuration-files.md) | 中文

## 概述

DSH 的运行时配置来自若干文件，而不是一个统一的设置文件：`$DSH_HOME/profiles/<name>/` 下的 profile 目录、两个 `cordis.patch.yml` patch 层、两个 `.env` 层、加密凭据文件、启动器标志，以及 Web 服务的监听地址与端口。本页列出每个文件、它控制的内容，以及两种 YAML 方言中每个字段的含义。单个插件的设置不在此重复：生成的[配置目录](../../config-catalog.zh.md)是每个插件 `config:` 的权威字段清单，每个包的 README 也各自记录了自己的配置。

## 目录

- [配置存放位置](#where-configuration-lives)
- [Profile 目录](#the-profile-directory)
- [Patch 层与优先级](#patch-layers-and-precedence)
- [条目字段](#entry-fields)
- [Patch 字段](#patch-fields)
- [JavaScript 表达式](#javascript-expressions)
- [环境文件](#environment-files)
- [凭据与设置](#credentials-and-settings)
- [启动器标志](#launcher-flags)
- [Web 服务监听地址与端口](#web-service-listen-address-and-port)
- [环境变量](#environment-variables)
- [仓库工具配置](#repository-tooling)
- [延伸阅读](#further-exploration)

<a id="where-configuration-lives"></a>
## 配置存放位置

| 文件 | 配置内容 |
|---|---|
| `$DSH_HOME/profiles/<name>/package.json` | 已安装的插件包，以及有序的 bundle 列表 `dsh.profile.bundles` |
| `$DSH_HOME/profiles/<name>/cordis.yml` | Loader 根文件；每次启动都会被重写，不要手工编辑 |
| `$DSH_HOME/profiles/<name>/cordis.patch.yml` | 该 profile 自己的 patch 层 |
| `$DSH_HOME/profiles/<name>/pnpm-workspace.yaml` | 安装插件时的 pnpm 行为，包括 `allowBuilds` |
| `$DSH_HOME/profiles/<name>/compatibility.json` | 针对不兼容插件的精确版本豁免 |
| `$DSH_HOME/cordis.patch.yml` | 所有 profile 共享的本机 patch 层 |
| `--patch <path>` overlay | 命令行上一次性传入的 patch 层 |
| `<调用目录>/.env` 与 `$DSH_HOME/.env` | 环境变量 |
| `$DSH_HOME/.credentials.yaml` | API 密钥等加密密钥 |

这些文件在主目录中的位置见 [Harness 主目录](./harness-home.zh.md)。

<a id="the-profile-directory"></a>
## Profile 目录

DSH 启动时挂载的一切都来自一个 profile 目录。Profile 只在创建时初始化一次，之后就只做修改。

### `package.json`

```json
{
  "name": "dsh-profile-web",
  "private": true,
  "dependencies": {},
  "dsh": { "profile": { "bundles": ["@deepseek-ai/dsh-base", "@deepseek-ai/dsh-web-app"] } }
}
```

- `dependencies` — 安装到该 profile 的每个插件包。`dsh plugin --profile <name> add …` 与 `remove` 通过 pnpm 写入这里。
- `dsh.profile.bundles` — 有序的 bundle 包列表，其 patch 层按此顺序合成条目树。每次包操作成功后 `dsh plugin` 都会重新校准该列表，因此声明了 bundle patch 的插件会自动加入这一层叠。

### `cordis.yml`

DSH 在每次启动时用空条目列表和一句说明重写该文件。它的唯一作用是给 Loader 一个真实的 include 根，把相对路径锚定在 profile 目录中。请改为编辑 `cordis.patch.yml`。

### `cordis.patch.yml`

顶层 YAML 数组，元素是 patch 条目；profile 创建时写入 `[]`，之后永远不会被覆盖。你要替换某一行的配置、禁用某一行或插入新行，都在这里进行。空文件或只含注释的文件会导致启动失败——「没有 patch」要写成 `[]`。在 Web UI 中保存的设置也写入这里。

### `pnpm-workspace.yaml`

初始化内容为：

```yaml
packages:
  - .

nodeLinker: hoisted
autoInstallPeers: false
```

- `packages` — profile 目录本身就是它自己的 pnpm workspace 根。
- `nodeLinker: hoisted` — 安装成扁平的 `node_modules`，而不是 pnpm 默认的符号链接布局。
- `autoInstallPeers: false` — 不自动安装插件的 peer 依赖。
- `allowBuilds` — 当 pnpm 拦截 Git 托管插件的 `prepare` 脚本时会打印这个键。把打印出的条目复制到这里即允许该构建，然后重新执行安装。

### `compatibility.json`

记录授予那些声明要求不包含当前 DSH 的插件的精确版本豁免：

```json
{
  "@ebony-vinyl/dsh-our-free-model@2.9.1": ["0.2.3-alpha.2"]
}
```

- 每个键是一个精确的 `package-name@version`；每个值是为它批准的精确 DSH 版本列表。两侧都不继承，因此升级插件或升级 DSH 都会清除该许可。
- 该文件由 `dsh plugin … allow-version` 与 `revoke-version` 写入，不要手工编辑——见[处理版本不匹配](./installing-plugins.zh.md#handle-a-version-mismatch)。
- 文件缺失表示不授予任何许可。文件损坏不会阻止启动：能解析的记录仍然生效，而文件会变为只读，直到你手工修复。

<a id="patch-layers-and-precedence"></a>
## Patch 层与优先级

条目树以一个空根为基础合成。优先级从低到高：

1. 各 bundle 的 patch，按 `dsh.profile.bundles` 的顺序。
2. profile 的 `cordis.patch.yml`。
3. 主目录级的 `$DSH_HOME/cordis.patch.yml`。
4. 各个 `--patch <path>` overlay，按 argv 顺序。
5. 遥测开关：任意非空的 `DSH_TELEMETRY_DISABLED` 会禁用 `session-telemetry-otel` 行。

较后的层按行取胜：它的键替换目标行对应的键，而 `config` 会替换该行完整的配置值，而不是按键合并。没有匹配到任何行的 patch 会在 stderr 报告并被跳过，因此写错 id 只会让组合保持原样，不会中断启动。精确的合成、优先级与热重载规则见 [`dsh` CLI 行为参考](../../../apps/cli/reference/README.zh.md#profile-boot)。

<a id="entry-fields"></a>
## 条目字段

合成树中的每一行——bundle patch 中的行、`insert` 下的行，或原始 `cordis.yml` 中的行——都接受这些字段：

| 字段 | 含义 |
|---|---|
| `id` | 该行在整棵树中的稳定标识。patch 通过它定位行，配置修改也会回写到拥有该行的文件。插入行省略时会自动生成。 |
| `name` | Loader 为该行导入的模块说明符。插入行可以写绝对路径、file URL 或包名。 |
| `config` | 插件自己的配置对象；其字段属于该插件，见[配置目录](../../config-catalog.zh.md)。若该行是 group，则 `config` 是嵌套的条目标列表。 |
| `group` | 为 `true` 时表示这是一个嵌套 group，其子行就是 `config` 中的条目。 |
| `disabled` | 为 `true` 时该行及其后代不会运行。可接受 `!!js` 表达式，并在每次挂载决策时重新求值。 |
| `inject` | 该行需要的服务：一组服务名，或用于配置服务拦截的对象。 |
| `isolate` | 服务名到 realm 的映射：`true` 为该行提供私有 realm，字符串标签则把所有使用同一标签的行并入共享 realm。 |
| `intercept` | 该行的服务拦截器配置。 |

<a id="patch-fields"></a>
## Patch 字段

一个 patch 就是 `cordis.patch.yml`、bundle patch 或 overlay 数组中的一个元素：

| 字段 | 含义 |
|---|---|
| `id` | 选中要修改的行。除 `insert` 之外的每个 patch 都必须有它；没有匹配到任何行时输出 `patch: entry <id> not found`。 |
| `insert` | 要新增的行。不带 `id` 时追加到顶层列表；带 `id` 时追加到该 id 指定的 group。 |
| `name` | 对目标行模块说明符的断言。与目标不一致时，该 patch 被跳过，并给出同时列出两个值的警告。 |
| `config` | 替换目标行完整的配置值。 |
| `group`、`disabled`、`inject`、`isolate`、`intercept` | 覆盖目标行对应的字段。 |
| 其他任意键 | 直接复制到目标行上。 |

<a id="javascript-expressions"></a>
## JavaScript 表达式

插件 `config` 内的值以及条目的 `disabled` 可以是 `!!js` 表达式而非字面量；Loader 在挂载或重新判定该行时求值。要写 `!!js`，绝不能写 `!js`。其他条目元数据保持字面量，因此依赖环境的组合要改用 overlay。[Cordis 入门](../../cordis-primer.zh.md#loader-configuration)负责求值规则，[配置 schema 转储](../../../apps/cli/reference/README.zh.md#config-schema-dump)则说明 `--dump-config-schema` 对表达式报告了什么。

<a id="environment-files"></a>
## 环境文件

DSH 最多读取两个 `.env` 文件，进程环境优先于这两者：

1. 继承的进程环境。
2. `<调用目录>/.env` —— 项目层。
3. `$DSH_HOME/.env` —— 本机层。

决定进程如何启动的名字——`PATH`、`NODE_OPTIONS`，以及 `DSH_*`、`XDG_*` 与各类加载器注入名——在任何 `.env` 文件中都会被拒绝，请改为导出。代理名（`HTTP_PROXY`、`HTTPS_PROXY`、`ALL_PROXY`、`NO_PROXY`，不区分大小写）与 DeepSeek 端点名（`DEEPSEEK_BASE_URL`、`DEEPSEEK_SEARCH_BASE_URL`，必须完全按此拼写）只允许出现在主目录文件中，因为项目 `.env` 会随 clone 一起到来。DSH 会先校验两个文件再应用其中任何一个，因此被拒绝的名字不会留下半应用状态。[让 DSH 使用网络代理](./network-proxy.zh.md)介绍代理相关的取值。

<a id="credentials-and-settings"></a>
## 凭据与设置

- `$DSH_HOME/.credentials.yaml` 保存 API 密钥等密钥，静态加密，不适合手工编辑。在**设置**中保存密钥会写入该文件。
- 在 Web UI 中编辑的设置会写入当前 profile 的 `cordis.patch.yml`，挂在拥有该设置的那个条目 id 下；不存在独立的设置文件。
- `$DSH_HOME/settings.yaml.imported` 是旧版全局 `settings.yaml` 的改名副本，其中的分节被一次性导入到同名条目。运行中的组合拒绝的分节只保留在该文件中。

<a id="launcher-flags"></a>
## 启动器标志

| 标志 | 含义 |
|---|---|
| `--profile <name>` | 启动 `$DSH_HOME/profiles/<name>`。`dsh <name>` 是它的缩写。 |
| `--from-default-profile <name>` | 在启动前用随附模板的全新副本替换目标自定义 profile。 |
| `--patch <path>` | 在 profile 层之后再应用一个 patch overlay。可重复；每次只取一个路径。 |
| `--dump-config` | 打印包含用户层与 overlay 的合成树并退出。 |
| `--dump-default-config` | 只打印 bundle 层，不含用户层与 overlay。 |
| `--dump-config-schema` | 打印条目与 patch 的 JSON Schema，而非配置值。 |

启动器只解析到它不认识的第一个 token；其后的内容全部属于被启动的应用，因此 `--patch` 与三个转储标志必须放在前面。三个转储标志互斥。见[生成的 CLI 帮助](../../cli-help.zh.md)与 [`dsh` CLI 行为参考](../../../apps/cli/reference/README.zh.md)。

<a id="web-service-listen-address-and-port"></a>
## Web 服务监听地址与端口

Web 应用在上一节的启动器标志之外还提供自己的标志：

| 标志 | 含义 |
|---|---|
| `--host <host>` | 绑定本机某个网卡的一个具体 IPv4 或 IPv6 字面量。 |
| `--port <port>` | 监听端口；`0` 表示让操作系统分配一个空闲端口。 |

```sh
pnpm dsh --profile web --host 192.168.1.100 --port 8080
```

这两个标志填充 `webStartup` 服务，`webserver` 行再读取它并附带部署回退值，默认的 `127.0.0.1:3080` 就来自这里：

```yaml
- id: webserver
  name: '@deepseek-ai/dsh-host-webserver'
  inject: [webStartup]
  config:
    host: !!js ctx.webStartup.host ?? '127.0.0.1'
    port: !!js ctx.webStartup.port ?? 3080
```

要让改动持久生效，请从 profile 的 `cordis.patch.yml` 或主目录级文件里 patch 这一行，而不是每次启动都传标志：

```yaml
- id: webserver
  config:
    host: 192.168.1.100
    port: 8080
```

patch 会替换该行完整的 `config`，因此这样写下的字面量 `host` 或 `port` 同时也会去掉它旁边的回退表达式，对应的标志就不再生效。想保留标志的作用，就要保留表达式。

该行的 `host` 会在加载时拒绝未指定地址——IPv4 any、IPv6 any，以及 IPv4 any 的 IPv4 映射形式——因为同时绑定所有网卡会被拒绝。写非 loopback 字面量会用明文 HTTP 服务该字面量所在的网络，应用会在启动时报告这一点。

其余 `Config` 字段——`tls`、`compression`、`compressionLevel` 与 `compressionThresholdBytes`——见 [Web 服务子系统页](../../subsystems/web-server.zh.md#config)与[配置目录](../../config-catalog.zh.md)。

`dsh desktop` 由自己的 host 进程以 loopback 和操作系统分配的端口启动同一个服务器，因此没有对应的标志。

<a id="environment-variables"></a>
## 环境变量

这些变量从进程环境、环境文件或插件配置中读取，具体来源由各自链接的归属文档说明：

| 变量 | 作用 |
|---|---|
| `DSH_HOME` | Harness 主目录；默认 `~/.dsh`。空白值视为未设置。 |
| `DSH_AGENTS_HOME` | 用户级指令目录；默认 `~/.agents`。 |
| `DEEPSEEK_API_KEY` | DeepSeek 模型 API 密钥。通常改为在**设置 → 模型**中填写。 |
| `DEEPSEEK_BASE_URL` | 备用的 DeepSeek 端点；只能来自主目录 `.env` 或导出。 |
| `DEEPSEEK_SEARCH_BASE_URL` | 旧版 Messages 搜索端点。 |
| `HTTP_PROXY`、`HTTPS_PROXY`、`ALL_PROXY`、`NO_PROXY` | 出站代理；见[网络代理](./network-proxy.zh.md)。 |
| `NODE_EXTRA_CA_CERTS` | 供 TLS 拦截型代理使用的额外信任锚；Node 只在进程启动时读取。 |
| `DSH_TELEMETRY_DISABLED` | 任意非空值都会禁用 OpenTelemetry 上传行。 |
| `DSH_TELEMETRY_MODE` | 设为 `DISABLED` 关闭 OpenTelemetry 投递。 |
| `DSH_TELEMETRY_OTLP_URL` | OTLP collector 地址。 |
| `DSH_PERMISSION_MODE` | 没有已存设置时进程回退使用的权限预设。 |

<a id="repository-tooling"></a>
## 仓库工具配置

本页只覆盖运行中的产品。仓库自身的工具配置——TypeScript 工程布局、测试运行器、各类门禁，以及仓库命令读取的变量——属于[开发指南](../../development.zh.md)。

<a id="further-exploration"></a>
## 延伸阅读

- [配置目录](../../config-catalog.zh.md) —— 生成的插件 `config:` 字段清单。
- [Harness 主目录与存储的数据](./harness-home.zh.md) —— 每个配置文件所在的位置。
- [直接安装插件](./installing-plugins.zh.md) —— 如何写入 `package.json` 与 `compatibility.json`。
- [`dsh` CLI 行为参考](../../../apps/cli/reference/README.zh.md) —— 精确的层优先级、标志与关停行为。
- [Cordis 入门](../../cordis-primer.zh.md#loader-configuration) —— `!!js` 求值与 loader 语义。
- [编写插件的 Config](../develop/basic/config.zh.md) —— `config:` 的另一侧如何编写。

## 开发备注

None.
