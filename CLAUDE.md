# howls-skills (marketplace)

- This repo holds `.claude-plugin/marketplace.json`, the `howls-team` bundle (`plugins/howls-team/`) and `install.sh` (installs the howls skills for claude / codex / agy). Each plugin lives in its own repo `howls-skills/<plugin>`.
- Plugin release ⇒ sync the matching entry `version` here. Version source per plugin: howls-orca, howls-herdr (and howls-claude-init): `SKILL.md` `metadata.version`; howls-teacher: `package.json`; all others: `.claude-plugin/plugin.json`.
- Release order: push `gh` (GitHub, canonical) first, then `origin` (scm, backup).
- Run `bash install.sh --self-check` before committing any change to `install.sh` (never run it for real while testing; use `--dry-run`).
- README.md and the description strings in marketplace.json / plugin.json stay Vietnamese with full diacritics.
- Commit messages: Conventional Commits, in Vietnamese.
