#!/bin/zsh
# How often the Pasha tab, before and after, and a bare canvas crash on this Mac.
[ -n "${CI:-}" ] || exit 1
R=${1:A}/report.txt
swiftc -parse-as-library -swift-version 5 ${0:A:h}/canvas.swift -o $TMPDIR/canvas || exit 1
N=20
ok=0; for i in {1..$N}; do $TMPDIR/canvas > $TMPDIR/c.log 2>&1 && ok=$((ok + 1)); cat $TMPDIR/c.log >> ${R:h}/canvas.log; done
print "bare canvas: $ok of $N survived" | tee -a $R
for b in old new; do
  A=$PWD/$b/Debug/NotchOne.app; ok=0
  for i in {1..$N}; do
    $A/Contents/MacOS/NotchOne -updateChecksEnabled NO -onboardingVersion 99 -whatsNewSeenVersion 99 -petEnabled YES -petHome notch -debugPinOpen YES -debugTab pasha > $TMPDIR/n.log 2>&1 & p=$!
    sleep 5; kill -0 $p 2>/dev/null && ok=$((ok + 1)); kill $p 2>/dev/null; wait $p 2>/dev/null; grep -i assert $TMPDIR/n.log >> ${R:h}/$b.log
  done
  print "Pasha tab, $b build: $ok of $N survived" | tee -a $R
done
sort ${R:h}/*.log | uniq -c | tee -a $R
