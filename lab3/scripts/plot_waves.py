#!/usr/bin/env python3
"""Лабораторна робота №3 (SPI, VHDL): побудова осцилограм з VCD-файлу симуляції.
Запуск з каталогу lab3 після scripts/run_sim.sh:
    python3 scripts/plot_waves.py [build/tb_spi.vcd] [docs/img]
Створює PNG з ключовими сигналами (CLK, SS_n, SCK, MOSI, MISO, done, дані) для режиму 0
та порівняння чотирьох режимів SPI."""
import sys, os
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

VCD = sys.argv[1] if len(sys.argv) > 1 else "build/tb_spi.vcd"
OUT = sys.argv[2] if len(sys.argv) > 2 else "docs/img"
os.makedirs(OUT, exist_ok=True)


def parse_vcd(path):
    """Повертає {повна_назва: [(час_нс, значення), ...]}."""
    ids, scope, waves, t = {}, [], {}, 0
    with open(path) as f:
        for line in f:
            tok = line.split()
            if not tok:
                continue
            if tok[0] == "$scope":
                scope.append(tok[2])
            elif tok[0] == "$upscope":
                scope.pop()
            elif tok[0] == "$var":
                name = ".".join(scope + [tok[4].split("[")[0]])
                ids.setdefault(tok[3], []).append(name)
                waves[name] = []
            elif tok[0].startswith("#"):
                t = int(tok[0][1:]) / 1e6  # фс -> нс
            elif tok[0][0] in "01xzuUXZ-" and len(tok) == 1:
                for n in ids.get(tok[0][1:], []):
                    waves[n].append((t, tok[0][0]))
            elif tok[0][0] in "bB" and len(tok) == 2:
                for n in ids.get(tok[1], []):
                    waves[n].append((t, tok[0][1:]))
    return waves


def step(ax, y, w, t0, t1, bus=False):
    pts = [(t, v) for t, v in w if t <= t1]
    if not pts:
        return
    last = [p for p in pts if p[0] <= t0]
    seq = ([(t0, last[-1][1])] if last else []) + [p for p in pts if p[0] > t0] + [(t1, None)]
    for (ta, va), (tb, _) in zip(seq, seq[1:]):
        if bus:
            ax.fill_between([ta, tb], y - 0.3, y + 0.3, color="#dde8f7", ec="#2b5aa8", lw=0.8)
            try:
                txt = f"{int(va, 2):02X}"
            except ValueError:
                txt = va
            if tb - ta > (t1 - t0) / 40:
                ax.text((ta + tb) / 2, y, txt, ha="center", va="center", fontsize=7)
        else:
            lvl = {"1": 0.3, "0": -0.3}.get(va)
            if lvl is None:
                ax.plot([ta, tb], [y, y], color="#c0392b", lw=1.2)
            else:
                ax.plot([ta, tb], [y + lvl] * 2, color="#1b7a3a", lw=1.2)
    for (ta, va), (tb, vb) in zip(seq, seq[1:-1] if False else seq[1:]):
        pass


def plot(waves, sigs, t0, t1, title, fname):
    fig, ax = plt.subplots(figsize=(14, 0.55 * len(sigs) + 1.2), dpi=130)
    for k, (label, name, bus) in enumerate(sigs):
        y = len(sigs) - k
        w = waves[name]
        step(ax, y, w, t0, t1, bus)
        # вертикальні фронти
        if not bus:
            for t, v in w:
                if t0 < t < t1:
                    ax.plot([t, t], [y - 0.3, y + 0.3], color="#1b7a3a", lw=0.8)
        ax.text(t0 - (t1 - t0) * 0.01, y, label, ha="right", va="center", fontsize=9, family="monospace")
    ax.set_xlim(t0, t1); ax.set_ylim(0.4, len(sigs) + 0.6)
    ax.set_yticks([]); ax.set_xlabel("час, нс"); ax.set_title(title, fontsize=10)
    ax.grid(axis="x", alpha=0.3)
    fig.tight_layout(); fig.savefig(os.path.join(OUT, fname)); plt.close(fig)
    print("saved", os.path.join(OUT, fname))


if __name__ == "__main__":
    W = parse_vcd(VCD)
    m = "tb_spi.g_mode(0)"
    done = [t for t, v in W[f"{m}.m_done"] if v == "1"]
    ss = [t for t, v in W[f"{m}.ss_n"] if v == "0"]
    sig0 = [("clk", "tb_spi.clk", False), ("ss_n", f"{m}.ss_n", False), ("sck", f"{m}.sck", False),
            ("mosi", f"{m}.mosi", False), ("miso", f"{m}.miso", False), ("m_tx", f"{m}.m_tx", True),
            ("m_done", f"{m}.m_done", False), ("m_rx", f"{m}.m_rx", True),
            ("s_valid", f"{m}.s_valid", False), ("s_rx", f"{m}.s_rx", True)]
    plot(W, sig0, ss[0] - 100, done[0] + 150, "SPI, режим 0: один кадр", "wave_mode0_frame.png")
    plot(W, sig0[1:], 0, done[-1] + 200, "SPI, режим 0: послідовність обмінів", "wave_mode0_all.png")
    sigs = []
    for k in range(4):
        g = f"tb_spi.g_mode({k})"
        sigs += [(f"M{k} ss_n", f"{g}.ss_n", False), (f"M{k} sck", f"{g}.sck", False),
                 (f"M{k} mosi", f"{g}.mosi", False), (f"M{k} miso", f"{g}.miso", False)]
    plot(W, sigs, ss[1] - 100, done[1] + 150, "Один кадр у чотирьох режимах SPI (CPOL/CPHA)", "wave_modes.png")
