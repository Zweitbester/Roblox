"""Lindenrast (Hauptstadt Waelder): ruhig, warm, ohne Schlagzeug.
D-Dur-Pentatonik, 96 BPM, 32 Takte (80 s), Form A B A' B'. Eigene Melodie."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from music_common import Piece, N  # noqa: E402

BPM, BARS, SEED = 96, 32, 1101
PENT = [0, 2, 4, 7, 9]  # D E F# A B
BASE = N("D4")


def pent(d: int) -> int:  # Stufe 0 = D4
    return BASE + 12 * (d // 5) + PENT[d % 5]


CH = {  # Grundton (Bass), Akkordtoene
    "D": (N("D2"), [N("D3"), N("F#3"), N("A3")]),
    "Bm": (N("B1"), [N("B2"), N("D3"), N("F#3")]),
    "G": (N("G1"), [N("G2"), N("B2"), N("D3")]),
    "A": (N("A1"), [N("A2"), N("C#3"), N("E3")]),
    "Em": (N("E2"), [N("E3"), N("G3"), N("B3")]),
}
A_CH = ["D", "Bm", "G", "A", "D", "Bm", "G", "D"]
B_CH = ["G", "D", "Em", "A", "G", "D", "A", "D"]

A_MEL = [
    [(5, 1.5), (4, .5), (3, 1), (2, 1)], [(4, 2), (3, 1), (2, 1)],
    [(1, 1.5), (2, .5), (4, 2)], [(3, 3), (None, 1)],
    [(5, 1), (6, 1), (5, 1), (4, 1)], [(5, 2), (4, 1), (3, 1)],
    [(4, 1.5), (3, .5), (2, 1), (1, 1)], [(0, 3), (None, 1)],
]
B_MEL = [
    [(4, 1), (5, 1), (6, 2)], [(5, 1), (3, 1), (5, 2)],
    [(4, 1), (2, 1), (1, 2)], [(3, 2), (2, 1), (3, 1)],
    [(4, 1), (5, 1), (7, 2)], [(6, 1), (5, 1), (4, 2)],
    [(3, 1.5), (2, .5), (3, 1), (5, 1)], [(5, 4)],
]

p = Piece("lindenrast", BPM, BARS, SEED)
p.track("flute", 73, 1.0)
p.track("celesta", 8, 0.8)
p.track("harp", 46, 0.9)
p.track("guitar", 24, 0.85)
p.track("pizz", 45, 0.9)
p.track("pad", 89, 0.7)
p.track("bass", 32, 0.8)

sections = [("A", A_CH, A_MEL), ("B", B_CH, B_MEL), ("A2", A_CH, A_MEL), ("B2", B_CH, B_MEL)]
for si, (sec, chords, mel) in enumerate(sections):
    for bi in range(8):
        bar = si * 8 + bi
        t0 = bar * 4.0
        root, tones = CH[chords[bi]]
        # Pad: weicher Akkord
        for tn in tones:
            p.add("pad", tn, t0, 4.0, 38)
        # Bass: Grundton und Quinte, Kontrabass sehr leise
        p.add("pizz", root + 12, t0, 1.5, 70)
        p.add("pizz", root + 19, t0 + 2, 1.5, 62)
        p.add("bass", root, t0, 3.8, 50)
        # Harfe: Achtel-Arpeggio (auf, ab)
        arp = [tones[0], tones[1], tones[2], tones[1] + 12, tones[2], tones[1], tones[0] + 12, tones[1]]
        for k, nn in enumerate(arp):
            p.add("harp", nn + 12, t0 + k * 0.5, 1.2, 54 + (8 if k % 2 == 0 else 0))
        # Gitarre: gezupfte Akkorde auf 1 und 3, nur in A-Teilen und B2
        if sec in ("A", "A2", "B2"):
            for beat in (0.0, 2.0):
                for j, nn in enumerate(tones):
                    p.add("guitar", nn, t0 + beat + j * 0.06, 1.8, 58)
        # Melodie: Floete in A und B, im zweiten A Oktave hoeher + Celesta-Verdopplung
        pos = t0
        for deg, ln in mel[bi]:
            if deg is not None:
                if sec == "A2":
                    p.add("flute", pent(deg) + 12, pos, ln * 0.95, 78)
                    p.add("celesta", pent(deg) + 12, pos, ln * 0.8, 50)
                elif sec == "B2":
                    p.add("flute", pent(deg), pos, ln * 0.95, 74)
                    p.add("celesta", pent(deg) + 12, pos, ln * 0.8, 48)
                else:
                    p.add("flute", pent(deg), pos, ln * 0.95, 76)
            pos += ln

p.render("mus_01_lindenrast.ogg", "Hauptstadt Lindenrast; Loop = ganze Datei (32 Takte), Loop-Start 0, Loop-Ende Dateiende")
