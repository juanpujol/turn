#!/usr/bin/env bash
# Measures the numbers in the film and the README: eight equal jobs at once, bare and through `turn`.
# Each job splits the same amount of work over all processor threads. Use a computer that does nothing else.
turn=${1:-$(cd "$(dirname "$0")/.." && pwd)/turn}
top=$(mktemp -d) && cd "$top" || exit 1
trap 'rm -rf "$top"' EXIT
export XDG_RUNTIME_DIR=$top
exec </dev/null
cat >job <<'P'
use Time::HiRes "time";
my ($threads, $work) = @ARGV;
my $start = time;
for (1 .. $threads) { fork // die or do { my $x = 0; $x += $_ % 7 for 1 .. $work; exit } }
1 while wait > 0;
printf "%.3f %.3f\n", time - $start, time - $ENV{START};
P
now() { perl -MTime::HiRes=time -e 'printf "%.3f", time'; }
threads=$(getconf _NPROCESSORS_ONLN)
job=(perl job "$threads" "38000000")
eight() { # Through $1, if given.
    export START=$(now)
    for _ in {1..8}; do $1 "${job[@]}" 2>/dev/null & done | sort -n
}
stats() {
    awk -v how="$1" '
        { run[NR] = $1; sum += $2; if ($2 > all) all = $2; if ($1 > 5) late++ }
        END { printf "%-10s a job runs %.1f to %.1f s, over 5 s: %d of %d, average finish %.1f s, all done %.1f s\n",
            how, run[1], run[NR], late, NR, sum / NR, all }'
}
START=$(now) "${job[@]}" | stats alone
eight | stats "at once"
eight "$turn" | stats "with turn"
