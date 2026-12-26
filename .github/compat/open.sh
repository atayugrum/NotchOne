#!/bin/zsh
# Opens NotchOne on a CI runner, takes pictures and fails if it quits or crashes.
# usage: open.sh published <results>            the version on the website, as a new user gets it
#        open.sh tabs <results> <NotchOne.app>  each tab and settings page of a debug build
# Only for a throwaway Mac: it writes NotchOne's real settings.
set -u
[ -n "${CI:-}" ] || { print "This is for CI only."; exit 1; }
MODE=$1; O=${2:A}; OUT=$O/$MODE; mkdir -p $OUT
REPORT=$OUT/report.txt; problems=0
note() { print -r -- "$*" | tee -a $REPORT; }
problem() { note "PROBLEM: $*"; problems=$((problems + 1)); }
picture() { screencapture -x -t jpg $OUT/$1.jpg || problem "no picture of $1"; }
note "macOS $(sw_vers -productVersion) ($(sw_vers -buildVersion)) $(uname -m)"

SCREEN=$TMPDIR/notchone-screen
[ -x $SCREEN ] || swiftc -O ${0:A:h}/screen.swift -o $SCREEN || { note "no screen helper"; exit 1; }
# GitHub's Macs reduce transparency, which turns NotchOne's glass off too.
sudo defaults write com.apple.universalaccess reduceTransparency -bool false
defaults write com.apple.universalaccess reduceTransparency -bool false 2>/dev/null
killall SystemUIServer Dock ControlCenter 2>/dev/null; sleep 3
$SCREEN wallpaper $TMPDIR/wallpaper.png; sleep 1
note "transparency reduced: $($SCREEN transparency)"

# Through `open`, so macOS asks for permissions in NotchOne's name and not the shell's.
start() { # log-name args...
  local name=$1 log=$OUT/$1.log; shift
  open -n --stdout $log --stderr $log $APP --args "$@" || problem "open failed"
  # Slow is fine on a busy runner, nothing on the screen isn't.
  local p; for i in {1..50}; do p=$(pid); [ -n "$p" ] && break; sleep 0.1; done
  local took; took=$($SCREEN wait ${p:-0} 20) && { note "$name: on the screen after $took s"; return; }
  problem "$name: nothing on the screen after 20 s"
  # What it's busy with, and whether it ever comes.
  sudo sample ${p:-0} 3 -file $OUT/$name-stuck.txt >/dev/null 2>&1; sudo chmod a+r $OUT/$name-stuck.txt
  ps -Ao pcpu,comm -r | head -6 | tee -a $REPORT
  took=$($SCREEN wait ${p:-0} 90) && note "$name: there $took s after that" || note "$name: still nothing 90 s after that"
}
pid() { pgrep -nf "^$APP/Contents/MacOS/NotchOne"; }
stop() { # name
  local p=$(pid)
  [ -n "$p" ] || { problem "$1: it had quit by itself"; return; }
  kill $p
  for i in {1..20}; do kill -0 $p 2>/dev/null || return; sleep 0.25; done
  problem "$1: it didn't quit within 5 s"; kill -9 $p
}

waits() { # sample: most of the main thread's time went on waiting. AppKit's own short calls to macOS are fine.
  awk '/^Total number in stack/ { exit }
    /^ *[0-9]+ Thread_/ { main = /main-thread/; if (main) all = $1; next }
    main && /reply_sync|dispatch_once_wait|ISIconManager/ { for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+$/) { if ($i > most) most = $i; break } }
    END { exit !(all && most > all / 2) }' $1
}
awake() { # name: a hung app still has its last picture on the screen, so look at what its main thread does
  local f=$OUT/$1-sample.txt
  sudo sample $(pid) 1 -file $f >/dev/null 2>&1; sudo chmod a+r $f
  if waits $f; then
    problem "$1: the main thread waits for another process"
  else rm -f $f; note "$1: awake"; fi
}

