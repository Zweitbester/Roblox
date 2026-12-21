"""Pruefung ohne Renderer: erzeugt die MIDI-Daten aller Stuecke und meldet
Taktzahl, Loop-Laenge, Tonumfang und Notenzahl. Aufruf: python check_midi.py"""
import runpy
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import music_common  # noqa: E402

HERE = Path(__file__).parent
collected = []


def fake_render(self, out_name, notes=""):
    collected.append((out_name, self))
    return {}


music_common.Piece.render = fake_render
for f in ("mus_01_lindenrast.py", "mus_01_wald.py", "mus_01_boss_knorrmahd.py"):
    runpy.run_path(str(HERE / f), run_name="__main__")

ok = True
for name, p in collected:
    pm = p._midi(1)
    loop_s = p.loop_beats * 60 / p.bpm
    notes = [n for i in pm.instruments if not i.is_drum for n in i.notes]
    lo, hi = min(n.pitch for n in notes), max(n.pitch for n in notes)
    start = min(n.start for i in pm.instruments for n in i.notes)
    over = max(n.start for i in pm.instruments for n in i.notes)
    fits = over < loop_s
    # Naht-Bedingungen fuer FluidSynth: Loop-Laenge ganzzahlig und Vielfaches des
    # internen Blocks (64 Samples), Tempo in ganzen Mikrosekunden je Viertel.
    n_exact = loop_s * 48000
    grid = abs(n_exact - round(n_exact)) < 1e-6 and round(n_exact) % 64 == 0
    us = 60e6 / p.bpm
    grid &= abs(us - round(us)) < 1e-9
    # Drei Durchlaeufe muessen identische Ereignisse (bis auf den Versatz) haben
    pm3 = p._midi(3)
    same = True
    for inst, inst1 in zip(pm3.instruments, pm.instruments):
        k = len(inst1.notes)
        for c in (1, 2):
            for a, b in zip(inst.notes[c * k:(c + 1) * k], inst1.notes):
                same &= (a.pitch, a.velocity) == (b.pitch, b.velocity) and abs(a.start - b.start - c * loop_s) < 1e-6
    ok &= grid and same
    ok &= fits and 24 <= lo and hi <= 100
    print(f"{name}: {p.bars} Takte, {p.bpm} BPM, {loop_s:.3f} s ({round(loop_s*48000)} Samples), "
          f"{sum(len(i.notes) for i in pm.instruments)} Noten, Umfang {lo}-{hi}, erste Note {start:.3f} s, "
          f"letzter Einsatz {over:.3f} s {'OK' if fits else 'ZU SPAET'}, Raster {'OK' if grid else 'FEHLER'}, Durchlaeufe {'identisch' if same else 'ABWEICHEND'}")
sys.exit(0 if ok else 1)
