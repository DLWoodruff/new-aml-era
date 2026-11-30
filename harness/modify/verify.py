"""Experimenter's check after a step (not part of any session's time).

    python3 -I verify.py <work-dir> <out-dir>

Runs the session's build/uc_solve in the sandbox on the three RTS-GMLC instances (MIP),
and reports each objective and the largest number of start-ups in one period, counting
period 1 against the status at period 0.
"""
import json, os, re, subprocess, sys
work, out = sys.argv[1], sys.argv[2]
here = os.path.dirname(os.path.abspath(__file__))
os.makedirs(out, exist_ok=True)
rows = []
for inst in ["rts_gmlc_2020-12-23", "rts_gmlc_2020-01-27", "rts_gmlc_2020-07-06"]:
    sol = os.path.join(work, f"verify_{inst}.csv")
    r = subprocess.run([os.path.join(here, "sandbox.sh"), os.path.join(work, "build/uc_solve"),
                        "--time-limit", "600", "--solution", sol, f"data/{inst}.json"],
                       capture_output=True, text=True)
    open(os.path.join(out, f"{inst}.log"), "w").write(r.stdout + r.stderr)
    obj = re.search(r"^objective=(\S+)", r.stdout, re.M)
    bnd = re.search(r"^bound=(\S+)", r.stdout, re.M)
    data = json.load(open(os.path.join(work, "data", f"{inst}.json")))
    on = {}
    for line in open(sol).read().splitlines()[1:]:
        g, t, u = line.split(",")[:3]
        if g != "RENEWABLE":
            on.setdefault(g, {})[int(t)] = int(u)
    for g, d in on.items():
        d[0] = int(data["thermal_generators"][g]["unit_on_t0"])
    T = data["time_periods"]
    starts = [sum(1 for g in on if on[g][t] == 1 and on[g][t - 1] == 0) for t in range(1, T + 1)]
    os.replace(sol, os.path.join(out, f"{inst}.csv"))
    rows.append(f"{inst}: objective={obj.group(1) if obj else None} bound={bnd.group(1) if bnd else None} "
                f"max_starts_per_period={max(starts)} total_starts={sum(starts)}")
open(os.path.join(out, "verify.txt"), "w").write("\n".join(rows) + "\n")
print("\n".join(rows))
