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

# Through `open`, so macOS asks for permissions in NotchOne's name and not the shell's.
start() { # log-name args...
  local log=$OUT/$1.log; shift
  open -n --stdout $log --stderr $log $APP --args "$@" || problem "open failed"
}
pid() { pgrep -nf "^$APP/Contents/MacOS/NotchOne"; }
stop() { # name
  local p=$(pid)
  [ -n "$p" ] || { problem "$1: it had quit by itself"; return; }
  kill $p
  for i in {1..20}; do kill -0 $p 2>/dev/null || return; sleep 0.25; done
  problem "$1: it didn't quit within 5 s"; kill -9 $p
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
    note "after 20 s: $(footprint $P 2>/dev/null | grep -m1 -oE 'Footprint: [0-9.]+ [KMG]B'), CPU time $(ps -o cputime= -p $P | tr -d ' ')"
    sleep 10
    note "after 30 s: CPU time $(ps -o cputime= -p $P | tr -d ' ')"
  fi
  stop first-launch
  # Past the tour: the closed notch and a message from the command line tool.
  start closed $QUIET -onboardingVersion 99 -whatsNewSeenVersion 99
  sleep 6; picture closed
  $APP/Contents/Helpers/notch say "Hello from macOS $(sw_vers -productVersion)" || problem "the notch tool failed"
  sleep 1.5; picture message
  stop closed
else
  APP=${3:A}
  BASE=(-updateChecksEnabled NO -onboardingVersion 99 -whatsNewSeenVersion 99 -hiddenTabs "" -tabOrder ""
        -notchStyle glass -glassStrength 0.6 -petEnabled YES -petHome notch -debugDevices sample
        -displayControlEnabled YES -debugDisplays YES -weatherLocationSource city -weatherCityName Istanbul
        -weatherCityLatitude 41.01 -weatherCityLongitude 28.98 -debugPinOpen YES -debugTrack "Late Night Drive")
  shot() { # name args...
    local n=$1; shift
    start $n $BASE "$@"; sleep 4; picture $n; stop $n
  }
  for tab in home nowPlaying weather shelf clipboard search translate system notes notifications mirror displays pasha; do
    shot tab-$tab -debugTab $tab -debugNotifications YES
  done
  for page in general appearance integrations displays privacy about; do shot settings-$page -debugSettings $page; done
  shot tour -debugTour tabs
  shot compact -notchMode compact
  shot glass-clear -debugTab home -glassStrength 0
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
