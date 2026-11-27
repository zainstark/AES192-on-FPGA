# AES-192 Iterative Core (Verilog)

A synthesizable AES-192 encrypt/decrypt core in Verilog, with self-checking testbenches and an open-source evaluation flow (Icarus Verilog, Yosys, optional OpenSTA) that generates area and timing reports.

## Architecture

- Iterative design: one round per clock cycle, 128-bit datapath, 12 rounds.
- Encrypt and decrypt datapaths are both instantiated, with no resource sharing.
- S-boxes are lookup tables (16 forward + 16 inverse in the datapath, 4 forward in the key schedule).
- Key schedule is sequential, generating one 32-bit word per cycle (47 cycles from `key_load` to `ready`). It stores all 52 words in flops and reads round keys through a mux.
- Latency is 12 round cycles. A new block can start every 13 cycles.

### Interface (`aes192_core`, in `src/aes.v`)

| port | dir | description |
|---|---|---|
| `clk`, `rst_n` | in | clock, active-low asynchronous reset |
| `key_load`, `key[191:0]` | in | pulse for 1 cycle to load a key and start expansion |
| `start`, `decrypt`, `din[127:0]` | in | pulse `start` for 1 cycle when `ready=1`; `decrypt` is sampled at `start` |
| `dout[127:0]`, `valid` | out | `valid` is a 1-cycle pulse when `dout` holds the result |
| `ready` | out | key schedule finished and core idle |

Usage: pulse `key_load`, wait for `ready`, then pulse `start` with `din` and `decrypt`, and wait for `valid`.

## Repository layout

```
src/       RTL (aes.v contains the top module aes192_core)
tb/        testbenches + aes_ref.vh (independent reference model)
scripts/   abc_timing.script, sta.tcl, summarize.py
lib/       Liberty file goes here (not committed, see below)
docs/      saved baseline results
sims/      generated (ignored)
reports/   generated (ignored)
```

## Requirements

- [Icarus Verilog](https://github.com/steveicarus/iverilog) (`-g2012`)
- [Yosys](https://github.com/YosysHQ/yosys)
- Python 3
- GNU Make
- Optional: Verilator (`make lint`), [OpenSTA](https://github.com/The-OpenROAD-Project/OpenSTA) (`make sta`)

## Setup

Download the Nangate 45nm Open Cell Library Liberty file into `lib/`. It is available from the OpenROAD-flow-scripts repository under `flow/platforms/nangate45/lib/`:

```bash
mkdir -p lib
# place NangateOpenCellLibrary_typical.lib in lib/
head -3 lib/NangateOpenCellLibrary_typical.lib   # should start with: library (...) {
```

Any other Liberty file works with `LIB=<path> NAND2_AREA=<um^2 of a NAND2>`. Time units must be ns.

## Usage

```bash
make test      # run all 10 testbenches (fails on any FAIL)
make synth     # Yosys: flat netlist + hierarchical area breakdown
make summary   # reports/summary.md and reports/metrics.csv
make all       # test + synth + summary
make sweep     # synthesis at several target clock periods
make sta       # optional, requires OpenSTA (timing and power)
make lint      # optional, requires Verilator
```

Useful overrides:

```bash
make all PERIOD=4.0 FLOP_OVERHEAD=0.4
make sweep PERIODS="6 5 4 3.5 3 2.5" FLOP_OVERHEAD=0.4
make all SRC_DIR=src_v2 REPORT_DIR=reports_v2     # evaluate a design variant
```

## Verification

Each module has a self-checking testbench. The S-box, ShiftRows and MixColumns models in `tb/aes_ref.vh` are written independently of the RTL tables. Tests include:

- exhaustive S-box and inverse S-box checks
- FIPS-197 known-answer vectors (AES-192 Appendix C.2)
- randomized comparison against the reference model
- encrypt/decrypt round trips
- key-schedule timing and reload behavior

## Baseline results

Nangate 45nm typical corner, target period 3.0 ns, Yosys + ABC. Full report in `docs/baseline_summary.md`.

| metric | value |
|---|---|
| Cell area | ~37.0k um^2 (~46.4k GE) |
| Cells / flops | 29,769 / 1,946 |
| ABC critical-path delay | 3.157 ns (combinational only) |
| Raw throughput at that delay | ~3.1 Gbit/s |
| Key setup | 47 cycles |
| Block interval | 13 cycles |

The key-expansion block is about half of the total area (it holds 52 x 32 key flops and the read muxes). The decryption-only logic (InvSubBytes + InvMixColumns) is roughly 20% of the design.

## Limitations

- Timing is an ABC pre-layout estimate: combinational path only, no wire load, no clock tree, no hold analysis. Treat it as a relative number for comparing variants, not as signoff. `FLOP_OVERHEAD` adds an assumed clk-to-q + setup margin.
- Power is not evaluated unless OpenSTA is installed, and even then it uses default switching activity.
- This is an educational/research design. S-boxes are plain lookup tables, so it makes no side-channel or fault-injection protections, is not constant-time in hardware terms, and has no modes of operation (ECB-level block primitive only). Do not use it to protect real data.

## License

See `LICENSE`.