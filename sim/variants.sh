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
variant "a place per 4 threads" next.blood 's|1 \+ threads / 8|1 + threads / 4|'
both=(next.blood 's/QUIET_NS: u64 = 2_/QUIET_NS: u64 = 1_/' next.blood 's|1 \+ threads / 8|1 + threads / 4|')
variant "both" "${both[@]}"
variant "a third idle" next.blood 's/idle \* 2 >= all/idle * 3 >= all/'
variant "a quarter idle" next.blood 's/idle \* 2 >= all/idle * 4 >= all/'
variant "nobody let in for 20 s, second for ci" sim/compare.blood 's/(OPEN_THEN: u64 = )3/\12/'
variant "v0.2.0" sim/compare.blood 's/next\(tickets, at, open\)/next(tickets, at)/'
{ git -C "$repo" show v0.2.0:next.blood; echo; echo 'fn places(threads: u64) -> u64 { threads }'; sed -n '/^\/\/\/ How long the processor must/,$p' "$repo/next.blood"; } >"$dir/next.blood"
variant "no turn at all" sim/compare.blood 's/c.kind != .Terminal \&\& next/false \&\& next/'

build() { (cd "$top/$1" && nice -n 19 blood build compare.main -o ./compare >out 2>&1 || cat out); }
last=$((${#variants[@]} - 1))
for half in 0 1; do
    for ((v = half; v <= last; v += 2)); do build "$v"; done &
done
wait

row() { # VARIANT NAME ARGUMENTS...
    local dir=$top/$1 name=$2; shift 2
    echo "$name|$(nice -n 19 "$dir/compare" $threads "$@")"
}
table() { # TITLE SPEED LOG-OR-SEED OUTSIDE
    printf '\n%s, %s threads busy outside at times\n' "$1" "$4"
    {
        echo "rule|slowdown|waited, s|9 of 10|worst|under 10 s: waited, s|9 of 10|worst|too full, s|small job, 9 of 10 (estimate)|worst|commands"
        for ((v = 0; v <= last; v++)); do
            [[ ${variants[v]} == nobody* ]] && { row $v "${variants[v]}" "${@:2}" nobody 20; continue; }
            row $v "${variants[v]}" "${@:2}"
            [[ ${variants[v]} == "as it is" || ${variants[v]} == both ]] || continue
            for n in 10 20 30 60; do row $v "${variants[v]}, second if nobody let in for $n s" "${@:2}" nobody $n; done
            for n in 10 20 30 60; do row $v "${variants[v]}, second if one waited $n s" "${@:2}" waited $n; done
            row $v "${variants[v]}, always a second" "${@:2}" waited 0
        done
        [[ $3 == */log && $2 == 1 && $4 == 0 ]] && awk '
            $4 == "waited" && $6 == "ran" { w = $5 + 0; r = $7 + 0; if (!r) r = 0.05; sum += (w + r) / r; all += a[++n] = w; if (r < 10) short += b[++m] = w }
            function up(v, k,  i, j, t) { while (++i < k) for (j = i; j && v[j] > v[j + 1]; j--) { t = v[j]; v[j] = v[j + 1]; v[j + 1] = t } }
            END { up(a, n); up(b, m); printf "the log itself (0.0 s counts as 0.05)|%.1f|%d|%.1f|%.1f|%d|%.1f|%.1f|-|-|-|%d\n", sum / n, all, a[n - int(n / 10)], a[n], short, b[m - int(m / 10)], b[m], n }' "$3"
    } | column -t -s '|'
}
for outside in 0 4 8 12; do
    [[ $log ]] && table "The log" 1 "$top/log" $outside
    table "A made-up day" 1 1 $outside
done
[[ $log ]] && table "The log, twice as fast" 2 "$top/log" 8
exit 0
