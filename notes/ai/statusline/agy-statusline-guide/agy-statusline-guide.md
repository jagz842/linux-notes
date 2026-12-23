# Antigravity CLI custom status line: context tokens and quota limits

Added: 2026-12-23
Topic: ai
Status: to-review

Antigravity CLI (`agy`) pipes live session metadata as JSON on `stdin` to a custom status line script whenever agent state changes. The script in this folder — [agy-statusline.sh](agy-statusline.sh) — renders the active model, workspace directory, Git branch, session context tokens used, and both 5-hour and weekly quota usage percentages with 10-block progress bars. It requires `jq`, `bash`, `awk`, and a UTF-8 terminal.

| Component | Purpose |
| --- | --- |
| [agy-statusline.sh](agy-statusline.sh) | Parses the JSON payload from `stdin` in a single `jq` pass and prints the formatted status line |
| `~/.local/bin/agy-statusline.sh` | Recommended local install path for the executable script |
| `~/.gemini/antigravity-cli/settings.json` | Stores the `statusLine` configuration block (updated automatically by `/statusline`) |

## What the status line shows

```text
Gemini 4 Neon (High) | my-project | main | Ctx 84.2K/1M | 5h ██░░░░░░░░ 18% | Week █░░░░░░░░░ 6%
```

| Segment | JSON source | Notes |
| --- | --- | --- |
| Model | `.model.display_name` (fallback `.model.id`) | Defaults to `Antigravity` before a model is selected |
| Directory | `.workspace.current_dir` (fallback `.cwd`) | Basename of the active workspace |
| Branch | `.vcs.branch` (fallback `git` in workspace dir) | Truncated to 12 characters |
| `Ctx` | `.context_window.current_usage` (`input_tokens + cache_creation_input_tokens + cache_read_input_tokens`) | Falls back to `used_percentage * context_window_size / 100`, then `total_input_tokens + total_output_tokens`; formatted against `.context_window.context_window_size` |
| `5h` | `.quota.<prefix>-5h.remaining_fraction` | Displayed as percent **used**: `(1 - remaining_fraction) * 100`; picks `gemini-*` for Gemini models and `3p-*` for third-party models; shows `--` if absent |
| `Week` | `.quota.<prefix>-weekly.remaining_fraction` | Same percent-used calculation and prefix selection as `5h`; shows `--` if absent |

Quota bars and percentages change color by utilization:

| Usage | Color |
| --- | --- |
| `< 65%` | Green |
| `65% – 84%` | Yellow |
| `>= 85%` | Red |

## Setup

1. Install the script and mark it executable:

```bash
mkdir -p ~/.local/bin
cp notes/ai/statusline/agy-statusline-guide/agy-statusline.sh ~/.local/bin/agy-statusline.sh
chmod +x ~/.local/bin/agy-statusline.sh
```

2. Activate it inside `agy` using the `/statusline` slash command:

```text
/statusline ~/.local/bin/agy-statusline.sh
```

This writes the `statusLine` block to `~/.gemini/antigravity-cli/settings.json` and starts rendering the custom status line immediately.

### Manual `settings.json` configuration

If you prefer editing `~/.gemini/antigravity-cli/settings.json` directly (or want to keep the built-in status line stacked above your custom line):

```json
{
  "statusLine": {
    "type": "command",
    "command": "~/.local/bin/agy-statusline.sh",
    "padding": 0,
    "enabled": true,
    "stack_with_default": false
  }
}
```

Set `"stack_with_default": true` to display the built-in status line alongside your script output.

### Managing the status line in `agy`

| Command | Action |
| --- | --- |
| `/statusline` | Toggle the status line on or off |
| `/statusline on` / `/statusline off` | Explicitly enable or disable the status line |
| `/statusline <command>` | Set and activate a custom status line script |
| `/statusline delete` (or `reset`) | Remove the custom command and revert to the built-in status line |

## Test

Pipe sample Antigravity CLI JSON into the script to check formatting before enabling it:

```bash
printf '%s' '{"model":{"id":"Gemini 4 Neon (High)","display_name":"Gemini 4 Neon (High)"},"workspace":{"current_dir":"/home/user/projects/demo"},"context_window":{"total_input_tokens":88244,"total_output_tokens":61074,"context_window_size":1048576,"used_percentage":14.24,"current_usage":{"input_tokens":63382,"output_tokens":346,"cache_creation_input_tokens":0,"cache_read_input_tokens":20857}},"quota":{"gemini-5h":{"remaining_fraction":0.82,"reset_in_seconds":12000},"gemini-weekly":{"remaining_fraction":0.9378,"reset_in_seconds":560580}}}' | ~/.local/bin/agy-statusline.sh
```

Expected output (without a Git repo at `/home/user/projects/demo`):

```text
Gemini 4 Neon (High) | demo | Ctx 84.2K/1M | 5h ██░░░░░░░░ 18% | Week █░░░░░░░░░ 6%
```

## Quick fixes

| Symptom | Fix |
| --- | --- |
| `Statusline disabled after 30 consecutive failures` | Confirm the script is executable (`chmod +x ~/.local/bin/agy-statusline.sh`) and `jq` is installed (`sudo apt install jq`), then run `/statusline on` |
| Only `Antigravity \| Ctx 0 \| 5h -- \| Week --` shown | Verify `jq` is on `PATH` and run the test command above to inspect errors |
| `5h --` or `Week --` shown | The active session or plan tier did not include that quota bucket in the payload (for example, before the first quota fetch or on pay-as-you-go accounts without fixed windows) |
| Broken bar characters | Use a UTF-8 locale and a terminal font that supports Unicode block elements (`█` and `░`) |
| Script times out | Antigravity CLI throttles runs to once every 300 ms and kills runs exceeding 5 s; keep the script to a single `jq` call without network requests |

## Verification

Tested on Linux with `bash`, `jq`, and `awk` against six payloads: full Gemini payload with `current_usage` and both `gemini-5h`/`gemini-weekly` buckets, fresh session (`current_usage: null`, no `quota`), third-party model selecting `3p-5h`/`3p-weekly` over `gemini-*`, partial quota payload with only `gemini-weekly`, empty `stdin`, and malformed JSON. All cases exited with status `0`.

## Related guides

- [AI CLI status lines overview](../README.md)
- [Claude Code status line](../claude-code-statusline-guide/claude-code-statusline-guide.md)
- [Codex CLI status line](../codex-statusline-guide/codex-statusline-guide.md)

## Sources

- [Antigravity CLI — Status line customization](https://antigravity.google/docs/cli/statusline)
- [Antigravity CLI — `/statusline` command](https://antigravity.google/docs/cli/commands/statusline)
