# AI CLI status lines

[Home](../../../README.md) · [AI](../README.md) · [All topics](../../../docs/topics.md) · [Reading queue](../../../docs/LATEST.md)

Status line guides and companion scripts for tracking active model, workspace, context tokens, and usage limits in AI CLI tools.

| CLI | Config file | Mechanism | Guide | Script |
| --- | --- | --- | --- | --- |
| Antigravity CLI | `~/.gemini/antigravity-cli/settings.json` | Custom script reading JSON on `stdin` via `/statusline` | [Antigravity CLI guide](agy-statusline-guide/agy-statusline-guide.md) | [agy-statusline.sh](agy-statusline-guide/agy-statusline.sh) |
| Claude Code | `~/.claude/settings.json` | Custom script reading JSON on `stdin` | [Claude Code guide](claude-code-statusline-guide/claude-code-statusline-guide.md) | [statusline-command.sh](claude-code-statusline-guide/statusline-command.sh) |
| Codex CLI | `~/.codex/config.toml` (`[tui]`) | Built-in `status_line` item list | [Codex CLI guide](codex-statusline-guide/codex-statusline-guide.md) | — |

## New notes

<!-- new-notes -->
