# Changelog

Commits follow [Conventional Commits](https://www.conventionalcommits.org), versions follow [Semantic Versioning](https://semver.org).

## Unreleased

### Features

- `TURN_NAME` gives a command a name of its own in the log
- two commands may always run (below 16 processor threads one of them must be `ci`); each further one starts only after two seconds or more in which the processor was at least half idle on average and no command started
- the number of places follows from the computer: one, and one more for every eight processor threads, at least two; the last one is for `ci`

### Bug Fixes

- `turn` skips a message when stderr is full without changing the flags other writers share
- a pipeline sees the end of output as soon as the command closes it
- `turn` checks for cancellation before starting the command and keeps its exit code during cleanup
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
