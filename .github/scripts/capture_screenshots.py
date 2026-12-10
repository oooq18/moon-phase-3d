#!/usr/bin/env python3
"""Boot simulators, launch 观月 on each page, and save screenshots."""

from __future__ import annotations

import argparse
import glob
import json
import os
import shutil
import subprocess
import sys
import time

BUNDLE_ID = "com.oooq18.MoonPhase"

# A Mid-Autumn full moon makes the demo plates readable and exercises the
# festival line. The second date is the following full moon for the dual page.
FULL_MOON = "2026-09-25"
SECOND_MOON = "2026-10-26"

CAPTURES = (
    ("observe", {"MOON_START_PAGE": "observe", "MOON_START_DATE": FULL_MOON}, 9),
    ("dates", {"MOON_START_PAGE": "dates", "MOON_START_DATE": FULL_MOON}, 9),
    (
        "dates-picker",
        {
            "MOON_START_PAGE": "dates",
            "MOON_START_DATE": FULL_MOON,
            "MOON_DATE_SHEET": "1",
        },
        6,
    ),
    ("share", {"MOON_START_PAGE": "share", "MOON_START_DATE": FULL_MOON}, 20),
    (
        "dates-dual",
        {
            "MOON_START_PAGE": "dates",
            "MOON_START_MODE": "dual",
            "MOON_START_DATE": FULL_MOON,
            "MOON_SECOND_DATE": SECOND_MOON,
        },
        10,
    ),
    (
        "share-dual",
        {
            "MOON_START_PAGE": "share",
            "MOON_START_MODE": "dual",
            "MOON_START_DATE": FULL_MOON,
            "MOON_SECOND_DATE": SECOND_MOON,
        },
        26,
    ),
)


def simctl(*args: str, check: bool = True, env: dict | None = None,
           timeout: int = 120) -> subprocess.CompletedProcess:
    command = ["xcrun", "simctl", *args]
    print("+", " ".join(command), flush=True)
    try:
        result = subprocess.run(command, text=True, capture_output=True, env=env,
                                timeout=timeout)
    except subprocess.TimeoutExpired:
        print("SIMCTL TIMEOUT:", " ".join(command), flush=True)
        if check:
            raise SystemExit(f"simctl timed out: {' '.join(command)}")
        return subprocess.CompletedProcess(command, 124, "", "timeout")
    if result.stdout.strip():
        print(result.stdout.strip(), flush=True)
    if result.returncode != 0:
        if result.stderr.strip():
            print(result.stderr.strip(), file=sys.stderr, flush=True)
        if check:
            raise SystemExit(f"simctl failed ({result.returncode}): {' '.join(command)}")
    return result


def simctl_json(*args: str) -> dict:
    output = subprocess.check_output(["xcrun", "simctl", "list", "-j", *args], text=True)
    return json.loads(output)


def newest_ios_runtime() -> str:
    runtimes = simctl_json("runtimes")["runtimes"]
    available = [
        item
        for item in runtimes
        if item.get("platform") == "iOS" and item.get("isAvailable", False)
    ]
    if not available:
        raise SystemExit("no available iOS simulator runtime")
    available.sort(
        key=lambda item: tuple(int(part) for part in item["version"].split(".")),
        reverse=True,
    )
    print(f"runtime: {available[0]['name']}", flush=True)
    return available[0]["identifier"]


def pick_device_type(preferred: list[str], fallback_prefix: str, exclude: tuple[str, ...]) -> str:
    device_types = simctl_json("devicetypes")["devicetypes"]
    by_name = {item["name"]: item["identifier"] for item in device_types}
    for name in preferred:
        if name in by_name:
            print(f"device type: {name}", flush=True)
            return by_name[name]
    candidates = [
        item
        for item in device_types
        if item["name"].startswith(fallback_prefix)
        and not any(word in item["name"] for word in exclude)
    ]
    if not candidates:
        raise SystemExit(f"no {fallback_prefix} simulator device type")
    print(f"device type fallback: {candidates[0]['name']}", flush=True)
    return candidates[0]["identifier"]


def create_device(name: str, device_type: str, runtime: str) -> str:
    result = simctl("create", name, device_type, runtime)
    return result.stdout.strip().splitlines()[-1].strip()


def boot(udid: str) -> None:
    simctl("boot", udid, check=False)
    simctl("bootstatus", udid, "-b", timeout=300)


def terminate(udid: str) -> None:
    # simctl terminate can hang for minutes on fresh iOS 26 simulators.
    simctl("terminate", udid, BUNDLE_ID, check=False, timeout=15)



def set_reduce_transparency(udid: str, enabled: bool) -> None:
    """Toggle the simulator's Reduce Transparency accessibility setting."""
    value = "YES" if enabled else "NO"
    simctl(
        "spawn", udid, "defaults", "write", "com.apple.Accessibility",
        "ReduceTransparencyEnabled", "-bool", value, check=False,
    )
    simctl(
        "spawn", udid, "notifyutil", "-p",
        "com.apple.accessibility.reduceTransparencyStatusDidChange", check=False,
    )

