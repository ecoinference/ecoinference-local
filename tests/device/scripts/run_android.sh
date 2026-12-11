#!/bin/zsh
# Sends each prompt of a set (prompts/*.jsonl) to the Android app by deep link over
# adb, one at a time, and waits for AgentLoop's "final reply" log line (or 150 s).
#
#   ANDROID_SERIAL=<serial or ip:5555> [ADB=adb] [EI_BENCH=tools|notools] \
#     zsh run_android.sh prompts/maths.jsonl [out_dir]
#
# EI_BENCH keeps every question on the phone; notools also gives the model no tools.
# The model must already be loaded in the app. Afterwards out_dir/agentloop.log
# holds the AgentLoop and Router logcat for the run. Score it with:
#   python3 scripts/score.py <set> out/agentloop.log
set -u
prompts=${1:?usage: run_android.sh <set.jsonl> [out_dir]}
D=${2:-./out}; mkdir -p $D
ADB=${ADB:-adb}; S=${ANDROID_SERIAL:?set ANDROID_SERIAL (adb devices)}
PKG=${EI_ANDROID_PACKAGE:-ai.ecoinference.eiapp}
bench=${EI_BENCH:+&bench=$EI_BENCH}
$ADB -s $S logcat -c </dev/null
done_count(){ $ADB -s $S logcat -d -s AgentLoop:D </dev/null 2>/dev/null | grep -c "final reply"; }
before=0
while IFS= read -r p; do
  [ -z "$p" ] && continue
  enc=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$p")
  $ADB -s $S shell "am start -a android.intent.action.VIEW -d 'ecoinference://chat?message=$enc&send=1$bench' $PKG" </dev/null >/dev/null 2>&1
  t0=$(date +%s); echo "SENT: $p"
  while true; do
    sleep 4; n=$(done_count); [ "$n" -gt "$before" ] && break
    [ $(( $(date +%s)-t0 )) -gt 150 ] && { echo "  (no reply after 150 s)"; break; }
  done
  before=$(done_count); echo "  took $(( $(date +%s)-t0 )) s"
  sleep 3
done < <(python3 -c 'import json,sys
for l in open(sys.argv[1]):
    if l.strip(): print(json.loads(l)["prompt"])' $prompts)
$ADB -s $S logcat -d -s "AgentLoop:*" "Router:*" </dev/null > $D/agentloop.log
