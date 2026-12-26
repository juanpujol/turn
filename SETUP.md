# Setup, for coding agents

You are asked to install `turn` and set it up on this computer. `turn` puts heavy commands of all agents and scripts in one queue, so they do not slow each other down. Do these steps in order. Ask only where a step says so.

## 1. Install

```sh
f=$(mktemp) && curl -fsSL https://raw.githubusercontent.com/juanpujol/turn/main/install.sh -o "$f" && echo "$f"
```

Only if the download succeeds, read the file at the printed path, then run it with `sh` and remove the temporary file. It puts one file in `~/.local/bin` and needs no password. If it says that there is no program for this system, stop and tell the user.

## 2. Make every shell find it

Scripts and agents often start shells that skip the usual startup files. Check with the user's shell, for example `zsh -c 'command -v turn'` or `bash -c 'command -v turn'`. If it is not found, show the user the line below and the file you would add it to (`~/.zshenv` for zsh, `~/.profile` and `~/.bashrc` for bash), and add it when they agree:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

## 3. Tell the agents

Find the instructions file that you read in every project, such as a global `AGENTS.md` or `CLAUDE.md` in your settings folder. Look for such files for the other coding agents on this computer too. Show the user the text below and the files you would change. Ask first and add the text once to each file they approve. Leave project files and scripts alone.

```md
## Heavy commands

Put `turn` in front of every command that usually works for more than about five seconds: test suites, type checks, linters, builds, package installs, and `git commit` or `git push` when their hooks run such checks. Example: `turn npm test`.

- It waits for a free place and then runs the command unchanged. Waiting is normal. Never leave `turn` out to skip the line.
- Wrap a pipeline once with `turn sh -c 'a | b'`. Wrapping each part can leave them waiting for each other.
- Leave `TURN` unset. Use `TURN=high` or `TURN=low` only when the user asks for it.
- Waiting counts against your time limit for a command. Run it in the background and wait for it to end. A command that is cut off loses its place.
- Never use it for short commands, or for commands that do not end, such as servers and watchers.
- `turn status` shows what runs and what waits.
```

## 4. Check

Run this the way you normally run commands:

```sh
turn sleep 3 & sleep 1; turn status; wait
```

- `running normal`: it works.
- `running terminal`: your commands have a terminal as input, and `turn` lets those pass without waiting. Ask before adding `</dev/null` to the example in step 3, as in `turn npm test </dev/null`.
- `running without a place`: you may not write to the queue folder, often because of a sandbox. Tell the user which folder the message names.

## 5. Report

Tell the user in a few lines what you installed, which files you changed, and that agents that are already open must be restarted to read the new text. To undo it all, delete `~/.local/bin/turn`, the text added in step 3 and the line from step 2 if you added it.