if [ $MODE = published ]; then
  curl -fsSL -o $TMPDIR/NotchOne.zip https://notchone.one/downloads/NotchOne-$VERSION.zip
  ditto -x -k $TMPDIR/NotchOne.zip /Applications
  APP=/Applications/NotchOne.app
  codesign --verify --deep --strict $APP 2>&1 | tee -a $REPORT; [ $pipestatus[1] = 0 ] || problem "signature"
  spctl -a -vv $APP 2>&1 | tee -a $REPORT; [ $pipestatus[1] = 0 ] || problem "Gatekeeper refuses it"
  # No update check: the site counts those as Macs running NotchOne.
  QUIET=(-updateChecksEnabled NO)
  start first-launch $QUIET
  sleep 8; picture first-launch
  sleep 12
  P=$(pid)
  if [ -n "$P" ]; then
    note "about 20 s in: $(footprint $P 2>/dev/null | grep -m1 -oE 'Footprint: [0-9.]+ [KMG]B'), CPU time $(ps -o cputime= -p $P | tr -d ' ')"
    sleep 10
    note "10 s later: CPU time $(ps -o cputime= -p $P | tr -d ' ')"
  fi
  stop first-launch
  # Past the tour: the closed notch and a message from the command line tool.
  start closed $QUIET -onboardingVersion 99 -whatsNewSeenVersion 99
  sleep 6; picture closed
  $APP/Contents/Helpers/notch say "Hello from macOS $(sw_vers -productVersion)" || problem "the notch tool failed"
  sleep 1.5; picture message
  # Resting the pointer on it opens it, leaving closes it.
  sleep 6; $SCREEN point 0 8; sleep 2; picture hover-open
  $SCREEN point 0 600; sleep 2; picture hover-left
  stop closed
else
  APP=${3:A}
  BASE=(-updateChecksEnabled NO -onboardingVersion 99 -whatsNewSeenVersion 99 -hiddenTabs "" -tabOrder ""
        -notchStyle glass -glassStrength 0.6 -petEnabled YES -petHome notch -debugDevices sample
        -displayControlEnabled YES -debugDisplays YES -weatherLocationSource city -weatherCityName Istanbul
        -weatherCityLatitude 41.01 -weatherCityLongitude 28.98 -debugPinOpen YES -debugTrack "Late Night Drive")
  shot() { # name args...
    local n=$1; shift
    start $n $BASE "$@"; sleep 2.5; picture $n; [[ $n != (settings-about|*-file)* ]] || awake $n; stop $n
  }
  for tab in home nowPlaying weather shelf clipboard search translate system notes notifications mirror displays pasha; do
    shot tab-$tab -debugTab $tab -debugNotifications YES
  done
  for page in general appearance layout nowPlaying weather translate shelf clipboard displays privacy; do
    shot settings-$page -debugSettings $page
  done
  for i in 1 2 3; do shot settings-about-$i -debugSettings about; done
  # Where a file's own icon is shown.
  print "NotchOne" > $TMPDIR/Notes.txt
  shot drag-file -debugTab home -debugDragPreview $TMPDIR/Notes.txt
  start clipboard-file $BASE -debugTab clipboard; sleep 1; note "$($SCREEN copy $TMPDIR/Notes.txt)"
  picture clipboard-file; awake clipboard-file; stop clipboard-file
  # AirDrop's button is on once macOS has drawn an icon.
  shot shelf-file -debugTab shelf -shelfPaths "(\"${TMPDIR%/}/Notes.txt\", \"/System/Library/CoreServices/Finder.app\")"
  # Its end lists what this macOS doesn't let NotchOne do.
  start settings-integrations $BASE -debugSettings integrations
  $SCREEN point 60 200; $SCREEN scroll -60; sleep 1; picture settings-integrations; stop settings-integrations
  shot tour -debugTour tabs
  shot compact -notchMode compact
  shot glass-clear -debugTab home -glassStrength 0
  shot glass-frosted -debugTab home -glassStrength 1
  shot classic-black -debugTab home -notchStyle classic
  shot large-text -debugTab home -textSize large
fi

sleep 3
for d in ~/Library/Logs/DiagnosticReports /Library/Logs/DiagnosticReports; do
  for f in $d/NotchOne*(N); do
    [ -e $O/crashes/${f:t} ] && continue
    mkdir -p $O/crashes; sudo cp $f $O/crashes/; sudo chmod a+r $O/crashes/${f:t}; problem "crash report ${f:t}"
  done
done
find $OUT -name '*.log' -empty -delete
note "$problems problem(s)"
exit $((problems > 0))
