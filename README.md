# AlonaBot Skills

[简体中文](README.zh-CN.md)

For AlonaBot **v0.7.0**. Install all three skills together to cover all four component roles (`plugin`, `agent`, `webui`, `adapter`), hot-dev debugging, capability-probed live E2E, and release workflows. Pair component work with `alonabot-engineering` and check the existing SDK and CLI first. Remove any manually installed `alonabot-wire-protocol` directory when upgrading. Each component skill now covers its own troubleshooting.

The skills share the Agent Skills `SKILL.md` format and include OpenAI Codex metadata and an Anthropic Claude Code marketplace entry. Skill instructions are written in Simplified Chinese.

| Skill | Purpose | Last updated |
| --- | --- | --- |
| [alonabot-plugin](skills/alonabot-plugin/SKILL.md) | End-to-end automated development, hot-dev, live E2E, and release for `plugin`, `agent`, and `webui` components | 2026-12-26 |
| [alonabot-adapter](skills/alonabot-adapter/SKILL.md) | Platform integration: instances, events, cursors, media, actions, sign-in pages, hot-dev, and live E2E | 2026-12-26 |
| [alonabot-engineering](skills/alonabot-engineering/SKILL.md) | Responsibilities across all component roles, native feature discovery, decoupling, testing tiers, Git, PRs and releases | 2026-12-26 |

## OpenAI Codex

Use `$skill-installer` in Codex and ask it to install the `skills/<skill-name>` directories listed above from `https://github.com/AlonaBot/skills`.

For manual installation, run these fish commands to copy the skills into your personal directory. For a project installation, use the project’s `.agents/skills/` directory instead:

```fish
git clone https://github.com/AlonaBot/skills.git ~/src/alonabot-skills
mkdir -p ~/.agents/skills
cp -R ~/src/alonabot-skills/skills/alonabot-* ~/.agents/skills/
```

Invoke `$alonabot-plugin`, `$alonabot-adapter`, or `$alonabot-engineering`, or let Codex select a skill based on the task. Restart Codex if a newly installed skill does not appear. See the [Codex documentation](https://developers.openai.com/codex/skills/).

## Anthropic Claude Code

Install through the plugin marketplace:

```text
/plugin marketplace add AlonaBot/skills
/plugin install alonabot-dev@alonabot-skills
```

Invoke `/alonabot-dev:alonabot-plugin` or another skill command, or let Claude select a skill based on its description.

For manual installation, copy the skill directories under `skills/` into `~/.claude/skills/` for personal use or the project’s `.claude/skills/` directory. Manually installed skills use commands such as `/alonabot-plugin`. See the [Claude Code documentation](https://code.claude.com/docs/en/skills).

## Claude.ai and Claude API

Download the skills you need from the [latest release](https://github.com/AlonaBot/skills/releases/latest): [alonabot-plugin.zip](https://github.com/AlonaBot/skills/releases/latest/download/alonabot-plugin.zip), [alonabot-adapter.zip](https://github.com/AlonaBot/skills/releases/latest/download/alonabot-adapter.zip), [alonabot-engineering.zip](https://github.com/AlonaBot/skills/releases/latest/download/alonabot-engineering.zip). Upload them under Skills in Claude.ai settings. Each archive keeps its top-level skill directory, so you can also extract it into the skill directories described above for a manual installation.

For the Claude API, upload one skill’s files through the Skills API, keeping a shared top-level directory. Reference the returned skill ID and version in Messages under `container.skills` with `type: "custom"`, and enable code execution. See the [Skills API](https://platform.claude.com/docs/en/api/beta/skills/create) and [integration guide](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/quickstart) for parameters. Provide the source code needed for development in the execution environment.

## Maintenance

Skills use `name`, `description`, and `compatibility`, with version and date stored as strings in `metadata`. Each skill’s `agents/openai.yaml` supplies Codex display metadata. Task-specific details live in `references/` and are read as needed.

`VERSION` records the supported AlonaBot version. For an update, check the SDK and documentation, update VERSION and the marketplace version, and run the date tool. Record changes in [CHANGELOG](CHANGELOG.md). Keep both README versions in sync; the date tool updates both skill tables.

```fish
sh scripts/skills.sh stamp --all
sh scripts/skills.sh check --git
claude plugin validate .
```

Skill releases are versioned independently of `VERSION`. To publish one, move the `Unreleased` entries in CHANGELOG under `## [version] - date`, merge to `main`, then push the matching tag. CI checks the skills, packages each one, and creates the GitHub Release:

```fish
git switch main
git pull --ff-only
git tag v0.2.0
git push origin v0.2.0
```

Run `sh scripts/release.sh v0.2.0` before pushing the tag to review the archives and release notes in `dist/`.

Checks cover skill metadata, versions and dates, relative links, Codex metadata, the Claude marketplace manifest, and both README skill tables. See [AGENTS.md](AGENTS.md) for repository maintenance rules.

Use the [sample projects](evals/README.md) to check development, delivery, and maintenance guidance.
