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

Eight equal jobs, each using every core of a 10-core laptop:

| | All at once | With `turn` |
|---|---|---|
| One job runs | 10.8 s | 1.4 s |
| Jobs that miss a 5 s limit | 8 of 8 | 0 of 8 |
| Average time until a job is done | 10.8 s | 7.0 s |
| Whole batch | 10.8 s | 12.6 s |

So `turn` does not make the whole batch faster: a waiting command looks for a free place four times a second. It keeps the others from slowing a job down, so time limits stay meaningful. When nothing waits, it adds about 2 ms to a command. `film/measure.sh` measures the table. That laptop has two places, the second only for `ci`, so the eight jobs ran one at a time; with 16 threads or more, two would run at once.

## Use

```sh
TURN=check turn pnpm typecheck
turn status
```

**The rule:** two commands may always run, and each further one starts only after two seconds or more in which the processor was at least half idle on average and no other command started. On a computer with fewer than 16 threads one of the two must be a `ci` command.

- **Places:** a computer has one place, and one more for every eight processor threads, but at least two. That makes two places with 8 threads, three with 16 and five with 32. No more than that ever hold a place.
- **The last place is only for `ci`.** With fewer than 16 threads that is the second one.
- **Rank:** `TURN` says who goes first: `merge`, then `check`, then everything else, `ci` included. Equal ones go first come, first served. After 10 minutes of waiting a command goes ahead of all ranks.
- **Work outside the queue** holds back the third command and later ones, never the first two. What already runs goes on.
- Commands whose input is a terminal, and commands inside a job, run at once and take no place.

A missing command returns 127, one that cannot start 126, and death by a signal 128 + the signal.

## Queue folder

`$XDG_RUNTIME_DIR/turn`. Without that variable: `/run/user/<uid>/turn` on Linux, and `turn` in the folder that `getconf DARWIN_USER_TEMP_DIR` prints on macOS. Commands share a queue only when they use the same folder.

## Log

`log` in the queue folder gets one line per command when it ends. The time is when it arrived; it began to run after the seconds it waited.

```
2026-12-25T15:44:25Z check bun waited 12.4s ran 48.1s exit 0 cpu 131.7s
2026-12-25T15:44:31Z terminal pnpm waited 0.0s ran 3.2s exit 1 cpu 4.0s: zsh < kitty
2026-12-25T15:45:02Z other git stopped waiting within 75s
2026-12-25T15:46:10Z other bun ended unseen within 90s
```

- The third word is the program. When that says little, as for `bash step.sh`, the caller can give a name: `TURN_NAME=unit-tests turn bash step.sh`. It shows in `log`, `turn stats`, `turn status` and to those who wait, so it should hold no secret.
- `cpu` is the processor time of the command and of all processes it waited for. More than `ran` means that it used several processor threads. Work that it hands to a service, such as a container, or leaves behind when it ends is not in it.
- After a `terminal` command that ended normally come its parent programs.
- The last two are for a `turn` that was killed or found the queue broken, so nobody told the queue how it ended. The next `turn` that looks writes them, and the time is the most it can have been. Its command may still be running.
- The log is for measuring, not for keeping books: a line that cannot be written is lost.
- Commands inside a job and commands that ran without a place get no line of their own.

## Does it help you?

`turn stats` shows what goes through the queue. It does not show what happens outside the queue. For that, `./probe.sh LABEL >>probe.log` times one small fixed job. Run it every few minutes on the same computer, by turns with and without `turn`, and compare.

## Compare rules

`sim/variants.sh [log]` replays the finished commands of a log, and of a made-up day, through variants of the rule on a simulated processor with 16 threads, while work outside the queue comes and goes. It shows how long commands waited and how full the processor was. That is a hint for one guessed day of work, not a measurement: it guesses what the log does not say, also the work outside, knows only averages of each command, and knows nothing of memory, disk or time limits. Its agents do not ask later because they waited. It cannot tell whether a queue is worth it.

## Build it yourself

Needs Blood 0.0.23 and Clang; `prove.sh` also needs Perl and `timeout`.

```sh
blood pkg fetch
blood test
blood build turn.main -o ./turn
./prove.sh
```

- `blood test` checks the queue on a fake clock and file system, and the rule in every state that four commands of any rank can reach: never more running than places, always one left for `ci`, never a third one without room, somebody may start whenever a waiter could use one of the first two places or, with room, any other, and every waiter gets its turn or dies. That last one assumes that jobs end, waiters keep asking and time passes. It does this for computers with 2, 3 and 4 places, while room comes and goes at any moment. The proof covers who may start in `next.blood`, not the look at the processor and the files, locks and processes around it. The order of ranks is tested by example, not proved.
- `blood test` also runs the real code around the rule in 800 simulated computers with up to ten commands each. A seed decides who comes when, how busy the processor is and what goes wrong: a `turn` killed or paused, calls that fail, a full disk, late or missing processor numbers, clocks that jump. The same seed gives the same story every time. It checks that never more commands with a place run than there are places (terminals and those whose `turn` was killed do not count), that a third one is let go only after two quiet seconds, that nobody skips the queue without a reason, that free places are taken when nothing goes wrong, and that everybody whose `turn` lives gets a turn. It does not run `main` itself. `blood test -k "sim: 100 worlds" --release --seeds 0:100` searches longer.
- The two seconds do not hold right after the clock jumps, when the file `room` cannot be deleted, or when a `turn` is paused after it was let go and before its command starts: the others cannot see that. While a paused `turn` holds the lock, others may run without a place after two seconds.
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
