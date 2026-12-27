#!/usr/bin/env bash
# Proves the built ./turn with real processes, in a queue folder of its own. Light commands only.
# Usage: blood build turn.main -o ./turn && ./prove.sh [part]
self=$(realpath "$0")
turn=$(dirname "$self")/turn
[[ -x $turn ]] || { echo "build ./turn first"; exit 1; }
unset TURN TURN_NAME
exec </dev/null
threads=$(getconf _NPROCESSORS_ONLN)
places=$((threads < 8 ? 2 : 1 + threads / 4))

check() { # name, got, want
    if [[ $2 == "$3" ]]; then echo "ok    $1"; else echo "FAIL  $1: got '$2', want '$3'"; failed=1; fi
}
lines() { cat "$@" | wc -l | xargs; }
now() { perl -MTime::HiRes=time -e 'printf "%d", time * 1e6'; }
in_terminal() { # Runs the shell line $1 in a new terminal.
    if [[ $(uname) == Darwin ]]; then script -q /dev/null sh -c "trap : INT QUIT; $1; exit \$?"; else script -qec "$1" /dev/null; fi
}
sees() { # Waits up to 5 seconds for a line in `turn status`.
    for _ in {1..100}; do "$turn" status 2>&1 | grep -q "$1" && return; sleep 0.05; done
    echo "FAIL  never saw '$1' in turn status"
    failed=1
}
sees_not() { # Waits up to 5 seconds until no line of `turn status` has $1.
    for _ in {1..100}; do "$turn" status 2>&1 | grep -q "$1" || return; sleep 0.05; done
    echo "FAIL  still saw '$1' in turn status"
    failed=1
}
hears() { # Waits up to 5 seconds until the file `told` has $1.
    for _ in {1..100}; do grep -q "$1" told && return; sleep 0.05; done
    echo "FAIL  never heard '$1'"
    failed=1
}
hold() { # Takes the two places that need no room, one for high. No third one starts: `room` cannot be written.
    TURN=high "$turn" sleep 31 2>/dev/null & keeper=$!
    sees "running high.*sleep 31"
    "$turn" sleep 30 2>held & holder=$!
    sees "running normal.*sleep 30"
    # Starts can remove an empty directory. Keep the look blocked until this test ends.
    mkdir -p turn/room/keep
}
free() { kill "$holder"; wait "$holder"; } # Leaves one place.
free_all() { kill "$keeper"; wait "$keeper" 2>/dev/null; }

crowd() {
    for i in {1..40}; do
        kinds=(high low high normal high junk)
        TURN=${kinds[i % 6]} "$turn" sh -c 'echo "+ $TURN" >>marks; sleep 0.05; echo "- $TURN" >>marks' 2>/dev/null &
    done
    wait
    # Starts are never two seconds apart, so there is no third. With two places the second is for high.
    check "40 at once: started, no third, one place kept for high, left running" "$(awk '
        { d = $1 == "+" ? 1 : -1; n += d; if ($2 != "high") m += d; s += d > 0 }
        n > most { most = n } m > most_m { most_m = m }
        END { print s, (most <= 2), (most_m <= (places > 2 ? 2 : 1)), n }' places="$places" marks)" "40 1 1 0"
    check "40 lines in log, all with an end" "$(grep -cE '^[0-9TZ:-]{20} (high|normal|low) sh waited [0-9.]+s ran [0-9.]+s exit 0 cpu [0-9.]+s$' turn/log) $(lines turn/log)" "40 40"
    check "no tickets left" "$(ls turn)" log
    check "the folder is private" "$(ls -ld turn | cut -c1-10)" drwx------
}

killed() {
    hold
    "$turn" sh -c 'echo first >>ran' 2>/dev/null & first=$!
    sees "waiting.*first"
    "$turn" sh -c 'echo second >>ran' 2>/dev/null & second=$!
    sees "waiting.*1 ahead.*second"
    kill -9 "$first"
    wait "$first" 2>/dev/null
    sees "waiting.*0 ahead.*second"
    child=$(pgrep -P "$holder")
    kill -9 "$holder"
    wait "$holder" 2>/dev/null
    wait "$second"
    check "holder and first waiter killed: only the second waiter runs" "$(cat ran)" second
    check "the killed holder's command runs on" "$(basename "$(ps -o comm= -p "$child")")" sleep
    kill "$child"
    check "log says who ended unseen and who stopped waiting" "$(cut -d' ' -f2- turn/log | sed -E 's/[0-9.]+s/Ns/g' | sort)" "normal sh stopped waiting within Ns
normal sh waited Ns ran Ns exit 0 cpu Ns
normal sleep ended unseen within Ns"
    free_all
}

