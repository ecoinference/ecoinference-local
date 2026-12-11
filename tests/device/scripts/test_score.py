"""Tests for score.py:  python3 -m unittest tests/device/scripts/test_score.py"""
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(__file__))
import score  # noqa: E402

IOS_LOG = """\
[2026-12-10T10:00:00Z] [INFO] ChatView.swift:515 send() turn=1 text=What is the capital of France? hasImage=false
[2026-12-10T10:00:00Z] [INFO] ChatView.swift:525 send() router tier=local reason=Benchmark run (tools) — kept on the device.
[2026-12-10T10:00:05Z] [INFO] ChatView.swift:768 final reply turn=1 chars=6: Paris.
[2026-12-10T10:00:10Z] [INFO] ChatView.swift:525 send() router tier=local reason=x
[2026-12-10T10:00:11Z] [INFO] ChatView.swift:660 tool call iter=0 name=run_python args=[...] for prompt=Use Python
[2026-12-10T10:00:15Z] [INFO] ChatView.swift:768 final reply turn=2 chars=40: 20! is 2,432,902,008,176,640,000. ⏎ Done.
[2026-12-10T10:00:20Z] [INFO] ChatView.swift:525 send() router tier=cloud reason=y
"""

ANDROID_LOG = """\
12-10 10:00:00.100  1234  1234 I Router  : send() tier=LOCAL reason=Benchmark run (notools) — kept on the device. text=What
12-10 10:00:00.200  1234  1234 I AgentLoop: bench mode=notools
12-10 10:00:04.000  1234  1234 I AgentLoop: final reply chars=30: The mean is 5.6 and the median is 7.
12-10 10:00:05.100  1234  1234 I Router  : send() tier=LOCAL reason=z text=Fit
12-10 10:00:05.500  1234  1234 D AgentLoop: Parsed → name=fit_curve  args={}
12-10 10:00:09.000  1234  1234 I AgentLoop: final reply chars=30: y = 2.04x − 0.05
12-10 10:00:09.000  1234  1234 I AgentLoop: final reply cont:  (R² 0.998)
"""


def write(text):
    f = tempfile.NamedTemporaryFile("w", delete=False, suffix=".log", encoding="utf-8")
    f.write(text)
    f.close()
    return f.name


class ScoreTests(unittest.TestCase):
    def test_reads_ios_turns(self):
        turns = score.read_turns(write(IOS_LOG))
        self.assertEqual(len(turns), 3)
        self.assertEqual(turns[0], {"tier": "local", "tools": [], "reply": "Paris."})
        self.assertEqual(turns[1]["tools"], ["run_python"])
        self.assertIn("\n", turns[1]["reply"])
        self.assertEqual(turns[2], {"tier": "cloud", "tools": [], "reply": None})

    def test_start_line_skips_earlier_turns(self):
        self.assertEqual(len(score.read_turns(write(IOS_LOG), start_line=3)), 2)

    def test_reads_android_turns(self):
        turns = score.read_turns(write(ANDROID_LOG))
        self.assertEqual([t["tier"] for t in turns], ["local", "local"])
        self.assertEqual(turns[1]["tools"], ["fit_curve"])
        self.assertEqual(turns[0]["reply"], "The mean is 5.6 and the median is 7.")
        self.assertEqual(turns[1]["reply"], "y = 2.04x − 0.05 (R² 0.998)")

    def test_numbers_with_thousands_and_unicode_minus(self):
        self.assertEqual(score.numbers_in("2,432,902,008,176,640,000 and −204, then 3, 7"),
                         [score.Decimal("2432902008176640000"), score.Decimal("-204"),
                          score.Decimal("3"), score.Decimal("7")])

    def test_exact_and_tolerant_matching(self):
        found = score.numbers_in("about 386.7 a month, total 14104692")
        self.assertTrue(score.matches(14104692, found, 0))
        self.assertFalse(score.matches(14104693, found, 0))
        self.assertTrue(score.matches(386.66, found, 0.002))
        self.assertFalse(score.matches(390, found, 0.002))

    def test_check_tools_numbers_and_text(self):
        turn = {"tier": "local", "tools": ["run_python"], "reply": "x = 2 or x = 3"}
        self.assertEqual(score.check({"tools": ["run_python"], "numbers": [2, 3]}, turn), (True, ""))
        ok, why = score.check({"tools": []}, turn)
        self.assertFalse(ok)
        self.assertIn("without a tool", why)
        ok, why = score.check({"text": "Paris"}, turn)
        self.assertFalse(ok)
        ok, why = score.check({"numbers": [5]}, None)
        self.assertEqual((ok, why), (False, "no turn in the log"))

    def test_any_numbers(self):
        turn = {"tier": "local", "tools": [], "reply": "mean 18, std 13.49"}
        self.assertTrue(score.check({"numbers": [18], "any_numbers": [12.3153, 13.4907], "tol": 0.002}, turn)[0])


if __name__ == "__main__":
    unittest.main()
