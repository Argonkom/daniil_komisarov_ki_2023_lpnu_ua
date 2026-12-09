# Лабораторна робота №3 — SPI на ПЛІС (VHDL)

**Виконав:** Комісаров Д.О., група КІ-404
**Варіант:** №9 — протокол SPI, мова VHDL

Модулі послідовного синхронного інтерфейсу SPI:

| Файл | Призначення |
|------|-------------|
| `src/spi_master.vhd` | передавач (Tx), SPI Master: FSM IDLE → SETUP → TRANSFER → HOLD → DONE, дільник частоти SCK, повний дуплекс |
| `src/spi_slave.vhd` | приймач (Rx), SPI Slave: синхронізатори входів, детектор фронтів SCK, MISO у третьому стані при SS_n = 1 |
| `tb/tb_spi.vhd` | самоперевірний тестбенч: 4 режими CPOL/CPHA × 8 слів, обмін в обох напрямках |
| `scripts/run_sim.sh` | симуляція в GHDL, формування `build/tb_spi.vcd` |
| `scripts/run_synth.sh` | синтез GHDL → Yosys → nextpnr для Lattice iCE40-HX8K, ресурси та Fmax |
| `scripts/plot_waves.py` | осцилограми ключових сигналів з VCD |
| `docs/img/` | діаграми станів та осцилограми |

Параметри: f_clk = 50 МГц, CLK_DIV = 5 → f_SCK = 5 МГц, 8 біт, MSB first, режими 0–3.

## Запуск

```bash
cd lab3
bash scripts/run_sim.sh            # очікується: TEST PASSED: all 32 transfers correct, 0 errors
gtkwave build/tb_spi.vcd           # перегляд осцилограм
python3 scripts/plot_waves.py      # PNG-осцилограми в docs/img
bash scripts/run_synth.sh          # синтез та часовий аналіз (iCE40-HX8K)
```

Потрібні інструменти: GHDL (VHDL-2008), Yosys, nextpnr-ice40 (або `pip install yowasp-yosys yowasp-nextpnr-ice40`), Python 3 з matplotlib.

## Результати

- Симуляція: 32 обміни (4 режими × 8 слів), 0 помилок.
- Синтез на iCE40-HX8K: master — 69 логічних комірок, slave — 48 (< 1 % кристала); Fmax значно перевищує 50 МГц
  (точне значення залежить від версії nextpnr, див. звіт).

## Осцилограми

![Кадр SPI, режим 0](docs/img/wave_mode0_frame.png)
![Послідовність обмінів, режим 0](docs/img/wave_mode0_all.png)
![Чотири режими SPI](docs/img/wave_modes.png)

## Діаграми станів

![FSM master](docs/img/fsm_master.png)
![Логіка slave](docs/img/fsm_slave.png)
