#!/bin/zsh
# Sends each prompt in a file to the iPhone app by deep link, one at a time, and
# waits for the app log to show a new "final reply turn=" line (or 180 s).
#
#   EI_IOS_DEVICE=<udid or name> [EI_IOS_BUNDLE=ai.ecoinference.eiapp] \
#     zsh run_ios.sh ../prompts/python.txt [out_dir]
#
# The model must already be loaded in the app. Afterwards out_dir/app.log holds
# the app's debug log; lines after the number in out_dir/start_line are this run.
set -u
prompts=${1:?usage: run_ios.sh <prompts.txt> [out_dir]}
D=${2:-./out}; mkdir -p $D
U=${EI_IOS_DEVICE:?set EI_IOS_DEVICE to the iPhone UDID or name}
B=${EI_IOS_BUNDLE:-ai.ecoinference.eiapp}
pull(){ xcrun devicectl device copy from --device $U --domain-type appDataContainer --domain-identifier $B \
          --source Documents/ecoinference_debug.log --destination $D/app.log >/dev/null 2>&1; }
count(){ pull; grep -c "final reply turn=" $D/app.log 2>/dev/null || echo 0; }
before=$(count); if [ -f $D/app.log ]; then wc -l < $D/app.log > $D/start_line; else echo 0 > $D/start_line; fi
while IFS= read -r p; do
  [ -z "$p" ] && continue
  enc=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$p")
  xcrun devicectl device process launch --device $U --payload-url "ecoinference://chat?message=$enc&send=1" $B </dev/null >/dev/null 2>&1
  t0=$(date +%s); echo "SENT: $p"
  while true; do
    sleep 6; n=$(count); [ "$n" -gt "$before" ] && break
    [ $(( $(date +%s)-t0 )) -gt 180 ] && { echo "  (no reply after 180 s)"; break; }
  done
  before=$(count); echo "  took $(( $(date +%s)-t0 )) s"
  sleep 3
done < $prompts
pull
