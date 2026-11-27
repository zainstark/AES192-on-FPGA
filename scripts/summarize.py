#!/usr/bin/env python3
"""Collect simulation / Yosys (/ optional OpenSTA) results into summary.md + metrics.csv."""
import argparse, csv, glob, json, os, re


def rd(path):
    try:
        with open(path) as f:
            return f.read()
    except OSError:
        return ""


def num(rx, text):
    m = re.search(rx, text, re.M)
    try:
        return float(m.group(1)) if m else None
    except ValueError:
        return None


def fmt(x, spec=".3f", unit=""):
    return "n/a" if x is None else format(x, spec) + unit


def is_flop(cell):
    return re.match(r"[es]?dff?", cell.split("__")[-1], re.I) is not None


def load_json(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


# ---------------- Yosys ----------------
def yosys_metrics(syn, top):
    j = load_json(os.path.join(syn, "stat_mapped.json"))
    m = {}
    for k, v in j.get("modules", {}).items():
        if k.lstrip("\\") == top:
            m = v
    if not m:
        m = j.get("design", {})
    types = m.get("num_cells_by_type") or m.get("cells_by_type") or {}
    area = m.get("area")
    if area is None:
        area = num(r"Chip area for (?:top )?module '\\?\S+':\s+([\d.]+)",
                   rd(os.path.join(syn, "stat_mapped.txt")))
    flops = sum(v for k, v in types.items()
                if is_flop(k) and isinstance(v, (int, float)))
    return {"cells": m.get("num_cells"), "flops": flops, "area": area}


def abc_delay_ns(syn):
    """Last 'Delay = X ps' line printed by ABC in the flat Yosys log."""
    t = rd(os.path.join(syn, "yosys_flat.log"))
    ms = re.findall(r"Delay\s*=\s*([\d.]+)\s*ps", t)
    return float(ms[-1]) / 1000.0 if ms else None


def hier_rows(syn):
    j = load_json(os.path.join(syn, "stat_hier.json"))
    rows = [(k.lstrip("\\"), v.get("area"), v.get("num_cells"))
            for k, v in j.get("modules", {}).items()]
    rows.sort(key=lambda r: r[1] or 0, reverse=True)
    return rows, j.get("design", {}).get("area")


# ---------------- OpenSTA (optional) ----------------
def sta_metrics(syn):
    t = rd(os.path.join(syn, "sta.rpt"))
    r = {
        "wns": num(r"^wns\s+max\s+(-?[\d.eE+-]+)", t),
        "tns": num(r"^tns\s+max\s+(-?[\d.eE+-]+)", t),
        "slack": num(r"^worst slack max\s+(-?[\d.eE+-]+)", t),
        "hold_slack": num(r"^worst slack min\s+(-?[\d.eE+-]+)", t),
        "min_period": num(r"period_min\s*=\s*([\d.eE+-]+)", t),
        "sta_area": num(r"^Design area\s+([\d.eE+-]+)", t),
    }
    for g in ("Sequential", "Combinational", "Clock", "Total"):
        m = re.search(r"^%s\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)" % g, t, re.M)
        if m:
            try:
                r["pwr_" + g.lower()] = float(m.group(4))
                if g == "Total":
                    r["pwr_internal"], r["pwr_switching"], r["pwr_leakage"] = \
                        (float(x) for x in m.groups()[:3])
            except ValueError:
                pass
    r["power_w"] = r.get("pwr_total")
    return r


# ---------------- Combine ----------------
def collect(syn, period, top, a):
    y, s = yosys_metrics(syn, top), sta_metrics(syn)

    tmin, source = None, "n/a"
    if s["min_period"] is not None:
        tmin, source = s["min_period"], "OpenSTA (min period)"
    elif s["slack"] is not None:
        tmin, source = period - s["slack"], "OpenSTA (period - slack)"
    else:
        abc_t = abc_delay_ns(syn)
        if abc_t is not None:
            tmin = abc_t + a.flop_overhead
            source = "yosys/abc (approx, combinational%s)" % (
                " + %.2f ns flop overhead" % a.flop_overhead if a.flop_overhead else "")

    d = {"period_target_ns": period, **y, **s}
    d["abc_delay_ns"] = abc_delay_ns(syn)
    d["timing_source"] = source
    d["tmin_ns"] = tmin

    area = y["area"] or s["sta_area"]
    d["area_um2"] = area
    if area:
        d["gate_equiv"] = area / a.nand2_area
    if tmin and tmin > 0:
        d["fmax_mhz"] = 1000.0 / tmin
        d["latency_ns"] = a.latency_cycles * tmin
        d["throughput_mbps"] = 128 * d["fmax_mhz"] / a.cycles_per_block
        if area:
            d["mbps_per_kum2"] = d["throughput_mbps"] / (area / 1000.0)
    if s.get("power_w") is not None:
        d["energy_nj_per_block"] = s["power_w"] * a.cycles_per_block * period
        d["pj_per_bit"] = d["energy_nj_per_block"] * 1000 / 128
    return d


def sim_results(sim_dir):
    res, key_cycles = [], None
    for p in sorted(glob.glob(os.path.join(sim_dir, "*.log"))):
        t = rd(p)
        res += [(m.group(1), m.group(2))
                for m in re.finditer(r"^(tb_\w+): (PASS|FAIL)", t, re.M)]
        m = re.search(r"key schedule finished (\d+) cycles", t)
        if m:
            key_cycles = int(m.group(1))
    return res, key_cycles


# ---------------- Sweep ----------------
SWEEP_COLS = ["period_target_ns", "abc_delay_ns", "tmin_ns", "fmax_mhz", "slack",
              "area_um2", "gate_equiv", "cells", "flops", "power_w",
              "throughput_mbps", "mbps_per_kum2", "energy_nj_per_block"]


def sweep(a):
    rows = []
    for d in glob.glob(os.path.join(a.sweep, "T*")):
        try:
            p = float(os.path.basename(d)[1:])
        except ValueError:
            continue
        rows.append(collect(d, p, a.top, a))
    rows.sort(key=lambda r: r["period_target_ns"], reverse=True)
    with open(a.out_csv, "w", newline="") as f:
        w = csv.DictWriter(f, SWEEP_COLS, extrasaction="ignore", restval="")
        w.writeheader()
        w.writerows(rows)
    with open(a.out_md, "w") as f:
        f.write("# Clock-period sweep\n\n| " + " | ".join(SWEEP_COLS) + " |\n")
        f.write("|" + "---|" * len(SWEEP_COLS) + "\n")
        for r in rows:
            f.write("| " + " | ".join(fmt(r.get(c), ".4g") for c in SWEEP_COLS) + " |\n")
    print("wrote", a.out_csv, a.out_md)


# ---------------- Main ----------------
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--top", default="aes192_core")
    ap.add_argument("--period", type=float, default=3.0)
    ap.add_argument("--syn-dir", default="reports/synth")
    ap.add_argument("--sim-dir", default="reports/sim")
    ap.add_argument("--lib", default="")
    ap.add_argument("--out-md", default="reports/summary.md")
    ap.add_argument("--out-csv", default="reports/metrics.csv")
    ap.add_argument("--sweep", default="")
    # Architecture constants (from aes.v FSM): 1 load edge + 12 round edges
    ap.add_argument("--cycles-per-block", type=int, default=13)
    ap.add_argument("--latency-cycles", type=int, default=12)
    ap.add_argument("--nand2-area", type=float, default=0.798)
    # Optional margin added to the ABC delay (clk-to-q + setup); 0 = report raw ABC number
    ap.add_argument("--flop-overhead", type=float, default=0.0)
    a = ap.parse_args()
    if a.sweep:
        return sweep(a)

    d = collect(a.syn_dir, a.period, a.top, a)
    sims, key_cycles = sim_results(a.sim_dir)
    rows, hier_total = hier_rows(a.syn_dir)

    with open(a.out_csv, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(d.keys())
        w.writerow(["" if v is None else v for v in d.values()])

    L = []
    L.append(f"# AES-192 core evaluation: `{a.top}`\n")
    L.append(f"- Liberty: `{a.lib}`\n- Target period: {a.period} ns\n")

    L.append("## Functional verification\n")
    L.append("| testbench | result |\n|---|---|")
    L += [f"| {n} | {r} |" for n, r in sims] or ["| (no logs) | n/a |"]
    L.append(f"\nKey schedule length (measured by tb): {fmt(key_cycles, '.0f', ' cycles')}\n")

    L.append("## Area\n")
    L.append(f"- Total cell area: {fmt(d['area_um2'], '.1f', ' um^2')}")
    L.append(f"- Gate equivalents (NAND2 = {a.nand2_area} um^2): {fmt(d.get('gate_equiv'), '.0f', ' GE')}")
    L.append(f"- Cells: {fmt(d['cells'], '.0f')}  (sequential: {fmt(d['flops'], '.0f')})\n")
    if rows:
        L.append("### Per-module (hierarchical run)\n")
        L.append("| module | reported area (um^2) | cells |\n|---|---|---|")
        L += [f"| {n} | {fmt(ar, '.1f')} | {fmt(c, '.0f')} |" for n, ar, c in rows]
        L.append(f"\nHierarchy total: {fmt(hier_total, '.1f', ' um^2')} "
                 "(see stat_hier.txt for instance-weighted totals)\n")

    L.append("## Timing\n")
    L.append(f"- Source: {d['timing_source']}")
    L.append(f"- ABC critical-path delay (combinational, no flop overhead): {fmt(d.get('abc_delay_ns'), '.3f', ' ns')}")
    L.append(f"- Min clock period: {fmt(d['tmin_ns'], '.3f', ' ns')}  ->  Fmax {fmt(d.get('fmax_mhz'), '.1f', ' MHz')}")
    L.append(f"- Worst setup slack @ {a.period} ns: {fmt(d['slack'], '.3f', ' ns')}  "
             f"(WNS {fmt(d['wns'], '.3f')}, TNS {fmt(d['tns'], '.3f')})")
    L.append(f"- Worst hold slack: {fmt(d['hold_slack'], '.3f', ' ns')}\n")

    L.append("## Power (default switching activity, @ target period)\n")
    for k, lbl in (("pwr_total", "Total"), ("pwr_internal", "Internal"),
                   ("pwr_switching", "Switching"), ("pwr_leakage", "Leakage"),
                   ("pwr_sequential", "Sequential"), ("pwr_combinational", "Combinational"),
                   ("pwr_clock", "Clock")):
        v = d.get(k)
        L.append(f"- {lbl}: {fmt(v * 1e3 if v is not None else None, '.4f', ' mW')}")

    L.append("\n## Derived performance\n")
    L.append(f"- Latency: {a.latency_cycles} cycles = {fmt(d.get('latency_ns'), '.1f', ' ns')}")
    L.append(f"- Block interval: {a.cycles_per_block} cycles/block (no overlap, FSM returns to IDLE)")
    L.append(f"- Throughput: {fmt(d.get('throughput_mbps'), '.1f', ' Mbit/s')}")
    L.append(f"- Area efficiency: {fmt(d.get('mbps_per_kum2'), '.1f', ' Mbit/s per 1000 um^2')}")
    L.append(f"- Energy: {fmt(d.get('energy_nj_per_block'), '.3f', ' nJ/block')} "
             f"({fmt(d.get('pj_per_bit'), '.2f', ' pJ/bit')})\n")

    L.append("## Architecture notes\n")
    L.append("- Iterative, one round per clock; 128-bit datapath, 12 rounds (AES-192).\n"
             "- Encrypt and decrypt datapaths are both instantiated (no sharing).\n"
             "- 36 S-box LUTs: 16 forward (encrypt) + 16 inverse (decrypt) + 4 forward (key schedule).\n"
             "- Key schedule is sequential (1 word/cycle, 46 cycles) and stores 52 x 32-bit words in flops "
             "with a 13:1 round-key read mux.\n"
             "- Raw reports: stat_generic.txt, ltp_generic.txt, stat_mapped.txt, stat_hier.txt"
             + (", sta.rpt." if os.path.exists(os.path.join(a.syn_dir, "sta.rpt")) else "."))

    with open(a.out_md, "w") as f:
        f.write("\n".join(L) + "\n")
    print("\n".join(L))


if __name__ == "__main__":
    main()