keys() { # Types Ctrl+C or the given key after half a second into a real terminal that runs $1.
    { sleep 0.5; printf '%b' "${2:-\003}"; sleep 0.7; } | in_terminal "$1"
}
terminal() {
    cat >counts <<'S'
trap 'n=$((n+1))' INT
trap '' QUIT
test -t 0 && test -t 1 && echo tty
for i in 1 2 3 4 5 6 7 8 9 10; do sleep 0.1; done
echo "ints=$n"
exit 9
S
    out=$(keys "$turn sh counts"); code=$?
    check "Ctrl+C while running: exit code, one signal" "$code $(tr -cd 'a-z0-9=' <<<"$out")" "9 ttyints=1"
    keys "$turn sleep 5" >/dev/null
    check "Ctrl+C ends a command that does not catch it" $? 130
    keys "$turn sh counts" '\034' >/dev/null
    check 'Ctrl+\ waits for a command that ignores it' $? 9
    hold
    out=$(keys "$turn echo ran </dev/null"); code=$?
    check "Ctrl+C while waiting: exit code, command not run" "$code $(grep -c '^ran' <<<"$out")" "130 0"
    check "Ctrl+C while waiting: ticket gone" "$("$turn" status | grep -c waiting)" 0
    { sleep 1; } | in_terminal "$turn sleep 0.7" >/dev/null &
    sees "running terminal.*sleep 0.7 (.*script"
    free
    free_all
    wait
    check "a terminal command is in log with its parents" "$(grep -c 'terminal [a-z]* waited 0.0s ran [0-9.]*s exit [0-9]* cpu [0-9.]*s: .*script' turn/log)" 4
}

messages() {
    hold
    TURN=terminal "$turn" sleep 0.1 2>told & waiter=$!
    sees "waiting normal, .* 0 ahead: sleep 0.1"
    hears "0 ahead"
    sleep 0.6
    TURN=high "$turn" sleep 3 2>/dev/null &
    hears "1 ahead"
    sleep 0.6
    free
    wait "$waiter"
    check "a waiter hears of each change once" "$(cat told)" "turn: waiting, 0 ahead, running: sleep, sleep
turn: waiting, 1 ahead, running: sleep, sleep
turn: waiting, 0 ahead, running: sleep, sleep"
    free_all
    wait
}

nested() {
    out=$(timeout 5 "$turn" sh -c "$turn echo in; $turn sh -c '$turn echo deep'; env -i XDG_RUNTIME_DIR=\"\$XDG_RUNTIME_DIR\" $turn echo clean" 2>&1)
    check "nested, twice nested and through env -i run at once" "$out" $'in\ndeep\nclean'
    logged=1
    if unshare -Urpf true 2>/dev/null; then # A sandbox with process numbers of its own, but the outer /proc.
        out=$("$turn" unshare -Urpf timeout 5 "$turn" echo in 2>&1)
        check "nested in a sandbox runs at once" "$out" in
        logged=2
    fi
    check "nested ones take no ticket" "$(lines turn/log)" $logged
}

