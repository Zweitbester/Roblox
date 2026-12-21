"""Wald-Erkundung (Ebenen 2-9): D-Dur-Pentatonik, 96 BPM, 32 Takte (80 s).
Leichter Puls (Holzblock/Shaker), Pizzicato, Floete, Celesta-Glitzer. Eigene Melodie."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from music_common import Piece, N  # noqa: E402

BPM, BARS, SEED = 96, 32, 1102
PENT = [0, 2, 4, 7, 9]
BASE = N("D4")


def pent(d: int) -> int:
    return BASE + 12 * (d // 5) + PENT[d % 5]


CH = {
    "D": (N("D2"), [N("D3"), N("A3"), N("E4")]),  # D(add9) offen
    "Em": (N("E2"), [N("E3"), N("G3"), N("B3")]),
    "Bm": (N("B1"), [N("B2"), N("D3"), N("F#3")]),
    "G": (N("G1"), [N("G2"), N("B2"), N("D3")]),
    "A": (N("A1"), [N("A2"), N("E3"), N("C#4")]),
}
CHORDS = ["D", "Em", "Bm", "G", "D", "A", "Em", "A"]
MEL = [  # 8 Takte (Phrase P)
    [(None, 1), (3, .5), (4, .5), (5, 2)], [(4, 1), (3, 1), (2, 2)],
    [(None, .5), (4, .5), (3, .5), (2, .5), (4, 2)], [(2, 1), (1, 1), (0, 2)],
    [(None, 1), (3, .5), (5, .5), (6, 2)], [(5, 1), (4, 1), (3, 2)],
    [(4, 1.5), (3, .5), (1, 1), (2, 1)], [(3, 3), (None, 1)],
]

p = Piece("wald", BPM, BARS, SEED)
p.track("flute", 73, 1.0)
p.track("celesta", 8, 0.8)
p.track("harp", 46, 0.85)
p.track("guitar", 24, 0.9)
p.track("pizz", 45, 0.9)
p.track("pad", 89, 0.65)
p.track("bass", 32, 0.8)
p.track("perc", 0, 0.7, drum=True)

for ph in range(4):  # 4 Phrasen a 8 Takte
    for bi in range(8):
        bar = ph * 8 + bi
        t0 = bar * 4.0
        root, tones = CH[CHORDS[bi]]
        for tn in tones:
            p.add("pad", tn, t0, 4.0, 34)
        p.add("bass", root, t0, 3.8, 52)
        # Pizzicato-Figur (synkopiert): 1, 2+, 4
        for off, nn, v in ((0, root + 12, 72), (1.5, tones[2], 58), (2.5, tones[1], 56), (3.5, tones[2], 52)):
            p.add("pizz", nn, t0 + off, 0.6, v)
        # Gitarre: Achtel-Zupfmuster ab Phrase 2
        if ph >= 1:
            for k, nn in enumerate([tones[0], tones[2], tones[1], tones[2]]):
                p.add("guitar", nn, t0 + k, 0.9, 52 + (6 if k == 0 else 0))
        # Harfe: Glissando-artige Auf-Figur im letzten Takt jeder Phrase
        if bi == 7:
            for k in range(6):
                p.add("harp", pent(k) + 12, t0 + 2 + k * 0.25, 1.0, 56)
        # Perkussion: Holzblock (76/77) und Shaker (70), ab Phrase 1 voll
        for beat in range(4):
            p.add("perc", 70, t0 + beat + 0.5, 0.1, 34 if ph else 0)
        if ph >= 1:
            p.add("perc", 77, t0 + 1.0, 0.1, 50)
            p.add("perc", 76, t0 + 2.5, 0.1, 44)
        # Melodie
        pos = t0
        for deg, ln in MEL[bi]:
            if deg is not None:
                if ph == 0:
                    p.add("flute", pent(deg), pos, ln * 0.95, 72)
                elif ph == 1:
                    p.add("flute", pent(deg), pos, ln * 0.95, 76)
                    p.add("celesta", pent(deg) + 12, pos + 0.5, ln * 0.6, 40)  # Echo, halber Schlag spaeter
                elif ph == 2:  # verwunschen: Celesta fuehrt, Floete leise tiefer
                    p.add("celesta", pent(deg) + 12, pos, ln * 0.9, 62)
                    p.add("flute", pent(deg) - 5, pos, ln * 0.9, 46)
                else:
                    p.add("flute", pent(deg) + 12, pos, ln * 0.95, 76)
                    p.add("guitar", pent(deg), pos, ln * 0.9, 60)
            pos += ln

p.render("mus_01_wald.ogg", "Wald-Erkundung Ebenen 2-9; Loop = ganze Datei (32 Takte)")
