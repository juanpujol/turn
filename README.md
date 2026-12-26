# turn

Wait your turn: one queue for the heavy commands on a computer.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/juanpujol/turn/main/install.sh | sh
```

This puts one small program in `~/.local/bin`. It needs nothing else, no password and no background service. It runs on any 64-bit Intel or AMD Linux, and on macOS 15 or newer with Apple silicon.

Then put `turn` in front of a heavy command:

```sh
turn npm test
turn status
turn stats
```

To update, run the first line again. To remove it, delete `~/.local/bin/turn`.

### Or let your agent do it

Paste this into your coding agent:

```text
Install turn on this computer and set it up for my coding agents.
Follow https://raw.githubusercontent.com/juanpujol/turn/main/SETUP.md and tell me what you changed.
```

It installs the program, checks that it works, and tells your agents to use it for heavy commands. [SETUP.md](SETUP.md) is what it will follow.

## What it does

![Eight coding agents fight for one processor, and all of them miss a time limit. With turn each gets a number, they work one after the other, and none misses it.](film/turn.gif)

`turn <command>` waits until there is room, runs the command untouched, and frees its place. `turn status` shows what runs and what waits, and `turn stats` what ran so far, how long it waited and which programs used the processor most.

## Why

Several coding agents work on the same computer, and each starts tests, type checks and builds whenever it wants. They fight for the same processor: every job gets slower, and tests fail on their time limits although nothing is wrong with them. `turn` makes the agents take turns.

**Measured with an older version of `turn`.** Eight equal jobs each used every core of a 10-core laptop.

| | All at once | With `turn` |
|---|---|---|
| One job runs | 10.8 s | 1.4 s |
| Jobs that miss a 5 s limit | 8 of 8 | 0 of 8 |
| Average time until a job is done | 10.8 s | 7.0 s |
| Whole batch | 10.8 s | 12.6 s |

The batch took longer, but each job finished within its time limit. The earlier rule ran one job at a time on that laptop. Today two can start together. Run `film/measure.sh` to compare on your computer. A waiter looks for a free place four times a second. When nothing waits, `turn` adds about 2 ms to a command.

## Use

```sh
turn pnpm typecheck
TURN=high turn npm test  # someone waits for this one
TURN=low turn make docs  # this one can wait
```

**Two commands may always run.** Each further one starts after two seconds with no other start and at least a quarter of the processor idle on average.

- **Places** limit how many commands can run together. Count one plus one for every four processor threads, with a minimum of two. That gives two places with 4 threads, three with 8, five with 16 and nine with 32.
- **The last place is only for `high`.** With fewer than 8 threads that is the second one.
- **Rank:** `TURN=high` goes first and `TURN=low` goes last. Leave `TURN` unset for normal. Any other value also counts as normal. Ties go to the oldest waiter. After 10 minutes a waiter goes ahead of all ranks, oldest first, but still needs a place it can use.
- **Work outside the queue** holds back the third command and later ones, never the first two. What already runs goes on.
- Commands whose input is a terminal, and commands inside a job, run at once and take no place.

A missing command returns 127, one that cannot start 126, and death by a signal 128 + the signal.

## Queue folder

`$XDG_RUNTIME_DIR/turn`. Without that variable: `/run/user/<uid>/turn` on Linux, and `turn` in the folder that `getconf DARWIN_USER_TEMP_DIR` prints on macOS. Commands share a queue only when they use the same folder.

## Log

`log` in the queue folder gets one line per command when it ends. The time is when it arrived; it began to run after the seconds it waited.

```
2026-12-25T15:44:25Z high bun waited 12.4s ran 48.1s exit 0 cpu 131.7s
2026-12-25T15:44:31Z terminal pnpm waited 0.0s ran 3.2s exit 1 cpu 4.0s: zsh < kitty
2026-12-25T15:45:02Z normal git stopped waiting within 75s
2026-12-25T15:46:10Z low bun ended unseen within 90s
```

- The second word is the rank, the third the program. When that says little, as for `bash step.sh`, the caller can give a name: `TURN_NAME=unit-tests turn bash step.sh`. It shows in `log`, `turn stats`, `turn status` and to those who wait, so it should hold no secret.
- `cpu` is the processor time of the command and of all processes it waited for. More than `ran` means that it used several processor threads. Work that it hands to a service, such as a container, or leaves behind when it ends is not in it.
- After a `terminal` command that ended normally come its parent programs.
- The last two are for a `turn` that was killed or found the queue broken, so nobody told the queue how it ended. The next `turn` that looks writes them, and the time is the most it can have been. Its command may still be running.
- The log is for measuring, not for keeping books: a line that cannot be written is lost.
- Commands inside a job and commands that ran without a place get no line of their own.

## Does it help you?

`turn stats` shows what goes through the queue. It does not show what happens outside the queue. For that, `./probe.sh LABEL >>probe.log` times one small fixed job. Run it every few minutes on the same computer, by turns with and without `turn`, and compare.

## Compare rules

`sim/variants.sh [log]` compares rules on a simulated 16-thread processor. It runs a made-up day of mostly short commands and, if given a log, replays commands with positive processor time. All variants use the same ranks. For old logs the replay counts `merge` and `ci` as high, `check` as normal and `other` as low. Outside work comes and goes. It shows how long commands waited, how long demand exceeded capacity and how much slower a four-thread job like the probe might run if the load held steady.

The model guesses outside work and treats each command's average processor use as constant. It ignores memory, disk and time limits. Agents ask at the same times even if their earlier commands had to wait.

## Build it yourself

Needs Blood 0.0.23 and Clang; `prove.sh` also needs Perl and `timeout`.

```sh
blood pkg fetch
blood test
blood build turn.main -o ./turn
./prove.sh
```

- `blood test` tries every state that four commands can reach with 2, 3 and 4 places. A third needs room, no usable place stays free and everybody gets a turn as long as jobs end, waiters keep asking and time passes. The proof covers who may start in `next.blood`. A second test checks the limit and the `high` place for 2 to 33 places.
- `blood test` also runs the real code around the rule in 800 simulated computers with up to ten commands each. A seed decides who comes when, how busy the processor is and what goes wrong: a `turn` killed or paused, calls that fail, a full disk, late or missing processor numbers, clocks that jump. The same seed gives the same story every time. It checks that never more commands with a place run than there are places (terminals and those whose `turn` was killed do not count), that a third one is let go only after two quiet seconds, that nobody skips the queue without a reason, that free places are taken when nothing goes wrong, and that everybody whose `turn` lives gets a turn. It does not run `main` itself. `blood test -k "sim: 100 worlds" --release --seeds 0:100` searches longer.
- The wait can be shorter than two seconds right after the clock jumps, when the file `room` cannot be deleted, or when a `turn` is paused after it was let go and before its command starts: the others cannot see that. While a paused `turn` holds the lock, others may run without a place after two seconds.
- `prove.sh` checks it with real processes.

## Limits

- Wrap a whole pipeline once, as in `turn sh -c 'a | b'`. With `turn a | turn b`, the writer can fill the pipe while the reader waits for a place.
- Keep the name `turn`. A command inside a job recognizes it by that name and would otherwise wait for its own job.
- Arguments and variables that are not valid UTF-8 reach the command damaged. This comes from Blood.
- Containers that share a queue must run as the same user and see the same clock and processor numbers. When waiters count different numbers of places, one can stay empty until the next command ends.
- Arrival times in the log are estimates. On systems where the clock that measures waiting and running stops during sleep, a command that arrived before sleep can appear to have arrived later.
- A waiter that is paused (`kill -STOP`) keeps its turn, so others can wait behind it.
- Someone who deletes the queue folder, or deletes or damages a ticket, while its command runs makes the queue forget that command, so too many can run until it ends.
- A command in a container, or in a sandbox that hides its parent processes, cannot see a `turn` outside it. Put `turn` inside only, or the inner one waits for the outer one.
- The queue folder must be a real folder without any permissions for group and others; access lists are not checked. Otherwise `turn` warns and runs without a place. `turn` makes it right by itself; make it with mode 0700 if something else has to make it first.
- A TERM or HUP sent to the whole process group can reach the command twice: once directly and once through `turn`.
- On Linux, if the caller ignores SIGCHLD, the command's exit code and processor time are lost: `turn` says so and returns 1.
- To run a program that is called `status` or `stats`, give its path.
- With a file size limit (`ulimit -f`) that a ticket or `log` would pass, the system stops `turn`: before its command starts, or after it and then the exit code is lost.
- `log` is never shortened. The system empties its folder at times, on Linux at logout or restart.

## Film

The film above is a Blood program too: `film/film.blood` draws every frame. `film/render.sh` makes `turn.gif` and [`turn.mp4`](film/turn.mp4) with FFmpeg.

## License

[MIT](LICENSE). The ready-made Linux program contains [musl](https://musl.libc.org), also under MIT. The letters in the film come from JetBrains Mono, under the [SIL Open Font License](film/OFL.txt).

Written in [Blood](https://github.com/anomalyco/blood). See [PLAN.md](PLAN.md) for the design.
