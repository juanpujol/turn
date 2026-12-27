# turn

`turn` queues long builds and tests when several coding agents share a computer. Skip quick jobs, interactive commands and servers.

Commands with terminal input run at once. To try the queue in a terminal, run `turn npm test </dev/null`.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/juanpujol/turn/main/install.sh | sh
```

The installer gets the latest full release for Linux x86-64 or macOS 15+ on Apple silicon. It puts one program in `~/.local/bin`. It needs no password and no background service. If you use a pre-release, the installer takes you back to the older full release.

If the installer prints a PATH line, add it to your shell's startup file. Many agents start shells that never read that file. If an agent cannot find `turn`, use `"$HOME/.local/bin/turn"` in its instructions.

To update, run the installer again while the queue is empty. To remove it, delete `~/.local/bin/turn` and undo any PATH change.

### Or let your agent do it

Give your coding agent this request.

```text
Install turn on this computer and set it up for my coding agents.
Follow https://raw.githubusercontent.com/juanpujol/turn/main/SETUP.md and tell me what you changed.
```

[SETUP.md](SETUP.md) shows the steps and the instructions it asks to add.

## Why

![Eight jobs miss their time limit when they all start together. With turn, each finishes within the limit.](film/turn.gif)

Several coding agents work on the same computer, and each starts tests, type checks and builds whenever it wants. They fight for the same processor: every job gets slower, and tests fail on their time limits although nothing is wrong with them. `turn` makes the agents take turns.

We started eight equal jobs on a 10-core laptop, all at once and then through `turn`. The numbers are averages of two runs.

| | All at once | With `turn` |
|---|---|---|
| One job runs | 12.3 s | 3.0 s |
| Jobs over a 5 s limit | 8 of 8 | 0 of 8 |
| Average time until a job is done | 12.3 s | 8.1 s |
| Whole batch | 12.3 s | 12.9 s |

The 5 s limit starts when a job begins to run. The average includes the wait. If your agent's time limit also counts the wait, allow for it. The whole batch took 0.6 s longer. Run `film/measure.sh` to compare on your computer.

## Use

Put `turn` in front of a heavy command in a script. It waits for a place, runs the command unchanged and frees the place when it ends.

```sh
turn pnpm typecheck
TURN=high turn npm test  # someone waits for this one
TURN=low turn make docs  # this one can wait
```

`turn status` shows what runs and what waits. `turn stats` sums up the last 4 MB of the log.

**Two commands can run even on a busy processor.** Each further start needs two seconds with no other start and at least a quarter of the processor idle on average.

- **Places** limit how many commands can run together. Count one plus one for every four processor threads, with a minimum of two. That gives two places with 4 threads, three with 8, five with 16 and nine with 32.
- **The last place is only for `high`.** With fewer than 8 threads that is the second one.
- Set the **rank** with `TURN=high` to go first or `TURN=low` to go last. Leave `TURN` unset for normal. Any other value also counts as normal. Ties go to the oldest waiter. After 10 minutes a waiter goes ahead of all ranks, oldest first, but still needs a place it can use.
- Work outside the queue can delay the third command and later ones. Running commands keep their places.
- Commands whose input is a terminal, and commands inside a job, run at once and take no place.

A missing command returns 127, one that cannot start 126, and death by a signal 128 + the signal.

## Queue folder

Give every agent the same writable `$XDG_RUNTIME_DIR/turn` folder. If `XDG_RUNTIME_DIR` is unset, the default is `/run/user/<uid>/turn` on Linux, or `/tmp/turn-<uid>` where `/run/user/<uid>` does not exist, as in many containers, and `turn` in the folder printed by `getconf DARWIN_USER_TEMP_DIR` on macOS. If a sandbox blocks access, `turn` warns and runs without a place.

## Log

`log` in the queue folder gets a line when a command ends. The timestamp gives its arrival time.

```
2026-12-25T15:44:25Z high bun waited 12.4s ran 48.1s exit 0 cpu 131.7s
2026-12-25T15:44:31Z terminal pnpm waited 0.0s ran 3.2s exit 1 cpu 4.0s: zsh < kitty
2026-12-25T15:45:02Z normal git stopped waiting within 75s
2026-12-25T15:46:10Z low bun ended unseen within 90s
```

- The second word is the rank, the third the program. Give a script a clearer name with `TURN_NAME=unit-tests turn bash step.sh`. Keep secrets out of names. They appear in the log, stats, status and wait messages.
- `cpu` counts processor time for the command and the processes it waited for. It can exceed `ran` on several threads. It excludes work left running or handed to a service.
- A completed `terminal` line ends with parent programs.
- If `turn` dies or loses the queue, the next `turn` writes the line. Its time is the longest it can have been. The command may still be running.
- Nested commands and those that ran without a place get no line. Failed log writes are lost.

To measure the effect on work outside the queue, run `./probe.sh LABEL >>probe.log` every few minutes, by turns with and without `turn`, and compare.

## Compare rules

`sim/variants.sh [log]` compares rules on a simulated 16-thread processor. It runs a made-up day of mostly short commands and, if given a log, replays commands with positive processor time. All variants use the same ranks. For old logs the replay counts `merge` and `ci` as high, `check` as normal and `other` as low. Outside work comes and goes. It shows how long commands waited, how long the processor was too full, and a guess of how much slower a small job would run.

The model guesses outside work and treats each command's average processor use as constant. It ignores memory, disk and time limits. Agents ask at the same times even if their earlier commands had to wait.

## Build it yourself

Use Git, [Blood 0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23) and Clang 16 or newer. For `prove.sh` also install Bash, Perl, `script` and a `timeout` that supports `-k`. Run these commands from the repository root.

```sh
blood pkg fetch
blood check
blood test
blood build turn.main -o ./turn
./prove.sh
```

- `blood test` checks every state four commands can reach with 2, 3 and 4 places. It proves that the last place stays free for `high`, that a third command starts only when the processor has room, and that no place stays empty while a waiting command could use it. Everyone gets a turn as long as jobs end, waiters keep asking and time passes. The proof covers the rule only, not the files, locks and processes around it. Separate tests check rank order, capacity and the reserved place. The last two checks cover 2 to 33 places.
- It also simulates 800 computers with up to ten commands each. It checks the queue under crashes, pauses, failed calls, late readings and clock jumps. To try more worlds run `blood test -k "sim: 100 worlds" --release --seeds 0:100`.
- `prove.sh` tests real processes. Run `./prove.sh added` to measure overhead.

## Limits

- The wait can be shorter than two seconds after a clock jump, a failure to delete the file `room`, or a `turn` that is paused just before it starts its command. If the lock stays held for two seconds, others may run without a place.
- Wrap a whole pipeline once, as in `turn sh -c 'a | b'`. With `turn a | turn b`, the writer can fill the pipe while the reader waits for a place.
- Keep the name `turn`. A command inside a job recognizes it by that name and would otherwise wait for its own job.
- Arguments and variables that are not valid UTF-8 reach the command damaged. This comes from Blood.
- Containers that share a queue must run as the same user and see the same clock and processor numbers. When waiters count different numbers of places, one can stay empty until the next command ends.
- Arrival times are estimates. After the computer sleeps, earlier arrivals can appear later.
- A waiter that is paused (`kill -STOP`) keeps its turn, so others can wait behind it.
- Someone who deletes the queue folder, or deletes or damages a ticket, while its command runs makes the queue forget that command, so too many can run until it ends.
- A command in a container, or in a sandbox that hides its parent processes, cannot see a `turn` outside it. Put `turn` inside only, or the inner one waits for the outer one.
- `turn` creates a private queue folder. If you create it, use a real directory with mode 0700. Group or other permissions make `turn` skip the queue. It does not check access lists.
- A TERM or HUP sent to the whole process group can reach the command twice, once directly and once through `turn`.
- On Linux, if the caller ignores SIGCHLD, the command's exit code and processor time are lost. `turn` reports the problem and returns 1.
- To run a program that is called `status` or `stats`, give its path.
- With a file size limit (`ulimit -f`) that a ticket or `log` would pass, the system can stop `turn` before the command starts or after it ends. In the latter case the exit code is lost.
- `log` is never shortened. The system empties its folder at times, on Linux at logout or restart.

## Film

`film/film.blood` draws every frame. `film/render.sh` makes `turn.gif` and [`turn.mp4`](film/turn.mp4) with FFmpeg.

## License

[MIT](LICENSE). The ready-made programs contain parts of Blood and, on Linux, [musl](https://musl.libc.org), all under MIT: see [NOTICES](NOTICES), which comes with every release. The letters in the film come from JetBrains Mono, under the [SIL Open Font License](film/OFL.txt).

Written in [Blood](https://github.com/anomalyco/blood). See [PLAN.md](PLAN.md) for the design.
