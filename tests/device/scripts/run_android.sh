#!/bin/zsh
# Sends each prompt in a file to the Android app by deep link over adb, one at a
# time, and waits for AgentLoop's "runAgentLoop done" log line (or 150 s).
#
#   ANDROID_SERIAL=<serial or ip:5555> [ADB=adb] zsh run_android.sh ../prompts/python.txt [out_dir]
#
# The model must already be loaded in the app. Afterwards out_dir/agentloop.log
# holds the AgentLoop logcat for the run.
set -u
prompts=${1:?usage: run_android.sh <prompts.txt> [out_dir]}
D=${2:-./out}; mkdir -p $D
ADB=${ADB:-adb}; S=${ANDROID_SERIAL:?set ANDROID_SERIAL (adb devices)}
PKG=${EI_ANDROID_PACKAGE:-ai.ecoinference.eiapp}
$ADB -s $S logcat -c </dev/null
done_count(){ $ADB -s $S logcat -d -s AgentLoop:D </dev/null 2>/dev/null | grep -c "runAgentLoop done"; }
before=0
while IFS= read -r p; do
  [ -z "$p" ] && continue
  enc=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$p")
  $ADB -s $S shell "am start -a android.intent.action.VIEW -d 'ecoinference://chat?message=$enc&send=1' $PKG" </dev/null >/dev/null 2>&1
  t0=$(date +%s); echo "SENT: $p"
  while true; do
    sleep 4; n=$(done_count); [ "$n" -gt "$before" ] && break
    [ $(( $(date +%s)-t0 )) -gt 150 ] && { echo "  (no reply after 150 s)"; break; }
  done
  before=$(done_count); echo "  took $(( $(date +%s)-t0 )) s"
  sleep 3
done < $prompts
$ADB -s $S logcat -d -s "AgentLoop:*" </dev/null > $D/agentloop.log
