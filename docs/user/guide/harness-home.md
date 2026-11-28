# Harness home and stored data

English | [中文](harness-home.zh.md)

## Summary

DSH keeps all user data under one root, the **harness home**. The default location is `~/.dsh`; set the `DSH_HOME` environment variable to use a different directory. This page lists the top-level entries and what each stores, from a user's perspective. For the mechanisms behind session logs and key-value storage, see [Session Persistence](../../subsystems/persistence.md) and [Storage](../../subsystems/storage.md).

## Table of Contents

- [Where the home is](#where-the-home-is)
- [Top-level layout](#top-level-layout)
- [Sessions](#sessions)
- [Profiles](#profiles)
- [Credentials and settings](#credentials-and-settings)
- [Attachments](#attachments)
- [Non-session storage](#non-session-storage)
- [Other entries](#other-entries)
- [Back up or move the home](#back-up-or-move-the-home)
- [Further Exploration](#further-exploration)

<a id="where-the-home-is"></a>
## Where the home is

The harness home resolves in this order, highest precedence first:

1. An explicitly configured path (some plugins accept one).
2. The `DSH_HOME` environment variable.
3. `~/.dsh` (the default).

A blank or whitespace-only `DSH_HOME` is treated as unset, so it never resolves the home to the current working directory.

<a id="top-level-layout"></a>
## Top-level layout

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

Newer paths use category directories (`config/`, `data/`, `state/`, `cache/`, `backup/`), but the entries above keep their current locations.

<a id="sessions"></a>
## Sessions

```text
sessions/<workspace>/<session-id>/session.jsonl.zstd
```

Each session is one directory under its workspace. The workspace name is derived from the workspace path. Inside, `session.jsonl.zstd` is the event log: one [`SessionEvent`](../../subsystems/session.md) per line, compressed with Zstandard. The session header (version, creation time, working directory, origin, and so on) is stored with the log.

The shipped provider is the JSONL backend; an optional SQLite provider exists. Both implement the abstract [`SessionPersistence`](../../subsystems/persistence.md) service, so the directory layout is an implementation detail of the JSONL provider.

<a id="profiles"></a>
## Profiles

```text
profiles/<name>/
├── package.json          Installed bundles and plugins, plus dsh.profile.bundles
├── cordis.yml            The profile's plugin composition
├── cordis.patch.yml      User patch layer applied on top of bundles
└── pnpm-workspace.yaml   pnpm configuration (allowBuilds, …)
```

A profile is an ordered stack of plugin bundles plus an optional user patch layer. Installing a plugin with `dsh plugin --profile <name> add …` modifies `package.json`; the profile loads its bundles and patch layer at boot. Do not register a bundle plugin again in `cordis.patch.yml` — bundles already load their own patch layer, and a second registration loads that plugin twice.

<a id="credentials-and-settings"></a>
## Credentials and settings

- `.credentials.yaml` holds secrets such as API keys. The [`credentials`](../../subsystems/credentials.md) subsystem encrypts values at rest; the file is not human-readable.
- `settings.yaml.imported` is the renamed copy of a legacy `settings.yaml`; settings you edit in the Web UI are written into the active profile's `cordis.patch.yml` instead.
- `.anonymous-user-id` is a single file holding the anonymous identity used for telemetry; it is not tied to your account.

<a id="attachments"></a>
## Attachments

```text
attachments/v1/
├── objects/<2-hex-chars>/<full-hash>     Content-addressed binary objects
├── request-images/                        Images sent in model requests
└── tmp/                                   Temporary upload staging
```

Attachments use content addressing: an object's path is derived from its hash, so identical bytes are stored once. Objects are never modified in place; a new upload writes a new path.

<a id="non-session-storage"></a>
## Non-session storage

```text
storages/
├── session_projcache.json            Whole-document domain (session projection cache index)
├── session_projcache/sessions/*.json Per-record domain (one projection per session)
└── workspace.json                    Workspace metadata
```

Everything that is not a session event log goes through the [storage](../../subsystems/storage.md) subsystem. Each declaring package registers a **domain** with a name, a version, and a record schema. The shipped backends are `json` (one file per domain) and `sqlite` (one database). The `session_projcache` domain uses a `per-record` layout so each session's projection is its own file.

The `storages/` directory is the JSON backend's on-disk representation; switching to the SQLite backend would store the same domains in a database file instead.

<a id="other-entries"></a>
## Other entries

- `speech-to-text/` holds downloaded speech-to-text model files (for example SenseVoice). These are large and can be re-downloaded, so they are cache-like, but the harness keeps them under the home by default.
- Plugin-specific data may appear at the top level or under a category directory; each plugin owns its layout.

<a id="back-up-or-move-the-home"></a>
## Back up or move the home

Because all user data lives under one root, back up the entire `~/.dsh` directory. To move it, set `DSH_HOME` to the new location and copy the directory there before launching DSH. Do not copy while DSH is running — session logs and storage files are written during use, and a partial copy can be inconsistent.

<a id="further-exploration"></a>
## Further Exploration

- [Session Persistence](../../subsystems/persistence.md) — the `SessionPersistence` service, JSONL backend, flush checkpoint, and crash recovery.
- [Storage](../../subsystems/storage.md) — the `ctx.storage` hub, backends, and domain declarations.
- [Credentials](../../subsystems/credentials.md) — how secrets are encrypted and stored.
- [Install a plugin directly](./installing-plugins.md) — how plugins land in `profiles/<name>/`.

## Dev Note

None.
