# Claude Code setup guide: model, theme, and a usage status line

Set up Claude Code on a new Linux machine so it starts with your preferred model and theme, and shows context and rate-limit usage at the bottom of the terminal.

Added: 2026-12-01
Topic: applications
Status: to-review

## The situation

You reinstall your laptop, or log in to a fresh server, and Claude Code starts with default settings. It has no status line, so you can't tell how much context the session has used or how close you are to the 5-hour and weekly limits. This guide rebuilds the setup in a few minutes.

Everything lives in two files under `~/.claude/`:

| File | Purpose |
| --- | --- |
| `settings.json` | User-level settings: default model, theme, and which command draws the status line |
| `statusline-command.sh` | Script that reads session data from Claude Code and prints one line of text |

## Prerequisites

| Requirement | Why | Check |
| --- | --- | --- |
| Claude Code installed | Provides the CLI and reads `~/.claude/settings.json` | `claude --version` |
| `jq` | The script parses the JSON that Claude Code sends | `jq --version` |
| `bash` and `awk` | Formatting and arithmetic in the script | `bash --version`, `awk --version` |
| A UTF-8 terminal | The usage bars use `█` and `░` | `locale \| grep UTF-8` |

On Debian or Ubuntu, install `jq` with `sudo apt install jq`.

## Step 1: Configure `settings.json`

Create or edit `~/.claude/settings.json`. If the file already exists, merge these keys instead of overwriting it.

```json
{
  "model": "sonnet",
  "statusLine": {
    "type": "command",
    "command": "bash ~/.claude/statusline-command.sh"
  },
  "theme": "dark"
}
```

| Key | Value used | Meaning |
| --- | --- | --- |
| `model` | `"sonnet"` | Default model alias for new sessions. Change it to another alias, such as `opus`, to start with a different model. |
| `statusLine.type` | `"command"` | Run an external command to produce the status line. |
| `statusLine.command` | `bash ~/.claude/statusline-command.sh` | Command to run. Calling it through `bash` means the script does not need the executable bit. |
| `theme` | `"dark"` | Terminal colour theme. |

For simple options such as the theme or model, the `/config` command inside Claude Code changes the same file without hand editing.

## Step 2: Create the status line script

Claude Code runs the command, passes session data as JSON on standard input, and displays whatever the command prints. The script therefore has four jobs:

1. Read the JSON from standard input.
2. Pull out the values it needs with `jq`.
3. Build a single line of text.
4. Print it with `printf`, without a trailing newline.

### Fields the script reads

| JSON path | Used for | If missing |
| --- | --- | --- |
| `.model.display_name` | Model name at the start of the line | Falls back to `Claude` |
| `.context_window.context_window_size` | Context window size, such as 200K or 1M | Size label is omitted |
| `.context_window.current_usage` | Tokens currently in context (input plus cache creation plus cache read) | Uses `used_percentage` instead |
| `.context_window.used_percentage` | Fallback for the context fill, multiplied by the window size | `Ctx` segment is omitted |
| `.rate_limits.five_hour.used_percentage` | 5-hour usage bar | Segment is omitted |
| `.rate_limits.seven_day.used_percentage` | Weekly usage bar | Segment is omitted |

Every segment is optional, so the line shortens gracefully when a field is not provided. For example, API-key sessions may have no rate-limit data.

### Script outline

Save the script as `~/.claude/statusline-command.sh`. Build it from these pieces:

| Piece | What it does |
| --- | --- |
| `input=$(cat)` | Captures the JSON from standard input once, so every `jq` call can reuse it. |
| Model name | Reads `display_name` and strips any existing `(... context)` suffix with `sed`, so the label is not repeated. |
| Context label | Converts the window size to `K` or `M` with `awk`. Currently computed but not appended to the printed line. |
| `bar()` function | Turns a percentage into a 10-block bar. It rounds `pct / 10` to the nearest whole block and clamps the result between 0 and 10. |
| `fmt()` function | Shortens token counts: `1500` becomes `1.5K`, and `2300000` becomes `2.3M`. |
| Context used | Adds `Ctx <tokens>` to the line. |
| Rate limits | Adds `5h <bar> <n>%` and `Week <bar> <n>%` when the values exist. |
| Output | Prints the line in green with `printf "\033[32m%s\033[0m"`. Segments are joined with ` | `. |

The core of the bar function is:

```bash
bar() {
  local filled
  filled=$(awk -v p="$1" 'BEGIN{v=int(p/10+0.5); if(v<0)v=0; if(v>10)v=10; print v}')
  local out=""
  for ((i = 0; i < filled; i++)); do out+="█"; done
  for ((i = 0; i < 10 - filled; i++)); do out+="░"; done
  echo "$out"
}
```

Adding `0.5` before `int()` rounds to the nearest block instead of always rounding down.

### Install it

After saving the script, make sure it exists where `settings.json` expects it:

```bash
ls -l ~/.claude/statusline-command.sh
chmod +x ~/.claude/statusline-command.sh   # optional, because settings.json calls it through bash
```

## Step 3: Test the script without Claude Code

Pipe sample JSON into the script to check the output before relying on it. The values below are made up for the test.

```bash
echo '{
  "model": {"display_name": "Sonnet"},
  "context_window": {
    "context_window_size": 200000,
    "current_usage": {"input_tokens": 12000, "cache_creation_input_tokens": 3000, "cache_read_input_tokens": 45000}
  },
  "rate_limits": {
    "five_hour": {"used_percentage": 42},
    "seven_day": {"used_percentage": 17}
  }
}' | bash ~/.claude/statusline-command.sh
```

Expected output, shown in green:

```text
Sonnet | Ctx 60.0K | 5h ████░░░░░░ 42% | Week ██░░░░░░░░ 17%
```

Then start a new Claude Code session. The same line should appear below the prompt with real values.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| No status line appears | `settings.json` has invalid JSON, or the file is not in `~/.claude/` | Run `jq . ~/.claude/settings.json` and fix any error it reports. Restart Claude Code. |
| Only `Claude` is shown | `jq` is missing or the script cannot parse its input | Install `jq`. Run the test from Step 3 to see errors. |
| `5h` and `Week` segments are missing | The session did not provide rate-limit data | Expected for some account or API-key setups. No change needed. |
| Bars appear as `?` or boxes | Terminal locale or font does not support the block characters | Use a UTF-8 locale and a font with block elements. |
| Script changes have no effect | The status line updates when the session refreshes | Send a message or restart the session. |
| `Permission denied` | Command points to a file without the executable bit and does not use `bash` | Keep `bash ` in the command, or run `chmod +x`. |

## Customize it

- **Change the colour:** edit the `GREEN` escape code. For example, `\033[36m` is cyan and `\033[33m` is yellow.
- **Show the context window size:** append `$ctx_label` to the model name when building `line`.
- **Add or remove segments:** each segment is an `if [ -n "$value" ]` block that appends to `line`. Delete a block to remove a segment.
- **Keep it fast:** Claude Code runs the script often, so avoid slow commands such as network calls.

## Verification

The settings and script above are the ones in use on my machine. I did not re-run the sample test while writing this guide, so run Step 3 on a fresh setup before trusting it. I also did not check which JSON fields are available for every account type.

## Gotchas and follow-up

- [ ] Run the Step 3 test on a clean machine and record the real output.
- [ ] Decide whether to show the context window size in the status line.
- [ ] Check the current Claude Code documentation for additional status line fields.

## Sources and related notes

- Claude Code documentation: status line and settings pages at `docs.claude.com`.
- Related: [Read systemd logs](../../systemd/systemd-logs.md) for another tool-output walkthrough.
