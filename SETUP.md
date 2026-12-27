# Set up turn for coding agents

`turn` queues long builds and tests when several agents share a computer. Skip quick jobs, interactive commands and servers. Commands with terminal input run at once.

## 1. Install

```sh
f=$(mktemp) && curl -fsSL https://raw.githubusercontent.com/juanpujol/turn/main/install.sh -o "$f" && echo "$f"
```

Only if the download succeeds, read the file at the printed path, then run it with `sh` and remove the temporary file. It puts one file in `~/.local/bin` and needs no password. If it says there is no program for this system, stop and tell the user.

## 2. Check the path

Run `command -v turn` the way you normally run commands.

If it prints nothing, write `"$HOME/.local/bin/turn"` instead of `turn` everywhere below: in the text of step 3, in all its examples, and in every command of step 4. Ignore the PATH line the installer prints: this works without changing a shell startup file. Many agents start a fresh shell for each command and never read those files.

## 3. Tell the agents

Find each agent's global instructions file, such as `AGENTS.md` or `CLAUDE.md` in its settings folder. Show the user the paths and the text below. Ask before adding it. Create missing files only where approved and add the text once. Leave project files and scripts alone.

```md
## Heavy commands

Put `turn` in front of commands that usually run for more than five seconds, including test suites, type checks, linters, builds, package installs and Git commands with heavy hooks.

- For example, use `turn npm test`. In a terminal, use `turn npm test </dev/null` for noninteractive tests.
- Waiting is normal and counts against your own time limit. For long commands, run in the background and wait for them to finish. Never leave out `turn` to skip the line.
- Wrap a pipeline once with `turn sh -c 'a | b'`. Wrapping each part can leave them waiting for each other.
- Leave `TURN` unset. Use `TURN=high` or `TURN=low` only when the user asks for it.
- Skip short or interactive commands, servers and watchers.
- `turn status` shows what runs and what waits.
```

## 4. Check

Run this in the foreground, the way you normally run commands. Look for the line for this `sh` command.

```sh
turn sh -c 'turn status'
```

- `running normal` means the command used the queue. Older versions say `running other`.
- `running terminal` means the command skipped the queue. Try `turn sh -c 'turn status' </dev/null` to check the example in step 3.
- `running without a place` can mean a sandbox blocks the queue folder. Tell the user which folder the message names. All agents need the same writable folder. If `XDG_RUNTIME_DIR` names a folder that does not exist, that is the cause.

If neither `running normal` nor the `</dev/null` form works, the setup has failed: commands still run, but nothing takes turns. Remove the text from step 3 again and say so in your report.

## 5. Report

Tell the user what you installed, which files you changed and what the check printed. Remind the user to restart open agents to load the new instructions. To undo the setup, delete `~/.local/bin/turn`, remove the added text and undo any PATH changes.
