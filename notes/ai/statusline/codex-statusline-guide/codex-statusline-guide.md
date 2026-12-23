# Codex CLI status line configuration

Added: 2026-12-23
Topic: ai
Status: to-review

Unlike Claude Code and Antigravity CLI, Codex CLI configures its footer status line declaratively in `~/.codex/config.toml` under the `[tui]` table—no external shell script or `jq` dependency is required.

| Item | Purpose |
| --- | --- |
| `~/.codex/config.toml` | Stores the `[tui]` status line items and color preference |
| `/statusline` | Interactive TUI picker inside Codex to toggle and reorder items |

## `~/.codex/config.toml`

Add or update the `[tui]` section:

```toml
[tui]
status_line = [
  "model-with-reasoning",
  "project-name",
  "five-hour-limit",
  "weekly-limit",
  "used-tokens",
]
status_line_use_colors = true
```

## Status line items

| Key | What it displays |
| --- | --- |
| `model-with-reasoning` | Active model name and reasoning effort level (for example, `medium` or `high`) |
| `project-name` | Current workspace/project folder name |
| `five-hour-limit` | Rolling 5-hour plan usage limit |
| `weekly-limit` | Cumulative weekly plan usage limit |
| `used-tokens` | Tokens consumed in the active session |

| Setting | Type | Effect |
| --- | --- | --- |
| `status_line` | array of strings | Ordered list of segments shown in the TUI footer |
| `status_line_use_colors` | boolean | Enables ANSI color styling on status line segments |

## Interactive setup

Instead of editing `~/.codex/config.toml` by hand, run `/statusline` inside an active Codex CLI session. Use `Space` to toggle items, arrow keys to reorder them, and `Enter` to save the updated `[tui]` configuration.

## Comparison with sibling CLI tools

| CLI | Config file | Mechanism | Note |
| --- | --- | --- | --- |
| Codex CLI | `~/.codex/config.toml` (`[tui]`) | Built-in `status_line` item list | This page |
| Antigravity CLI | `~/.gemini/antigravity-cli/settings.json` | Custom script reading JSON on `stdin` via `/statusline` | [Antigravity CLI status line](../agy-statusline-guide/agy-statusline-guide.md) |
| Claude Code | `~/.claude/settings.json` | Custom script reading JSON on `stdin` | [Claude Code status line](../claude-code-statusline-guide/claude-code-statusline-guide.md) |

## Quick fixes

| Symptom | Fix |
| --- | --- |
| Status line changes do not appear | Restart Codex CLI or apply them live with `/statusline` |
| Config fails to load | Check `~/.codex/config.toml` for valid TOML syntax (quoted strings, commas inside the array, single `[tui]` header) |
| `five-hour-limit` or `weekly-limit` omitted | Plan-based rate limits only appear on eligible ChatGPT subscription accounts, not API-key-only sessions |

## Verification

Copied from the active `[tui]` status line configuration in `~/.codex/config.toml` on Linux.