warns() { # Runs a command that must run once, keep its exit code and add one warning line.
    out=$("$turn" sh -c 'echo ran; exit 3' 2>err); code=$?
    check "$1: runs once with one warning" "$out $code $(grep -c 'without a place' err) $(lines err)" "ran 3 1 1"
}
broken() {
    XDG_RUNTIME_DIR=$PWD/none warns "no runtime folder"
    XDG_RUNTIME_DIR=$PWD/$'two\nlines' warns "a line break in the folder's name"
    echo >turn
    warns "a file in its place"
    rm turn
    "$turn" true
    chmod 500 turn
    warns "folder not writable"
    chmod 710 turn
    warns "a folder the group can enter"
    chmod 701 turn
    warns "a folder others can enter"
    chmod 700 turn
    mv turn real
    ln -s real turn
    warns "a link in its place"
    rm turn
    mv real turn
    rm turn/log
    mkfifo turn/log
    out=$("$turn" sh -c 'echo ran; exit 3' 2>err); code=$?
    check "log is a pipe that nobody reads: runs once, warns once" "$out $code $(grep -c 'no line in log' err) $(lines err)" "ran 3 1 1"
    rm turn/log
    echo junk >turn/12
    mkfifo turn/13
    mkdir turn/14
    check "junk tickets are ignored" "$("$turn" echo ran 2>&1)" ran
    rm -r turn/1[34]
    hold
    ticket=$(grep -l "sleep 30" turn/[0-9]*)
    chmod 0 "$ticket"
    warns "a running ticket that cannot be read"
    chmod 600 "$ticket"
    "$turn" sh -c 'echo ran >>ran' 2>err &
    sees "waiting.*echo ran"
    rm -rf turn
    wait $!
    check "folder deleted while waiting: runs once, warns once" "$(cat ran) $(grep -c 'without a place' err)" "ran 1"
    free
    check "folder deleted while running: one warning at the end" "$(grep -c 'no line in log' held) $(lines held)" "1 1"
    free_all
}
busy() {
    "$turn" perl -e 'open F, "+<", shift and flock F, 2 or die; fork or sleep 1' turn/.queue.lock
    check "run time excludes the wait to log" "$(awk '{ print ($9 == 0 && $7+0 < 0.9) }' turn/log)" 1
    perl -e 'open F, "+<", shift; flock F, 2; sleep 3' turn/.queue.lock &
    sleep 0.2
    start=$(now)
    warns "lock held by someone else"
    check "it waits 2 seconds for the lock" $((($(now) - start) / 1000000)) 2
    wait
}

order() {
    hold
    for kind in low junk ci check high merge; do
        TURN=$kind "$turn" sh -c "echo $kind >>ran" 2>/dev/null &
        sees "waiting.*echo $kind"
    done
    free
    sees_not waiting
    free_all
    wait
    check "high first, old and unknown words in order, low last" "$(xargs <ran)" "high junk ci check merge low"
}

cli() {
    check "stats before the first command" "$("$turn" stats 2>&1)" "nothing to sum up yet"
    XDG_RUNTIME_DIR=$PWD/missing "$turn" status 2>err
    check "status reports a broken queue" "$? $(grep -c 'no status' err)" "1 1"
    out=$(XDG_RUNTIME_DIR=$PWD/missing "$turn" status --json 2>err)
    check "so does its JSON, with nothing on stdout" "$? $out$(grep -c 'no status' err)" "1 1"
    "$turn" sleep 2 &
    sees "running.*sleep 2"
    check "JSON tells the process of turn" "$("$turn" status --json | grep -c "\"pid\":$!,\"state\":\"running\",\"rank\":\"normal\".*\"command\":\"sleep 2\"")" 1
    wait
    check "JSON of an empty queue, with the day" "$("$turn" status --json | grep -c '"commands":\[\],"day":{"commands":1,"waited":0,"median_wait_ms":null}}$')" 1
    printf '%s\n' '#!/bin/sh' 'printf "<%s>\n" "$@"' >status
    chmod +x status
    check "status with arguments runs the program, keeping empty and spaced arguments" \
        "$(PATH=$PWD:$PATH "$turn" status '' 'a b')" $'<>\n<a b>'
    (trap '' PIPE; exec "$turn" sh -c 'kill -PIPE $$; exit 9')
    check "the command inherits an ignored SIGPIPE" $? 9
    if [[ $(uname) == Linux ]]; then
        (trap '' CHLD; exec "$turn" sh -c 'exit 7') 2>err
        check "lost exit code" "$? $(grep -c 'exit code is lost' err)" "1 1"
    fi
}

