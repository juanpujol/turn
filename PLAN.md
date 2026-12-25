# Plan

## Why
Coding agents, CI and people start type checks, tests and builds on the same computer. When many run at once, each gets slower and tests fail on their time limits, mostly because they share one processor. `turn` lets a few run and the others wait.

## What it feels like
Nobody learns anything. Agents and CI run the same commands as today; each project puts `turn` in front of its heavy commands once, inside its own scripts. While waiting they see one line: what runs and how many are ahead.

## Rules
1. Commands whose input is a terminal run at once and take no place. The caller names the rest with `TURN`: `merge` goes first, then `check`, then everything else, `ci` included. Equal ones go first come, first served. After 10 minutes of waiting a command goes ahead of all ranks, oldest first.
2. Two commands may always run; with fewer than 16 processor threads one of them must be `ci`. Each further one starts only after two seconds or more in which the processor was at least half idle on average and no command started. A computer has one place, and one more for every eight processor threads, at least two; the last one is only for `TURN=ci`. The second needs no room, because a long command would else hold up all the short ones for as long as work outside the queue keeps the processor busy. The `CI` variable is not read: agents set it to avoid prompts.
3. A command inside a job never waits: if any parent process it can see is `turn`, it runs at once. An environment variable would not do, because some build tools drop the ones they do not know.
4. A crash, a kill or a closed terminal frees the place at once. After `kill -9` on `turn` itself its command runs on without a place.
5. The command runs untouched: same input, output, exit code and Ctrl+C.
6. If the queue itself breaks, the command runs anyway, with one warning line.

## How
- No background service. Each command has one ticket file in a folder of the user's own and its `turn` keeps a kernel lock on it. Lock gone means owner dead, so a dead process never needs cleanup. This also works between containers.
- Each waiter asks "is it me?" four times a second. `turn` stays the parent of the command, so leftover children never keep a place.
- While waiting: one line on stderr at the start and one when the number ahead changes.
- `log` in the same folder gets one line per command when it ends: when it arrived, rank, program name, seconds waited, seconds run and exit code, or that it stopped waiting or ended unseen. For terminal commands also the parent programs, so an agent that gets in that way can be seen.
- "Who goes next" is one pure function, apart from files, time and processes. Blood's `verify` checks it in every state that four commands can reach with 2, 3 and 4 places: never more jobs than places, never a third one without room, never a lost place, and nobody waits forever as long as jobs end and waiters keep asking. Whether there is room can change at any moment in that check.
- Tests replace the clock and the file system.
- Linux and macOS. What differs between them is in one file, `system.blood`.
- One pinned Blood version.
- Works for the whole computer: no project name, product name or machine name in the code.

## Later
- CI: `turn` goes inside the job's own commands. Runners in containers need the queue folder mounted.

- Windows.

Out of scope: a queue across computers, a web page, settings nobody asked for.
