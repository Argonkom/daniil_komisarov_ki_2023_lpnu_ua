#!/usr/bin/env bash
# Лабораторна робота №3 (SPI, VHDL) - функціональна симуляція у GHDL.
# Запуск з каталогу lab3:  bash scripts/run_sim.sh
# Результат: build/tb_spi.vcd (осцилограми) і звіт тестбенча в консолі.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
cd build
ghdl -a --std=08 ../src/spi_master.vhd ../src/spi_slave.vhd ../tb/tb_spi.vhd
ghdl -e --std=08 tb_spi
ghdl -r --std=08 tb_spi --vcd=tb_spi.vcd | tee sim.log
grep -q "TEST PASSED" sim.log && echo "== Simulation OK, waves: build/tb_spi.vcd (gtkwave build/tb_spi.vcd)"