installer() { # Two local releases. No network or changes outside this part's folder.
    export HOME="$PWD/new home"
    bin=$HOME/.local/bin
    script=${self%/*}/install.sh
    printf '%s\n' '#!/bin/sh' 'echo "$platform"' >uname
    printf '%s\n' '#!/bin/sh' 'cp "$HOME/${3##*/}" "$HOME/${5##*/}" .' >curl
    chmod +x uname curl
    export PATH="$PWD:$PATH"
    mkdir "$HOME"
    usage='turn <command>   wait for a place, then run the command'
    printf '#!/bin/sh\n# %s\nexit 2\n' "$usage" >"$HOME/turn-linux-x64"
    printf '#!/bin/sh\n# %s\nexit ${smoke:-2}\n' "$usage" >"$HOME/turn-macos-arm64"
    (cd "$HOME" && if command -v sha256sum >/dev/null; then sha256sum turn-*; else shasum -a 256 turn-*; fi) >"$HOME/SHA256SUMS"
    sed '$d' "$script" | platform='Linux x86_64' sh >out 2>err
    check "an incomplete installer touches nothing" "$(test -e "$bin"; echo $?)" 1
    mkdir -p "$bin"
    echo "another turn status" >"$bin/turn"
    platform='Linux x86_64' sh "$script" >out 2>err
    check "an unrelated turn stays in place" "$? $(cat "$bin/turn")" "1 another turn status"
    rm "$bin/turn"
    platform='Linux x86_64' sh "$script" >out
    check "fresh install and PATH hint" "$? $(grep -c 'export PATH' out) $(cat "$bin/turn")" "0 1 $(cat "$HOME/turn-linux-x64")"
    export platform='Darwin arm64'
    smoke=1 sh "$script" >out 2>err
    check "failed smoke test leaves the old program" "$? $(cat "$bin/turn")" "1 $(cat "$HOME/turn-linux-x64")"
    PATH="$bin:$PATH" sh "$script" >out
    check "update in PATH" "$? $(grep -c 'export PATH' out) $(cat "$bin/turn")" "0 0 $(cat "$HOME/turn-macos-arm64")"
    echo '# damaged' >>"$HOME/turn-macos-arm64"
    sh "$script" >out 2>err
    check "bad checksum leaves the old program and no temporary files" "$? $(ls -A "$bin") $(grep -c damaged "$bin/turn")" "1 turn 0"
    if command -v sha256sum >/dev/null && command -v shasum >/dev/null; then
        # Hide sha256sum for one run so the fallback gets the same damaged file.
        for tool in cp mkdir mktemp grep rm chmod mv shasum perl; do ln -s "$(command -v "$tool")" "$tool"; done
        PATH=$PWD /bin/sh "$script" >out 2>err
        check "shasum rejects a bad update too" "$? $(grep -c 'download is damaged' err)" "1 1"
    fi
    platform=unknown sh "$script" >out 2>err
    check "unsupported system" "$? $(lines err)" "1 1"
}

codes() {
    "$turn" sh -c 'exit 7'; check "exit code" $? 7
    "$turn" sh -c 'kill -9 $$'; check "killed by a signal" $? 137
    out=$("$turn" no-such-command 2>&1); check "missing command" "$? $out" "127 turn: no-such-command: No such file or directory"
    out=$("$turn" /etc/passwd 2>&1); check "not a program" "$? $out" "126 turn: /etc/passwd: Permission denied"
    check "exit codes in log" "$(grep -oE '[^ ]+ waited .*' turn/log | sed -E 's/ waited.*exit//; s/ cpu.*//' | xargs)" "sh 7 sh 137 no-such-command 127 passwd 126"
    mkdir "secret folder"; ln -s /usr/bin/true "secret folder/fine"; "$turn" "secret folder/fine" secret
    check "log has the program's name only" "$(tail -1 turn/log | cut -d' ' -f3) $(grep -c secret turn/log)" "fine 0"
    TURN_NAME="unit / step 2" "$turn" sh -c 'echo "$TURN_NAME"' secret >said
    check "log has the name from the caller, the command its variable" "$(tail -1 turn/log | cut -d' ' -f3) $(cat said)" "unit---step-2 unit / step 2"
    out=$("$turn" 2>&1); check "turn alone: usage" "$? $(lines <<<"$out")" "2 3"
    check "stdin and bytes" "$(printf 'a\xffb' | "$turn" cat | od -An -tx1 | xargs)" "61 ff 62"
    check "same environment" "$(env -u _ "$turn" env | grep -v ^_=)" "$(env -u _ env | grep -v ^_=)"
    for signal in TERM HUP; do
        rm -f up
        "$turn" sh -c "trap 'exit 5' $signal; echo >up; for i in 1 2 3 4 5 6 7 8 9; do sleep 0.2; done" &
        until [[ -e up ]]; do sleep 0.05; done
        kill -$signal $!
        wait $!
        check "$signal reaches the command" $? 5
    done
}

work() { # Two grandchildren. The sum needs both whole and fractional seconds.
    cat >busy <<'P'
for (1 .. 2) { fork or do {
    -e "/" while (times)[1] < 0.3;
    while ((times)[0] < 0.55) { $x++ for 1 .. 50000 }
    exit
} }
1 while wait > 0;
P
    "$turn" sh -c 'perl busy; true'
    check "log has elapsed time and the processor time of both children ($(cut -d' ' -f6,7,10,11 turn/log))" \
        "$(awk '{ print ($7+0 >= 0.6 && $11+0 >= 1.5 && $11+0 < 2) }' turn/log)" 1
    check "stats sums it up" "$("$turn" stats | grep -c "^1 commands since\|^they ran .* and used\|^  sh: .* in 1 commands")" 3
}

room() { # Needs a computer that is at least a quarter idle, so it can only tell when a third one starts.
    : >starts
    kinds=(normal) # The last place is for high.
    for ((i = 2; i < places; i++)); do kinds+=(normal); done
    kinds+=(high normal)
    for kind in "${kinds[@]}"; do
        ((${#more[@]} == 1)) && start=$(now)
        TURN=$kind "$turn" sh -c 'perl -MTime::HiRes=time -e "printf qq(%d\n), time * 1000" >>starts; exec sleep 25' 2>/dev/null & more+=($!)
        sees "$kind, .*starts"
        until [[ $(lines starts) -ge $((${#more[@]} < 2 ? ${#more[@]} : 2)) ]]; do sleep 0.02; done
        ((${#more[@]} == 2)) && check "a second one starts at once" "$((($(now) - start) / 1000000))" 0
    done
    for ((n = places * 25; n; n--)); do (($(lines starts) >= places)) && break; sleep 0.1; done
    ((places == 2)) && sleep 5
    if [[ $(lines starts) == "$places" ]]; then
        check "$places run, one of them high, the next waits" "$("$turn" status | cut -d' ' -f1,2 | sort | uniq -c | xargs)" "1 running high, $((places - 1)) running normal, 1 waiting normal,"
        # Between a start and its line some milliseconds pass.
        check "each after the second waited for two quiet seconds" "$(sort -n starts | awk 'NR > 2 && $1 - last < 1900 { early++ } { last = $1 } END { print early + 0 }')" 0
    else
        echo "time  $(lines starts) of $places started: no room on this computer now, not tested that more start"
    fi
    kill "${more[@]}"
    wait 2>/dev/null
}

full() {
    cat >filled <<'P'
use Fcntl qw(:DEFAULT);
pipe R,W or die;
fcntl W,F_SETFL,O_NONBLOCK or die;
1 while syswrite W, "x" x 512;
1 while syswrite W, "x";
fcntl W,F_SETFL,0 or die;
open STDERR, ">&", W or die;
system { $ARGV[0] } @ARGV;
exit($? || (fcntl(W,F_GETFL,0) & O_NONBLOCK) ? 1 : 0);
P
    hold
    timeout 5 perl filled "$turn" touch ran & waiter=$!
    sees 'waiting.*touch ran'
    free
    wait "$waiter"
    check "a full stderr lets a waiter go on" "$? $(test -e ran; echo $?)" "0 0"
    free_all
    XDG_RUNTIME_DIR=$PWD/none timeout 5 perl filled sh -c '
        for i in 1 2 3 4 5 6 7 8; do "$1" touch "started$i" & done
        wait
    ' sh "$turn"
    check "several warnings can share a full stderr" "$? $(ls started* | wc -l | xargs)" "0 8"
}

pipes() {
    # Wait for EOF before replying, and for a broken pipe before letting the command end.
    mkfifo gate
    timeout 3 perl -MIPC::Open2 -e '
        $p = open2(\*R, \*W, @ARGV, "sh", "-c", "exec >&-; read x");
        die if defined <R>;
        print W "done\n";
        waitpid $p, 0; exit($? >> 8);
    ' "$turn"
    check "stdout ends as soon as the command closes it" $? 0
    timeout 3 perl -MIPC::Open2 -e '
        $SIG{PIPE} = "IGNORE";
        $p = open2(\*R, \*W, @ARGV, "sh", "-c", "exec <&-; echo up; read x <gate");
        <R> or die;
        # The parent may still be returning from spawn.
        1 while syswrite(W, "x" x 512);
        $closed = $!{EPIPE};
        open G, ">", "gate" or die; close G;
        waitpid $p, 0; exit !$closed;
    ' "$turn"
    check "stdin closes with the command" $? 0

    # With both streams closed on entry the ticket and signal watcher can be fds 1 and 0.
    "$turn" sh -c 'echo up >ready; exec sleep 4' <&- >&- 2>err & wrapper=$!
    until [[ -s ready ]]; do sleep 0.02; done
    sees 'running.*sleep 4'
    kill -TERM "$wrapper"
    wait "$wrapper"
    check "reused descriptors keep the ticket, forwarding and log" "$? $(lines err) $(grep -c 'exit 143' turn/log)" "143 0 1"
}

finish() {
    mkfifo gate
    for signal in TERM HUP; do
        rm -f up
        "$turn" sh -c 'echo $$ >up; read x <gate; exit 7' & wrapper=$!
        until [[ -s up ]]; do sleep 0.02; done
        # Keep turn in finish until the child is reaped and the signal has been sent.
        perl -e '
            open L, "+<", "turn/.queue.lock" or die; flock L, 2 or die;
            open G, ">", "gate" or die; close G;
            select undef, undef, undef, 0.01 while kill 0, $ARGV[0];
            kill $ARGV[1], $ARGV[2] or die;
        ' "$(cat up)" "$signal" "$wrapper"
        wait "$wrapper" 2>/dev/null
        check "$signal while logging leaves the exit code alone" $? 7
    done
}

names() {
    hold
    "$turn" 'API_KEY=value' cmd 2>err & waiter=$!
    sees 'waiting.*API_KEY'
    check "a mistaken assignment puts only its name in the ticket" "$(sed -n 2p "$(grep -l API_KEY turn/[0-9]*)")" API_KEY
    free
    wait "$waiter"
    check "the failed command keeps its code without printing or logging the value" "$? $(grep -c value err turn/log | cut -d: -f2 | xargs) $(tail -1 turn/log | cut -d' ' -f3)" "127 0 0 API_KEY"
    free_all
    mkfifo gate
    ln -s /bin/sh $'bad\033name'
    "$turn" $'./bad\033name' -c 'printf "%s" "$1" >raw; read x <gate' sh $'a\rb\177c' &
    bad=$!
    sees 'running.*bad name.*a b c'
    echo x >gate
    wait "$bad"
    check "only the command sees the control characters" "$(cat raw) $(grep -c $'\033' turn/log)" $'a\rb\177c 0'
}

added() {
    perl -MTime::HiRes=time -e '
        for (1 .. 150) {
            for my $how ("bare", "turn") {
                my @run = $how eq "turn" ? ($ARGV[0], "/usr/bin/true") : "/usr/bin/true";
                my $start = time;
                system { $run[0] } @run;
                push @{ $ms{$how} }, (time - $start) * 1000;
            }
        }
        for my $how ("bare", "turn") {
            my @t = sort { $a <=> $b } @{ $ms{$how} };
            printf "time  %s: median %.2f ms, 95th percentile %.2f ms\n", $how, $t[75], $t[142];
        }' "$turn"
}

parts=(crowd killed terminal messages nested broken busy order codes work cli full pipes finish names installer)
top=$(mktemp -d) && cd "$top" || exit 1
trap 'chmod -R u+w "$top"; rm -rf "$top"' EXIT
if [[ $1 ]]; then # One part, in the fresh folder.
    [[ " ${parts[*]} room added " == *" $1 "* ]] || { echo "parts: ${parts[*]} room added"; exit 2; }
    export XDG_RUNTIME_DIR=$top
    failed=0
    "$1"
    exit "$failed"
fi
part() { # Runs one part for 20 seconds at most.
    # Bash starts background jobs with Ctrl+C ignored; perl undoes that.
    TMPDIR=$top perl -e '$SIG{INT} = $SIG{QUIT} = "DEFAULT"; exec @ARGV' timeout -k 2 20 "$self" "$1" >"$top/$1.out" 2>&1; (($? < 124)) || echo "FAIL  $1 did not end" >>"$top/$1.out"
}
for p in "${parts[@]}"; do part "$p" & done
wait
part room
cat "$top"/*.out
oks=$(cat "$top"/*.out | grep -c '^ok ')
fails=$(cat "$top"/*.out | grep -cvE '^(ok|time) ')
echo "$oks ok, $fails lines that are not ok, ${SECONDS}s"
((fails == 0))
