"""Boss Urahn Knorrmahd (Eichenthron): d-Moll mit Tritonus-Faerbung (Eb gegen A),
100 BPM, 32 Takte (76,8 s), drei Fassungen mit identischer Laenge und Taktgitter:
p1 Erwachen, p2 Brut, p3 Zorn. Eigene Melodie. Die Fassungen koennen an der
Taktgrenze ueberblendet werden (Lautstaerke-Crossfade im Skript)."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from music_common import Piece, N  # noqa: E402

BPM, BARS = 100, 32
CH = {  # Grundton, Akkordtoene
    "Dm": (N("D2"), [N("D3"), N("F3"), N("A3")]),
    "Bb": (N("Bb1"), [N("Bb2"), N("D3"), N("F3")]),
    "Gm": (N("G1"), [N("G2"), N("Bb2"), N("D3")]),
    "A": (N("A1"), [N("A2"), N("C#3"), N("E3")]),
    "Eb": (N("Eb2"), [N("Eb3"), N("G3"), N("Bb3")]),
}
CHORDS = ["Dm", "Dm", "Bb", "A", "Dm", "Gm", "Eb", "A"]
MEL = [
    [("D4", 1.5), ("F4", .5), ("A4", 2)], [("G4", 1), ("F4", 1), ("E4", 2)],
    [("F4", 1), ("D4", 1), ("Bb3", 2)], [("C#5", 1), ("A4", 1), ("E4", 2)],
    [("D4", 1.5), ("F4", .5), ("A4", 1), ("D5", 1)], [("Bb4", 1), ("A4", 1), ("G4", 1), ("F4", 1)],
    [("G4", 1), ("Bb4", 1), ("Eb5", 2)], [("E5", 1), ("C#5", 1), ("A4", 2)],
]


def build(phase: int, seed: int) -> Piece:
    p = Piece(f"boss_p{phase}", BPM, BARS, seed)
    p.track("cello", 42, 1.0)
    p.track("bass", 32, 0.8)
    p.track("pad", 89, 0.6)
    p.track("timp", 47, 1.0)
    p.track("bassoon", 70, 0.9)
    p.track("trem", 44, 0.8)
    p.track("horn", 60, 1.0)
    p.track("strings", 48, 0.8)
    p.track("drums", 0, 0.9, drum=True)
    for bar in range(BARS):
        t0 = bar * 4.0
        root, tones = CH[CHORDS[bar % 8]]
        sect = bar // 8  # 4 Abschnitte a 8 Takte
        for tn in tones:
            p.add("pad", tn, t0, 4.0, 36)
        p.add("bass", root, t0, 3.8, 60)
        # Cello-Ostinato: Grundton - Grundton - Quinte - Grundton (Achtel), Phase 3 durchgehend
        pat = [root + 12, root + 12, root + 19, root + 12] * 2
        steps = 8 if phase < 3 else 8
        for k in range(steps):
            p.add("cello", pat[k], t0 + k * 0.5, 0.45, 66 + (10 if k % 4 == 0 else 0) + 6 * (phase - 1))
        # Pauke: Phase 1 auf 1 und 3; ab Phase 2 zusaetzlich 4; Phase 3 Wirbel-Achtel auf 4
        p.add("timp", root + 12, t0, 1.0, 92)
        p.add("timp", root + 12, t0 + 2.0, 1.0, 80)
        if phase >= 2:
            p.add("timp", root + 19, t0 + 3.5, 0.5, 78)
        # Melodie: Fagott (p1), Fagott + Horn (p2, ab Abschnitt 2), Horn oktaviert + Streicher (p3)
        pos = t0
        for name, ln in MEL[bar % 8]:
            m = N(name)
            if phase == 1:
                if sect % 2 == 1 or sect == 0:
                    p.add("bassoon", m - 12, pos, ln * 0.95, 74)
            elif phase == 2:
                p.add("bassoon", m - 12, pos, ln * 0.95, 76)
                if sect >= 1:
                    p.add("horn", m - 12, pos, ln * 0.95, 66)
            else:
                p.add("horn", m, pos, ln * 0.95, 88)
                p.add("strings", m + 12, pos, ln * 0.95, 66)
                p.add("bassoon", m - 12, pos, ln * 0.95, 70)
            pos += ln
        # Tremolo-Streicher (Brut): schnelle Sechzehntel auf Akkordton
        if phase >= 2:
            for k in range(16):
                p.add("trem", tones[1] + 12, t0 + k * 0.25, 0.25, 40 + (10 if phase == 3 else 0))
        # Schlagzeug (GM-Drumkit): Tom tief (41), Tom mittel (45), Holzblock (76), Becken (49) zu Abschnittsbeginn
        if phase >= 2:
            for b in (0.0, 1.5, 2.0, 3.0):
                p.add("drums", 41, t0 + b, 0.3, 84)
            p.add("drums", 76, t0 + 3.5, 0.2, 60)
        if phase == 3:
            for b in (1.0, 2.5, 3.5):
                p.add("drums", 45, t0 + b, 0.3, 90)
            for k in range(8):
                p.add("drums", 42, t0 + k * 0.5, 0.1, 48)
            if bar % 8 == 0:
                p.add("drums", 49, t0, 1.0, 70)
    return p


if __name__ == "__main__":
    for ph, seed in ((1, 1201), (2, 1202), (3, 1203)):
        build(ph, seed).render(
            f"mus_01_boss_knorrmahd_p{ph}.ogg",
            ["Phase 1 Erwachen", "Phase 2 Brut", "Phase 3 Zorn"][ph - 1]
            + "; gleiche Laenge und Taktgitter wie die anderen Phasen; Loop = ganze Datei",
        )
