#!/usr/bin/env bash
# Compares variants of the rule: edits scratch copies, builds each and replays the same commands with all.
# Usage: sim/variants.sh [log], on two processor threads. Without a log only the made-up days are shown.
repo=$(realpath "$(dirname "$0")/..")
log=$1
threads=16
[[ -z $log || -r $log ]] || { echo "cannot read $log"; exit 1; }
top=$(mktemp -d)
trap 'rm -rf "$top"' EXIT
[[ $log ]] && cp "$log" "$top/log" # It may grow in the meantime.

variants=()
variant() { # NAME FILE SED...: the rule with these edits. Each edit must change something.
    dir=$top/${#variants[@]}
    variants+=("$1")
    mkdir -p "$dir/sim"
    cp "$repo"/{package.blood,package.lock,main.blood,next.blood,queue.blood,stats.blood,system.blood} "$dir"
    cp "$repo"/sim/*.blood "$dir/sim"
    shift
    while (($#)); do
        cp "$dir/$1" "$top/before"
        sed -i -E "$2" "$dir/$1"
        cmp -s "$top/before" "$dir/$1" && { echo "no change: $2"; exit 1; }
        shift 2
    done
}
variant "as it is"
variant "1 quiet second" next.blood 's/QUIET_NS: u64 = 2_/QUIET_NS: u64 = 1_/'
variant "3 quiet seconds" next.blood 's/QUIET_NS: u64 = 2_/QUIET_NS: u64 = 3_/'
variant "a place per 4 threads" next.blood 's|1 \+ threads / 8|1 + threads / 4|'
variant "a place per 2 threads" next.blood 's|1 \+ threads / 8|1 + threads / 2|'
variant "a third idle" next.blood 's/idle \* 2 >= all/idle * 3 >= all/'
variant "a quarter idle" next.blood 's/idle \* 2 >= all/idle * 4 >= all/'
variant "look every 100 ms" sim/compare.blood 's/LOOK: u64 = 250_/LOOK: u64 = 100_/'
variant "look every 500 ms" sim/compare.blood 's/LOOK: u64 = 250_/LOOK: u64 = 500_/' next.blood 's/FRESH_NS: u64 = 500_/FRESH_NS: u64 = 750_/'
variant "1 second, per 4 threads" next.blood 's/QUIET_NS: u64 = 2_/QUIET_NS: u64 = 1_/' next.blood 's|1 \+ threads / 8|1 + threads / 4|'
variant "v0.2.0" sim/compare.blood 's/next\(tickets, at, open\)/next(tickets, at)/'
{ git -C "$repo" show v0.2.0:next.blood; echo; echo 'fn places(threads: u64) -> u64 { threads }'; sed -n '/^\/\/\/ How long the processor must/,$p' "$repo/next.blood"; } >"$dir/next.blood"
variant "no turn at all" sim/compare.blood 's/c.kind != .Terminal \&\& next/false \&\& next/'

build() { (cd "$top/$1" && nice -n 19 blood build compare.main -o ./compare >out 2>&1 || cat out); }
last=$((${#variants[@]} - 1))
for half in 0 1; do
    for ((v = half; v <= last; v += 2)); do build "$v"; done &
done
wait

table() { # TITLE SPEED LOG-OR-SEED
    printf '\n%s\n' "$1"
    {
        echo "rule|slowdown|9 of 10|worst|waited, s|too full, s|small job 9 of 10|worst|commands"
        for ((v = 0; v <= last; v++)); do echo "${variants[v]}|$(nice -n 19 "$top/$v/compare" $threads "$2" "$3")"; done
        [[ $3 == */log && $2 == 1 ]] && awk '
            $4 == "waited" && $6 == "ran" { w = $5 + 0; r = $7 + 0; if (!r) r = 0.05; n++; all += w; sum += s[n] = (w + r) / r }
            END { while (++i < n) for (j = i; j && s[j] > s[j + 1]; j--) { t = s[j]; s[j] = s[j + 1]; s[j + 1] = t }
                  printf "what the log says|%.1f|%.1f|%.1f|%d|-|-|-|%d\n", sum / n, s[int(n * 0.9)], s[n], all, n }' "$3"
    } | column -t -s '|'
}
if [[ $log ]]; then
    for speed in 1 2 4; do table "The log, $speed times as fast" $speed "$top/log"; done
fi
for speed in 1 2; do table "A made-up day, $speed times as fast" $speed 1; done
