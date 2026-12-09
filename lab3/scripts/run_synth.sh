#!/usr/bin/env bash
# Лабораторна робота №3 (SPI, VHDL) - синтез і часовий аналіз для Lattice iCE40-HX8K.
# Маршрут: GHDL (--synth, VHDL -> Verilog) -> Yosys (synth_ice40) -> nextpnr-ice40 (P&R, STA).
# Запуск з каталогу lab3:  bash scripts/run_synth.sh
# Потрібно: ghdl, yosys, nextpnr-ice40 (або yowasp-yosys / yowasp-nextpnr-ice40 з pip).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
cd build
YOSYS=$(command -v yosys || command -v yowasp-yosys)
NEXTPNR=$(command -v nextpnr-ice40 || command -v yowasp-nextpnr-ice40)
for top in spi_master spi_slave; do
  echo "===== $top ====="
  ghdl --synth --std=08 --out=verilog ../src/$top.vhd -e $top > $top.v
  "$YOSYS" -q -p "read_verilog $top.v; synth_ice40 -top $top -json ${top}_ice40.json; tee -o ${top}_stat.txt stat"
  "$NEXTPNR" --hx8k --package ct256 --json ${top}_ice40.json --freq 50 \
      --report ${top}_timing.json 2> ${top}_nextpnr.log || true
  grep -E "ICESTORM_LC|SB_IO|Max frequency" ${top}_nextpnr.log | tail -4
done
