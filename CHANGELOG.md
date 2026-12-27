# Changelog

Commits follow [Conventional Commits](https://www.conventionalcommits.org), versions follow [Semantic Versioning](https://semver.org).

## [0.4.0](https://github.com/juanpujol/turn/compare/v0.3.1...v0.4.0) (2026-12-27)

### Features

- `turn status --json` tells other programs what runs, what waits and how the last 24 hours went

## [0.3.1](https://github.com/juanpujol/turn/compare/v0.3.0...v0.3.1) (2026-12-27)

### Bug Fixes

- the queue works where Linux has no `/run/user/<uid>`, as in many containers. It then uses `/tmp/turn-<uid>`. Before, commands ran without waiting

## [0.3.0](https://github.com/juanpujol/turn/compare/v0.2.0...v0.3.0) (2026-12-27)

### Breaking changes

- Update while nothing runs or waits. Old and new versions do not see each other's commands, so too many can run while both are in use.
- Only `TURN=high` and `TURN=low` change the rank. All other values, including `merge`, `check` and `ci`, now mean normal. Replace `TURN=merge` and `TURN=ci` with `TURN=high` for work that should go first and may take the last place. Until you do, nobody uses the last place, and below 8 threads commands run one at a time. Drop `TURN=check`. Use `TURN=low` to go last. The log and `turn status` now say `high`, `normal` or `low` for queued commands.

### Features

- `TURN_NAME` gives a command a name of its own in the log
- two commands may run even on a busy processor. Each further start needs at least two seconds with no other start and at least a quarter idle on average
- one place plus one for every four processor threads, with a minimum of two. The last place is for `high` only, so below eight threads one of two running commands must be `high`

### Bug Fixes

- `turn` skips a message when stderr is full without changing the flags other writers share
- a pipeline sees the end of output as soon as the command closes it
- `turn` checks for cancellation before starting the command and keeps its exit code during cleanup
- a value in a mistaken `turn KEY=value` no longer shows in the queue or the log
- when the number of processor threads changes, the lower number of places counts
- the installer waits for the full script and refuses to replace an unrelated program
- `turn stats` skips a partial first line when it reads the end of a long log

## [0.2.0](https://github.com/juanpujol/turn/compare/v0.1.0...v0.2.0) (2026-12-25)

### Features

- `turn stats` sums up the log
- the log shows the processor time of every command, and tenths of a second
- `probe.sh` times a small fixed job, to compare how slow a computer feels

## [0.1.0](https://github.com/juanpujol/turn/releases/tag/v0.1.0) (2026-12-25)

### Features

- one queue for heavy commands: `turn <command>` and `turn status`
- Linux and macOS
- a log line for every command: seconds waited, seconds run and exit code
- install with one line, or let a coding agent set it up
