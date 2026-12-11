"""Score a device run: match each prompt in a set to the app's reply and check it.

    python3 score.py <set.jsonl> <log> [--start-line N] [--label TEXT] [--results results.csv]

<log> is the iPhone app log (out/app.log from run_ios.sh; pass --start-line with the
number in out/start_line) or the Android logcat (out/agentloop.log from
run_android.sh). The format is detected from the lines.

Each line of a set is a JSON object:
    id, prompt          required
    tools               list of acceptable tools; [] = must not call a tool; absent = not checked
    numbers             every one must appear in the reply
    any_numbers         at least one must appear
    tol                 relative tolerance for numbers (default 0: exact)
    text                regular expression the reply must match (case-insensitive)

Replies are matched to prompts in order: the n-th question the app logs after the
start line is the n-th prompt of the set. A number "appears" if any number in the
reply matches it, so a reply that shows its working can pass on an intermediate
value; this is lenient towards answers given without a tool.
"""
import argparse
import csv
import datetime
import json
import re
import sys
from decimal import Decimal, InvalidOperation

# ── Log parsing ───────────────────────────────────────────────────────────────

# iPhone app log:  [2026-12-05T01:07:43Z] [INFO] ChatView.swift:731 final reply turn=1 chars=6: Paris.
# Android logcat:  12-05 03:43:35.123  1234  1256 I AgentLoop: final reply chars=6: Paris.
IOS_LINE = re.compile(r"^\[[^\]]+\] \[\w+\] \S+:\d+ (.*)$")
ANDROID_LINE = re.compile(r"^\d\d-\d\d \d\d:\d\d:\d\d\.\d+\s+\d+\s+\d+ \w (\w+)\s*: (.*)$")

START = re.compile(r"^send\(\) (?:router )?tier=(\w+)")          # one per question, both platforms
TOOL = re.compile(r"^(?:tool call iter=\d+ name=|Parsed → name=)(\w+)")
REPLY = re.compile(r"^final reply (?:turn=\d+ )?chars=\d+: (.*)$")
REPLY_CONT = re.compile(r"^final reply cont: (.*)$")          # Android splits long replies


def read_turns(path, start_line=0):
    """[{tier, tools, reply}] in the order the app handled the questions."""
    turns = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for n, raw in enumerate(f, 1):
            if n <= start_line:
                continue
            line = raw.rstrip("\n")
            m = IOS_LINE.match(line)
            if m:
                msg = m.group(1)
            else:
                m = ANDROID_LINE.match(line)
                if not m:
                    continue
                msg = m.group(2)
            if (s := START.match(msg)):
                turns.append({"tier": s.group(1).lower(), "tools": [], "reply": None})
            elif turns and (t := TOOL.match(msg)):
                turns[-1]["tools"].append(t.group(1))
            elif turns and (r := REPLY.match(msg)) and turns[-1]["reply"] is None:
                turns[-1]["reply"] = r.group(1).replace(" ⏎ ", "\n")
            elif turns and (r := REPLY_CONT.match(msg)) and turns[-1]["reply"] is not None:
                turns[-1]["reply"] += r.group(1).replace(" ⏎ ", "\n")
    return turns


# ── Checking a reply ──────────────────────────────────────────────────────────

NUMBER = re.compile(r"-?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?(?:[eE][+-]?\d+)?")


def numbers_in(text):
    out = []
    for tok in NUMBER.findall(text.replace("−", "-")):
        try:
            out.append(Decimal(tok.replace(",", "")))
        except InvalidOperation:
            pass
    return out


def matches(want, found, tol):
    w = Decimal(str(want))
    for x in found:
        if tol == 0:
            if x == w:
                return True
        elif abs(x - w) <= abs(w) * Decimal(str(tol)) or abs(x - w) <= Decimal("1e-9"):
            return True
    return False


def check(case, turn):
    """(passed, why) for one prompt."""
    if turn is None:
        return False, "no turn in the log"
    reply = turn["reply"]
    if reply is None:
        return False, f"no reply logged (tier={turn['tier']})"
    problems = []
    if "tools" in case:
        want = case["tools"]
        if not want and turn["tools"]:
            problems.append(f"called {turn['tools']} but should answer without a tool")
        elif want and not set(want) & set(turn["tools"]):
            problems.append(f"expected one of {want}, called {turn['tools'] or 'no tool'}")
    found = numbers_in(reply)
    tol = case.get("tol", 0)
    for n in case.get("numbers", []):
        if not matches(n, found, tol):
            problems.append(f"missing {n}")
    if case.get("any_numbers") and not any(matches(n, found, tol) for n in case["any_numbers"]):
        problems.append(f"none of {case['any_numbers']}")
    if "text" in case and not re.search(case["text"], reply, re.IGNORECASE):
        problems.append(f"text /{case['text']}/ not found")
    return not problems, "; ".join(problems)


# ── Main ──────────────────────────────────────────────────────────────────────

def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("set")
    ap.add_argument("log")
    ap.add_argument("--start-line", type=int, default=0)
    ap.add_argument("--label", default="", help='e.g. "iPhone 15 Pro, E2B, bench=tools"')
    ap.add_argument("--results", help="CSV file to append a summary row to")
    a = ap.parse_args(argv)

    cases = [json.loads(l) for l in open(a.set, encoding="utf-8") if l.strip()]
    turns = read_turns(a.log, a.start_line)
    if len(turns) != len(cases):
        print(f"note: {len(cases)} prompts in the set, {len(turns)} questions in the log "
              f"(matched in order; extra or missing turns shift the matching)", file=sys.stderr)

    passed = used_tool = local = 0
    for i, case in enumerate(cases):
        turn = turns[i] if i < len(turns) else None
        ok, why = check(case, turn)
        passed += ok
        if turn:
            used_tool += bool(turn["tools"])
            local += turn["tier"] == "local"
        tools = ",".join(turn["tools"]) if turn and turn["tools"] else "-"
        reply = (turn or {}).get("reply") or ""
        print(f"{'PASS' if ok else 'FAIL'}  {case['id']:5} tools={tools:20} {why or reply[:70]!s}")

    total = len(cases)
    print(f"\n{passed}/{total} passed ({100 * passed / total:.0f}%); "
          f"a tool was called on {used_tool}; {local} answered on the device")
    if a.results:
        new = not _exists(a.results)
        with open(a.results, "a", newline="") as f:
            w = csv.writer(f)
            if new:
                w.writerow(["date", "set", "label", "passed", "total", "used_tool", "local"])
            w.writerow([datetime.date.today().isoformat(), a.set.rsplit("/", 1)[-1], a.label,
                        passed, total, used_tool, local])
    return 0 if passed == total else 1


def _exists(path):
    try:
        open(path).close()
        return True
    except OSError:
        return False


if __name__ == "__main__":
    sys.exit(main())
