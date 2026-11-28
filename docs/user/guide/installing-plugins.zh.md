# 直接安装插件

[English](installing-plugins.md) | 中文

## 概述

DSH 插件安装到某个 profile（一组有序的插件 bundle 栈）中，并在该 profile 启动时加载。[插件索引指南](./plugin-market.zh.md)介绍如何在**发现**标签页中浏览已发布的索引。本指南介绍如何安装一个你已经知道来源的插件：Git 仓库 URL、本地目录或 npm 包。示例使用 [`dsh-our-free-model`](https://github.com/Ebony-Vinyl/dsh-our-free-model)（一个第三方 LLM 适配器），但同样的命令适用于任何插件。

## 目录

- [选择 profile](#choose-a-profile)
- [通过 Web UI 安装](#install-from-the-web-ui)
- [通过 CLI 安装](#install-from-the-cli)
- [处理版本不匹配](#handle-a-version-mismatch)
- [验证安装](#verify-the-installation)
- [常见问题](#common-pitfalls)
- [延伸阅读](#further-exploration)

<a id="choose-a-profile"></a>
## 选择 profile

一个插件属于一个 profile。随附的 profile 有 `web`、`headless`、`tui` 和 `desktop`；Desktop 在首次启动时初始化其 profile。大多数用户安装到 `web` 或 `desktop`。下面的示例使用 `web`；请替换为你的目标 profile。

<a id="install-from-the-web-ui"></a>
## 通过 Web UI 安装

打开**插件 → 已安装 → 添加插件**，粘贴来源并确认。来源可以是 `https:` Git 仓库 URL、本地目录路径或 npm 包规格。DSH 会解析来源、运行兼容性检查，并将插件安装到当前活动的 profile。

对于 `dsh-our-free-model`，粘贴：

```text
https://github.com/Ebony-Vinyl/dsh-our-free-model
```

<a id="install-from-the-cli"></a>
## 通过 CLI 安装

`dsh plugin` 命令将其参数转发给 profile 目录内的 pnpm，因此任何 pnpm 包规格都可用：Git URL、本地路径或 npm 包名。

**从 Git 仓库安装**（推荐用于 `dsh-our-free-model`，因为作者从该仓库发布）：

```sh
pnpm dsh plugin --profile web add https://github.com/Ebony-Vinyl/dsh-our-free-model
```

**从限定作用域的 npm 包安装**（使用作者的限定作用域名，不要用裸名——见[常见问题](#common-pitfalls)）：

```sh
pnpm dsh plugin --profile web add @ebony-vinyl/dsh-our-free-model
```

**从本地目录安装**（开发插件时有用）：

```sh
pnpm dsh plugin --profile web add /path/to/your-plugin
```

当插件声明的 `engines.dsh` 范围不包含当前运行的 DSH 版本时，CLI 会打印兼容性警告；见下一节。

<a id="handle-a-version-mismatch"></a>
## 处理版本不匹配

每个插件通过其 `package.json` 中的 `engines.dsh`（如果没有，则通过其 `@deepseek-ai/dsh*` peer 依赖）声明它支持哪些 DSH 版本。当运行中的 DSH 不在该范围内时，安装仍会进行，但 DSH 会记录不匹配，CLI 会打印一条带有精确 `allow-version` 命令的警告。

要为特定的插件版本和 DSH 版本对接受风险：

```sh
pnpm dsh plugin --profile web allow-version @ebony-vinyl/dsh-our-free-model@2.9.1 --dsh-version 0.2.3-alpha.2 --accept-risk
```

该批准仅限于那对精确的包版本和 DSH 版本；升级任一方都会清除它。用 `dsh plugin --profile web version-exemptions` 列出当前的豁免，用 `dsh plugin --profile web revoke-version <name>@<version> --dsh-version <dsh-version>` 撤销一条。

允许不兼容版本可能导致应用崩溃或会话数据损坏；只对你信任并已测试过的插件这样做。

<a id="verify-the-installation"></a>
## 验证安装

安装后，插件会出现在目标 profile 的**插件 → 已安装**中。从 CLI 可以确认 profile 的已解析配置包含该插件：

```sh
pnpm dsh --profile web --dump-config
```

对于像 `dsh-our-free-model` 这样的 LLM 适配器，还应打开**设置 → 模型**，确认适配器的提供方可选。

<a id="common-pitfalls"></a>
## 常见问题

- **不要使用裸 npm 名。** 对于 `dsh-our-free-model`，npm 上的裸名 `dsh-our-free-model` 是第三方重新打包的版本，可能与作者仓库不一致。请使用 Git URL 或作者的限定作用域包 `@ebony-vinyl/dsh-our-free-model`。
- **不要手动编辑 `cordis.patch.yml` 来注册已安装的插件。** 被 `dsh.profile.bundles` 引用的包会自动加载其自带的 patch 层；在 `cordis.patch.yml` 中再次注册会把该插件加载两次。
- **Git 托管的插件可能需要加入构建白名单。** 通过 `prepare` 脚本在安装时构建的插件会被 pnpm 阻止，直到显式允许。当 pnpm 打印被阻止的键时，将其添加到 `<profile>/pnpm-workspace.yaml` 的 `allowBuilds` 下，然后重新运行安装命令。
- **安装到你实际使用的 profile。** 安装到 `web` 的插件对 `desktop` 或 `headless` 不可用；对每个需要的 `--profile` 都运行一次安装命令。

<a id="further-exploration"></a>
## 延伸阅读

- [插件索引](./plugin-market.zh.md) — 在**发现**标签页中浏览并安装已发布的索引。
- [模型配置](./providers.zh.md) — 配置已安装的 LLM 适配器暴露的提供方。
- [`dsh plugin` 参考](../../cli-help.zh.md#dsh-plugin) — 完整的 `dsh plugin` 帮助文本。

## 开发备注

无。
