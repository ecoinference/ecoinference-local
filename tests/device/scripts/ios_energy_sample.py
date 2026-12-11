"""Sample an iPhone's power telemetry over USB while a prompt set runs.

    python3 ios_energy_sample.py <udid> <out.csv> <seconds>

Needs libimobiledevice (`brew install libimobiledevice`). Writes one CSV row
whenever the values change (the phone refreshes them about every 20 s):

    time, SystemLoad (mW), AccumulatedSystemLoad, SystemLoadAccumulatorCount,
    AccumulatedSystemPowerIn, AccumulatedBatteryPower, IsCharging

Energy used by the phone = change in AccumulatedSystemLoad / 3600 -> mWh
(it adds the system load in mW once per second; SystemLoadAccumulatorCount
counts those seconds). Do NOT use AccumulatedSystemPowerIn or
AccumulatedSystemEnergyConsumed: they count power coming in from the cable,
including the battery recharging after the load.
"""
import plistlib
import subprocess
import sys
import time

udid, path, seconds = sys.argv[1], sys.argv[2], float(sys.argv[3])
t_end = time.time() + seconds
last = None
with open(path, "a") as out:
    while time.time() < t_end:
        t = time.time()
        try:
            raw = subprocess.run(["idevicediagnostics", "-u", udid, "ioregentry", "AppleSmartBattery"],
                                 capture_output=True, timeout=10).stdout
            d = plistlib.loads(raw[raw.index(b"<?xml"):])
            d = d.get("IORegistry", d)
            p = d.get("PowerTelemetryData", {})
            row = (p.get("SystemLoad"), p.get("AccumulatedSystemLoad"), p.get("SystemLoadAccumulatorCount"),
                   p.get("AccumulatedSystemPowerIn"), p.get("AccumulatedBatteryPower"), d.get("IsCharging"))
            if row != last:
                out.write(f"{t:.2f}," + ",".join(map(str, row)) + "\n")
                out.flush()
                last = row
        except Exception:
            pass
        time.sleep(0.5)
