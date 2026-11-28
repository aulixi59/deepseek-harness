# Install a plugin directly

English | [中文](installing-plugins.zh.md)

## Summary

DSH plugins are installed into a profile (an ordered stack of plugin bundles) and loaded when that profile boots. The [plugin index guide](./plugin-market.md) covers browsing a published index in the **Discover** tab. This guide covers installing a plugin you already know the source of: a Git repository URL, a local directory, or an npm package. The examples use [`dsh-our-free-model`](https://github.com/Ebony-Vinyl/dsh-our-free-model), a third-party LLM adapter, but the same commands apply to any plugin.

## Table of Contents

- [Choose a profile](#choose-a-profile)
- [Install from the Web UI](#install-from-the-web-ui)
- [Install from the CLI](#install-from-the-cli)
- [Handle a version mismatch](#handle-a-version-mismatch)
- [Verify the installation](#verify-the-installation)
- [Common pitfalls](#common-pitfalls)
- [Further Exploration](#further-exploration)

<a id="choose-a-profile"></a>
## Choose a profile

A plugin belongs to one profile. The shipped profiles are `web`, `headless`, `tui`, and `desktop`; Desktop initializes its profile on first launch. Most users install into `web` or `desktop`. The examples below use `web`; replace it with your target profile.

<a id="install-from-the-web-ui"></a>
## Install from the Web UI

Open **Plugins → Installed → Add plugin**, paste the source, and confirm. The source can be an `https:` Git repository URL, a local directory path, or an npm package spec. DSH resolves the source, runs compatibility checks, and installs the plugin into the active profile.

For `dsh-our-free-model`, paste:

```text
https://github.com/Ebony-Vinyl/dsh-our-free-model
```

<a id="install-from-the-cli"></a>
## Install from the CLI

The `dsh plugin` command forwards its arguments to pnpm inside the profile directory, so any pnpm package spec works: a Git URL, a local path, or an npm package name.

**From a Git repository** (the recommended source for `dsh-our-free-model`, since the author publishes from this repo):

```sh
pnpm dsh plugin --profile web add https://github.com/Ebony-Vinyl/dsh-our-free-model
```

**From a scoped npm package** (use the author's scoped name, not the bare name — see [Common pitfalls](#common-pitfalls)):

```sh
pnpm dsh plugin --profile web add @ebony-vinyl/dsh-our-free-model
```

**From a local directory** (useful while developing a plugin):

```sh
pnpm dsh plugin --profile web add /path/to/your-plugin
```

The CLI prints compatibility warnings when the plugin declares an `engines.dsh` range that excludes the running DSH version; see the next section.

<a id="handle-a-version-mismatch"></a>
## Handle a version mismatch

Each plugin declares which DSH versions it supports through `engines.dsh` in its `package.json` (or, absent that, through its `@deepseek-ai/dsh*` peer dependencies). When the running DSH falls outside that range, installation still proceeds but DSH records the mismatch and the CLI prints a warning with an exact `allow-version` command.

To accept the risk for a specific plugin version and DSH version pair:

```sh
pnpm dsh plugin --profile web allow-version @ebony-vinyl/dsh-our-free-model@2.9.1 --dsh-version 0.2.3-alpha.2 --accept-risk
```

The approval is scoped to that exact package version and DSH version; upgrading either side clears it. List current exemptions with `dsh plugin --profile web version-exemptions`, and revoke one with `dsh plugin --profile web revoke-version <name>@<version> --dsh-version <dsh-version>`.

Allowing an incompatible version can break the application or corrupt session data; only do it for plugins you trust and have tested.

<a id="verify-the-installation"></a>
## Verify the installation

After installing, the plugin appears in **Plugins → Installed** for the target profile. From the CLI, confirm the profile's resolved configuration includes the plugin:

```sh
pnpm dsh --profile web --dump-config
```

For an LLM adapter like `dsh-our-free-model`, also open **Settings → Models** to confirm the adapter's provider is selectable.

<a id="common-pitfalls"></a>
## Common pitfalls

- **Do not use the bare npm name.** For `dsh-our-free-model`, the bare name `dsh-our-free-model` on npm is a third-party repackaging that may not match the author's repository. Use the Git URL or the author's scoped package `@ebony-vinyl/dsh-our-free-model`.
- **Do not edit `cordis.patch.yml` by hand for installed plugins.** A package referenced by `dsh.profile.bundles` loads its own patch layer automatically; registering it again in `cordis.patch.yml` loads the plugin twice.
- **Git-hosted plugins may need a build allowlist.** Plugins that build on install via a `prepare` script are blocked by pnpm until explicitly allowed. When pnpm prints the blocked key, add it under `allowBuilds` in `<profile>/pnpm-workspace.yaml` and re-run the install command.
- **Install into the profile you actually use.** A plugin installed into `web` is not available to `desktop` or `headless`; run the install command with each `--profile` you need.

<a id="further-exploration"></a>
## Further Exploration

- [Plugin indexes](./plugin-market.md) — browse and install from a published index in the **Discover** tab.
- [Model configuration](./providers.md) — configure the provider an installed LLM adapter exposes.
- [`dsh plugin` reference](../../cli-help.md#dsh-plugin) — the full `dsh plugin` help text.

## Dev Note

None.
