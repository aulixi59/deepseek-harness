# Runtime configuration files

English | [中文](configuration-files.zh.md)

## Summary

DSH reads its runtime configuration from a handful of files rather than from one settings file: the profile directory under `$DSH_HOME/profiles/<name>/`, two `cordis.patch.yml` patch layers, two `.env` layers, the encrypted credentials file, launcher flags, and the Web server's listen address and port. This page lists each file, what it controls, and the meaning of every field in the two YAML dialects. Individual plugin settings are not repeated here: the generated [configuration catalog](../../config-catalog.md) is the authoritative field list for each plugin's `config:`, and every package README documents its own configuration.

## Table of Contents

- [Where configuration lives](#where-configuration-lives)
- [The profile directory](#the-profile-directory)
- [Patch layers and precedence](#patch-layers-and-precedence)
- [Entry fields](#entry-fields)
- [Patch fields](#patch-fields)
- [JavaScript expressions](#javascript-expressions)
- [Environment files](#environment-files)
- [Credentials and settings](#credentials-and-settings)
- [Launcher flags](#launcher-flags)
- [Web service listen address and port](#web-service-listen-address-and-port)
- [Environment variables](#environment-variables)
- [Repository tooling](#repository-tooling)
- [Further Exploration](#further-exploration)

<a id="where-configuration-lives"></a>
## Where configuration lives

| File | What it configures |
|---|---|
| `$DSH_HOME/profiles/<name>/package.json` | Installed plugin packages and the ordered bundle list `dsh.profile.bundles` |
| `$DSH_HOME/profiles/<name>/cordis.yml` | The Loader root; rewritten at every boot and never edited by hand |
| `$DSH_HOME/profiles/<name>/cordis.patch.yml` | The profile's own patch layer |
| `$DSH_HOME/profiles/<name>/pnpm-workspace.yaml` | pnpm behavior during plugin installs, including `allowBuilds` |
| `$DSH_HOME/profiles/<name>/compatibility.json` | Exact-version exemptions for incompatible plugins |
| `$DSH_HOME/cordis.patch.yml` | Machine-local patch layer shared by every profile |
| `--patch <path>` overlay | One-off patch layer passed on the command line |
| `<invoking directory>/.env` and `$DSH_HOME/.env` | Environment variables |
| `$DSH_HOME/.credentials.yaml` | Encrypted secrets such as API keys |

The [harness home](./harness-home.md) page shows where these files sit in the home directory.

<a id="the-profile-directory"></a>
## The profile directory

Everything DSH mounts at startup comes from one profile directory. A profile is initialized once and then only edited.

### `package.json`

```json
{
  "name": "dsh-profile-web",
  "private": true,
  "dependencies": {},
  "dsh": { "profile": { "bundles": ["@deepseek-ai/dsh-base", "@deepseek-ai/dsh-web-app"] } }
}
```

- `dependencies` — every plugin package installed into this profile. `dsh plugin --profile <name> add …` and `remove` write here through pnpm.
- `dsh.profile.bundles` — the ordered list of bundle packages whose patch layers compose the tree, applied in exactly this order. `dsh plugin` reconciles the list after every successful package operation, so a plugin that declares a bundle patch joins the stack by itself.

### `cordis.yml`

DSH rewrites this file at every boot with an empty entry list and a comment saying so. It exists only to give the Loader a real include root that anchors relative paths in the profile directory. Edit `cordis.patch.yml` instead.

### `cordis.patch.yml`

A top-level YAML array of patch entries, written as `[]` when the profile is created and never overwritten afterwards. This is where you replace a row's configuration, disable a row, or insert new rows. An empty or comments-only file fails boot — express "no patches" as `[]`. Settings saved in the Web UI are written here too.

### `pnpm-workspace.yaml`

Initialized as:

```yaml
packages:
  - .

nodeLinker: hoisted
autoInstallPeers: false
```

- `packages` — the profile directory is its own pnpm workspace root.
- `nodeLinker: hoisted` — install into a flat `node_modules` instead of pnpm's default symlink layout.
- `autoInstallPeers: false` — a plugin's peer dependencies are not installed automatically.
- `allowBuilds` — the key pnpm prints when it blocks a Git-hosted plugin's `prepare` script. Copy the printed entry here to allow that build, then re-run the install.

### `compatibility.json`

Records the exact-version exemptions granted to plugins whose declared DSH requirement excludes the running DSH:

```json
{
  "@ebony-vinyl/dsh-our-free-model@2.9.1": ["0.2.3-alpha.2"]
}
```

- Each key is an exact `package-name@version`; each value is the list of exact DSH versions approved for it. Neither side is inherited, so upgrading the plugin or DSH clears the permission.
- The file is written by `dsh plugin … allow-version` and `revoke-version`, not by hand — see [Handle a version mismatch](./installing-plugins.md#handle-a-version-mismatch).
- A missing file grants nothing. A malformed one never blocks startup: the records that parse still apply, and the file becomes read-only until you repair it by hand.

<a id="patch-layers-and-precedence"></a>
## Patch layers and precedence

The entry tree is composed over an empty root. From lowest precedence to highest:

1. Each bundle's patch, in `dsh.profile.bundles` order.
2. The profile's `cordis.patch.yml`.
3. The home-level `$DSH_HOME/cordis.patch.yml`.
4. Each `--patch <path>` overlay, in argv order.
5. The telemetry switch: any non-empty `DSH_TELEMETRY_DISABLED` disables the `session-telemetry-otel` row.

A later layer wins per row. Its keys replace the target row's keys, and `config` replaces the row's whole config value rather than merging keys. A patch that names no existing row is reported on stderr and skipped, so a typo leaves the composition unchanged instead of stopping the boot. The [CLI behavior reference](../../../apps/cli/reference/README.md#profile-boot) states the exact composition, precedence, and reload rules.

<a id="entry-fields"></a>
## Entry fields

Every row of a composed tree — a row in a bundle patch, a row under `insert`, or a row in a raw `cordis.yml` — accepts these fields:

| Field | Meaning |
|---|---|
| `id` | Stable identity of the row across the whole tree. Patches address rows by it, and configuration edits are written back to the file that owns it. Generated when omitted for inserted rows. |
| `name` | Module specifier the Loader imports for this row. An inserted row may name an absolute path, a file URL, or a package specifier. |
| `config` | The plugin's configuration object; its fields belong to the plugin and are listed in the [configuration catalog](../../config-catalog.md). For a group row, `config` is the nested entry list instead. |
| `group` | `true` marks the row as a nested group whose child rows are the entries in `config`. |
| `disabled` | `true` keeps this row and its descendants from running. Accepts a `!!js` expression, re-evaluated at every mount decision. |
| `inject` | Services the row requires: an array of service names, or an object configuring service interception. |
| `isolate` | Map of service name to realm: `true` gives the row a private realm, and a string label joins every row using that label into one shared realm. |
| `intercept` | Service interceptor configuration for this row. |

<a id="patch-fields"></a>
## Patch fields

A patch is one array element of `cordis.patch.yml`, of a bundle patch, or of an overlay:

| Field | Meaning |
|---|---|
| `id` | Selects the row to edit. Required for every patch that is not an `insert`; an id matching no row produces `patch: entry <id> not found`. |
| `insert` | Rows to add. Without `id` they are appended to the top-level list; with `id` they are appended to the group that id names. |
| `name` | An assertion on the target row's module specifier. When it disagrees with the target, the patch is skipped with a warning naming both values. |
| `config` | Replaces the target row's complete config value. |
| `group`, `disabled`, `inject`, `isolate`, `intercept` | Override the corresponding field on the target row. |
| any other key | Copied onto the target row. |

<a id="javascript-expressions"></a>
## JavaScript expressions

A value inside a plugin `config` and an entry `disabled` may be a `!!js` expression instead of a literal; the Loader evaluates it when it mounts, or re-decides, that row. Write `!!js`, never `!js`. Other entry metadata stays literal, so environment-dependent composition uses an overlay instead. The [Cordis primer](../../cordis-primer.md#loader-configuration) owns the evaluation rules, and the [config schema dump](../../../apps/cli/reference/README.md#config-schema-dump) documents what `--dump-config-schema` reports about expressions.

<a id="environment-files"></a>
## Environment files

DSH reads at most two `.env` files, and the process environment outranks both:

1. The inherited process environment.
2. `<invoking directory>/.env` — the project layer.
3. `$DSH_HOME/.env` — the machine-local layer.

A name that decides how the process starts — `PATH`, `NODE_OPTIONS`, and the `DSH_*`, `XDG_*`, and loader-injection names — is refused from any `.env` file; export it instead. The proxy names (`HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY`, `NO_PROXY`, in any letter case) and the DeepSeek endpoint names (`DEEPSEEK_BASE_URL`, `DEEPSEEK_SEARCH_BASE_URL`, in exactly that spelling) are accepted only from the harness home file, because a project `.env` arrives with a clone. DSH validates both files before applying either, so a refused name leaves nothing half-applied. [Run DSH behind a network proxy](./network-proxy.md) covers proxy values.

<a id="credentials-and-settings"></a>
## Credentials and settings

- `$DSH_HOME/.credentials.yaml` holds secrets such as API keys, encrypted at rest, and is not meant to be edited by hand. Saving a key in **Settings** writes it there.
- Settings edited in the Web UI are written into the active profile's `cordis.patch.yml`, under the entry id that owns the setting; there is no separate settings file.
- `$DSH_HOME/settings.yaml.imported` is the renamed copy of a legacy global `settings.yaml`, imported once into the entries of the same id. A section the running composition rejects stays only in that file.

<a id="launcher-flags"></a>
## Launcher flags

| Flag | Meaning |
|---|---|
| `--profile <name>` | Boot `$DSH_HOME/profiles/<name>`. `dsh <name>` abbreviates it. |
| `--from-default-profile <name>` | Replace the target custom profile with a fresh copy of a shipped template before booting. |
| `--patch <path>` | Apply one extra patch overlay after the profile layer. Repeatable; each occurrence takes exactly one path. |
| `--dump-config` | Print the composed tree, including the user layers and overlays, and exit. |
| `--dump-default-config` | Print the bundle layers only, without the user layer or overlays. |
| `--dump-config-schema` | Print JSON Schema for entries and patches instead of configuration values. |

The launcher parses only up to the first token it does not recognize; everything after that belongs to the booted app, so `--patch` and the dump flags must come first. The three dump flags are mutually exclusive. See the [generated CLI help](../../cli-help.md) and the [CLI behavior reference](../../../apps/cli/reference/README.md).

<a id="web-service-listen-address-and-port"></a>
## Web service listen address and port

The Web app adds its own flags on top of the launcher flags above:

| Flag | Meaning |
|---|---|
| `--host <host>` | Bind one concrete IPv4 or IPv6 literal of a local interface. |
| `--port <port>` | Listen port; `0` asks the operating system for a free one. |

```sh
pnpm dsh --profile web --host 192.168.1.100 --port 8080
```

Both flags fill the `webStartup` service, and the `webserver` row reads it with deployment fallbacks, which is where the default `127.0.0.1:3080` comes from:

```yaml
- id: webserver
  name: '@deepseek-ai/dsh-host-webserver'
  inject: [webStartup]
  config:
    host: !!js ctx.webStartup.host ?? '127.0.0.1'
    port: !!js ctx.webStartup.port ?? 3080
```

To change the default persistently, patch that row from the profile's `cordis.patch.yml` or the home-level file instead of passing a flag at every launch:

```yaml
- id: webserver
  config:
    host: 192.168.1.100
    port: 8080
```

A patch replaces the row's whole `config`, so a literal `host` or `port` written this way also drops the fallback expression beside it, and the matching flag stops changing that row. Keep the expression to keep the flag effective.

The row's `host` rejects the unspecified address — IPv4 any, IPv6 any, and the IPv4-mapped forms of IPv4 any — at load, because binding every interface at once is refused. Naming a non-loopback literal serves that literal's network over plain HTTP, which the app reports on startup.

The remaining `Config` fields — `tls`, `compression`, `compressionLevel`, and `compressionThresholdBytes` — are listed on the [Web server subsystem page](../../subsystems/web-server.md#config) and in the [configuration catalog](../../config-catalog.md).

`dsh desktop` starts the same server with loopback and an OS-assigned port from its own host process, so it has no equivalent flag.

<a id="environment-variables"></a>
## Environment variables

These are read from the process environment, an environment file, or a plugin config, as each linked owner documents:

| Variable | Effect |
|---|---|
| `DSH_HOME` | The harness home; default `~/.dsh`. A blank value counts as unset. |
| `DSH_AGENTS_HOME` | The user-global instruction directory; default `~/.agents`. |
| `DEEPSEEK_API_KEY` | The DeepSeek model API key. Usually set through **Settings → Models** instead. |
| `DEEPSEEK_BASE_URL` | An alternative DeepSeek endpoint; harness home `.env` or export only. |
| `DEEPSEEK_SEARCH_BASE_URL` | The legacy Messages search endpoint. |
| `HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY`, `NO_PROXY` | Outbound proxy; see [network proxy](./network-proxy.md). |
| `NODE_EXTRA_CA_CERTS` | Extra trust anchors for a TLS-intercepting proxy; Node reads it only at process start. |
| `DSH_TELEMETRY_DISABLED` | Any non-empty value disables the OpenTelemetry upload row. |
| `DSH_TELEMETRY_MODE` | `DISABLED` turns off OpenTelemetry delivery. |
| `DSH_TELEMETRY_OTLP_URL` | The OTLP collector URL. |
| `DSH_PERMISSION_MODE` | The fallback permission preset for a process with no stored setting. |

<a id="repository-tooling"></a>
## Repository tooling

This page covers the running product. Repository tooling configuration — TypeScript project layout, test runners, gates, and the variables the repository's own commands read — belongs to the [development guide](../../development.md).

<a id="further-exploration"></a>
## Further Exploration

- [Configuration catalog](../../config-catalog.md) — the generated field list for every plugin's `config:`.
- [Harness home and stored data](./harness-home.md) — where each configuration file lives.
- [Install a plugin directly](./installing-plugins.md) — writing `package.json` and `compatibility.json`.
- [`dsh` CLI behavior reference](../../../apps/cli/reference/README.md) — exact layer precedence, flags, and shutdown behavior.
- [Cordis primer](../../cordis-primer.md#loader-configuration) — `!!js` evaluation and loader semantics.
- [Write a plugin's Config](../develop/basic/config.md) — authoring the other side of `config:`.

## Dev Note

None.
