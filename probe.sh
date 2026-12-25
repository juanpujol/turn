#!/usr/bin/env bash
# How slow is this computer right now? Runs one small fixed job, outside the queue, and prints a line:
#   WHEN LABEL SECONDS-IT-TOOK SECONDS-OF-PROCESSOR-TIME
# On a quiet computer the job takes about half a second. Run it every few minutes, always on the same
# computer, and compare the third number: ./probe.sh before >>probe.log
exec perl -MTime::HiRes=time -MPOSIX=strftime -e '
    my $start = time;
    for (1 .. 4) { fork // die or do { my $x = 0; $x += $_ % 7 for 1 .. 20_000_000; exit } }
    1 while wait > 0;
    my $took = time - $start;
    my (undef, undef, $user, $system) = times;
    printf "%s %s %.2f %.2f\n", strftime("%Y-%m-%dT%H:%M:%SZ", gmtime), $ARGV[0] // "-", $took, $user + $system;
' -- "$@"