def collect_poster(udid: str, label: str, out_dir: str, suffix: str) -> None:
    container = simctl("get_app_container", udid, BUNDLE_ID, "data").stdout.strip()
    files = sorted(
        glob.glob(os.path.join(container, "tmp", "moon-*.png")),
        key=os.path.getmtime,
    )
    if not files:
        print(f"no poster found for {label}-{suffix}", flush=True)
        return
    destination = os.path.join(out_dir, f"{label}-poster-{suffix}.png")
    shutil.copyfile(files[-1], destination)
    print(f"saved {destination} ({os.path.getsize(destination) // 1024} KB)", flush=True)


def capture(udid: str, label: str, app: str, out_dir: str, captures, only=None) -> None:
    only = only or set()
    boot(udid)
    time.sleep(10)
    simctl("install", udid, app, timeout=240)
    simctl("status_bar", udid, "override",
           "--time", "9:41",
           "--dataNetwork", "wifi",
           "--wifiMode", "active",
           "--wifiBars", "3",
           "--cellularMode", "active",
           "--cellularBars", "4",
           "--batteryState", "charged",
           "--batteryLevel", "100",
           check=False)
    simctl("ui", udid, "appearance", "dark", check=False)

    # The first launch loads the star catalogue and compiles Metal shaders.
    # On CI iPads that can take tens of seconds, so warm up before capturing.
    warmup = os.environ.copy()
    warmup["SIMCTL_CHILD_MOON_START_PAGE"] = "observe"
    simctl("launch", "--terminate-running-process", udid, BUNDLE_ID, env=warmup, check=False)
    time.sleep(20)
    print("warmup done", flush=True)
    terminate(udid)

    for name, variables, wait in captures:
        terminate(udid)
        environment = os.environ.copy()
        for key, value in variables.items():
            environment["SIMCTL_CHILD_" + key] = value
        simctl("launch", "--terminate-running-process", udid, BUNDLE_ID, env=environment, check=False)
        time.sleep(wait)
        path = os.path.join(out_dir, f"{label}-{name}.png")
        simctl("io", udid, "screenshot", path)
        print(f"saved {path}", flush=True)
        if name.startswith("share"):
            collect_poster(udid, label, out_dir, "dual" if "dual" in name else "single")

    # The real system switch: set it through simctl, relaunch, and let the
    # app's @Environment(\.accessibilityReduceTransparency) drive the fallback.
    if label == "iphone" and not only:
        set_reduce_transparency(udid, True)
        terminate(udid)
        environment = os.environ.copy()
        environment["SIMCTL_CHILD_MOON_START_PAGE"] = "dates"
        environment["SIMCTL_CHILD_MOON_START_DATE"] = FULL_MOON
        simctl("launch", "--terminate-running-process", udid, BUNDLE_ID, env=environment, check=False)
        time.sleep(9)
        path = os.path.join(out_dir, "iphone-dates-reduce-system.png")
        simctl("io", udid, "screenshot", path)
        print(f"saved {path}", flush=True)
        set_reduce_transparency(udid, False)

    # One extra phone capture with the DEBUG launch switch on.
    # This proves the custom cards and the native tab bar both fall back to
    # solid surfaces instead of keeping a fake glass look.
    if label == "iphone" and (not captures or any(item[0] == "dates" for item in captures)):
        # The dates card is the place where the glass fallback is visible.
        # This uses the app's DEBUG launch hook, which drives the exact same
        # solid-surface branch as the system Reduce Transparency setting.
        terminate(udid)
        environment = os.environ.copy()
        environment["SIMCTL_CHILD_MOON_START_PAGE"] = "dates"
        environment["SIMCTL_CHILD_MOON_START_DATE"] = FULL_MOON
        environment["SIMCTL_CHILD_MOON_REDUCE_TRANSPARENCY"] = "1"
        simctl("launch", "--terminate-running-process", udid, BUNDLE_ID, env=environment, check=False)
        time.sleep(9)
        path = os.path.join(out_dir, "iphone-dates-reduce-transparency.png")
        simctl("io", udid, "screenshot", path)
        print(f"saved {path}", flush=True)

    terminate(udid)
    simctl("shutdown", udid, check=False, timeout=30)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--app", required=True)
    parser.add_argument("--out", default="screenshots")
    parser.add_argument("--only", default="", help="comma separated capture names")
    args = parser.parse_args()
    only = set(part.strip() for part in args.only.split(",") if part.strip())

    if not os.path.isdir(args.app):
        raise SystemExit(f"app bundle not found: {args.app}")
    os.makedirs(args.out, exist_ok=True)

    runtime = newest_ios_runtime()
    devices = []

    phone_type = pick_device_type(
        ["iPhone 17 Pro", "iPhone 17", "iPhone 16 Pro"],
        "iPhone",
        ("SE", "Plus"),
    )
    ipad_type = pick_device_type(
        ["iPad Pro 13-inch (M4)", "iPad Pro 13-inch", "iPad Air 13-inch (M3)"],
        "iPad",
        ("mini",),
    )

    try:
        phone = create_device("MoonPhase iPhone", phone_type, runtime)
        devices.append(phone)
        phone_captures = [item for item in CAPTURES if not only or item[0] in only]
        if phone_captures:
            capture(phone, "iphone", args.app, args.out, phone_captures, only=only)

        if not only:
            ipad = create_device("MoonPhase iPad", ipad_type, runtime)
            devices.append(ipad)
            capture(ipad, "ipad", args.app, args.out, CAPTURES[:2] + CAPTURES[3:4], only=only)
    finally:
        for udid in devices:
            simctl("delete", udid, check=False)


if __name__ == "__main__":
    main()
