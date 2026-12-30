#!/usr/bin/env python3
# =============================================================================
# gen_frame_hex.py  -  convert a raw RGBA frame into a Verilog $readmemh file
#
# Verification Phase 2 / Tier A (see .reports/benchmark_plan.md, section A1).
#
# The custom DMA is byte-agnostic: it moves raw bytes by HSIZE/STRIDE, 4 B/beat.
# For 32 bpp (1 px = 1 32-bit beat) each pixel maps to one hex word.
#
# Pipeline:
#   ffmpeg -i video.mp4 -vf scale=1920:1080 -pix_fmt rgba -frames:v 1 frame.raw
#   python tools/gen_frame_hex.py frame.raw frame.hex --lines K
#
# The TB (tb_axi_dmac_bench.v) reads only the REDUCED frame (K lines), so by
# default we emit only the first K*1920 pixels to keep frame.hex small. Use
# --lines 1080 for a full frame.
#
# Output: one 8-hex-digit little-endian word per line, suitable for $readmemh.
# =============================================================================

import sys
import argparse

WIDTH = 1920          # pixels per line (FullHD)
BPP   = 4             # bytes per pixel (RGBA / 32 bpp)


def main():
    ap = argparse.ArgumentParser(description="Raw RGBA frame -> $readmemh hex")
    ap.add_argument("raw",  help="input frame.raw (1920x1080 RGBA, from ffmpeg)")
    ap.add_argument("hex",  help="output frame.hex (one 32-bit word per line)")
    ap.add_argument("--width", type=int, default=WIDTH, help="pixels per line (default 1920)")
    ap.add_argument("--lines", type=int, default=0,
                    help="emit only first K lines (0 = all lines in the file)")
    args = ap.parse_args()

    with open(args.raw, "rb") as f:
        raw = f.read()

    bytes_per_line = args.width * BPP
    total_lines = len(raw) // bytes_per_line
    if len(raw) % bytes_per_line != 0:
        print(f"WARNING: file size {len(raw)} not a multiple of line size "
              f"{bytes_per_line}; trailing bytes ignored", file=sys.stderr)

    emit_lines = total_lines if args.lines <= 0 else min(args.lines, total_lines)
    nbytes = emit_lines * bytes_per_line

    if nbytes == 0:
        sys.exit("ERROR: nothing to emit (empty input or --lines 0 with empty file)")

    with open(args.hex, "w") as out:
        for i in range(0, nbytes, BPP):
            w = (raw[i]
                 | (raw[i + 1] << 8)
                 | (raw[i + 2] << 16)
                 | (raw[i + 3] << 24))
            out.write("%08x\n" % w)

    print(f"wrote {emit_lines} lines x {args.width} px = "
          f"{emit_lines * args.width} words -> {args.hex}")


if __name__ == "__main__":
    main()
