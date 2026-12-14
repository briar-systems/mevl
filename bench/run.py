#!/usr/bin/env python3
# time each benchmark here under mevl and under whichever of lua and luajit
# are installed. the best of three runs, in seconds
#
#     mach build . -p release
#     bench/run.py out/linux-x86_64/release/bin/mevl
import os
import shutil
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))


def best(cmd, runs=3):
    times = []
    for _ in range(runs):
        start = time.perf_counter()
        done = subprocess.run(cmd, capture_output=True)
        times.append(time.perf_counter() - start)
        if done.returncode != 0:
            return None
    return min(times)


def main():
    if len(sys.argv) < 2:
        sys.exit("usage: bench/run.py <mevl> [name ...]")
    mevl = sys.argv[1]
    names = sys.argv[2:] or sorted(f[:-5] for f in os.listdir(HERE) if f.endswith(".mevl"))
    runners = [("mevl", [mevl, "run"], ".mevl")]
    if shutil.which("lua"):
        runners.append(("lua", ["lua"], ".lua"))
    if shutil.which("luajit"):
        runners.append(("luajit -joff", ["luajit", "-joff"], ".lua"))
        runners.append(("luajit", ["luajit"], ".lua"))
    print("".join(f"{h:>14}" for h in ["", *[r[0] for r in runners]]))
    for name in names:
        row = f"{name:>14}"
        for _, cmd, ext in runners:
            took = best([*cmd, os.path.join(HERE, name + ext)])
            row += f"{took:>14.3f}" if took is not None else f"{'failed':>14}"
        print(row)


main()
