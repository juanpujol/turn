#!/usr/bin/env bash
# How long does one small fixed job take on this computer right now? It runs outside the queue, on four
# processor threads, and takes about half a second when nothing else runs. Prints a line:
#   WHEN LABEL SECONDS-IT-TOOK SECONDS-OF-PROCESSOR-TIME
# Run it every few minutes and compare the third number: ./probe.sh before >>probe.log
exec perl -MTime::HiRes=clock_gettime,CLOCK_MONOTONIC -MPOSIX=strftime -e '
    my $start = clock_gettime(CLOCK_MONOTONIC);
    for (1 .. 4) { fork // die or do { my $x = 0; $x += $_ % 7 for 1 .. 20_000_000; exit } }
    1 while wait > 0;
    my $took = clock_gettime(CLOCK_MONOTONIC) - $start;
    my (undef, undef, $user, $system) = times;
    printf "%s %s %.2f %.2f\n", strftime("%Y-%m-%dT%H:%M:%SZ", gmtime), $ARGV[0] // "-", $took, $user + $system;
' -- "$@"
