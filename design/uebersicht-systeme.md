# Systemübersicht – Fantasy-Welt (kompakt)

> Stand 2026-12-18 · Teamlead · Verdichtet aus `plan-fantasywelt.md`, `concept-brief.md`, `design/systems/*`, `design/world/*`, `design/tech/feasibility.md` und D-0008.
> Specs an D-0008/D-0009 angeglichen (T-0008). Alle Zahlen sind Planwerte bis zum Balancing (AP-02).

## Auf einen Blick

| Bereich | Kern |
|---|---|
| Genre | Fantasy-Action-RPG, nur PvE, Handy/Tablet/PC/Konsole |
| Umfang | 100 Ebenen · 10 Themen · Stufe 1–100 · ca. 150 h |
| Charakter | 12 Rassen · 6 Attribute · 10 Grundklassen → 5 Seltenheiten · 3 Skill-Zweige |
| Wirtschaft | 6 Berufe mit Minispiel · Händler mit dynamischem Bestand · Kontor je Stadt · Unikate mit Besitzkette |
| Lebendige Welt | Kartografie mit Fog of War und Fälschung · Monster-Roaming mit Brut, Entwicklung, Eroberung, Stadtangriffen |
| Technik | Ein Place je Thema + Hub · DataStore = Wahrheit, MemoryStore = Cache · Server-Abgleich bis ca. 60 s |

## 1. Welt

- **Aufbau:** Ebene *n* = empfohlene Stufe *n*. Thema *t* = Ebenen (t−1)·10+1 bis t·10.
- **Je Thema:** Hauptstadt auf x1 (Portal, Wegstein, Gilde, Händler, Kontor; fällt nie dauerhaft) · 2–3 eroberbare Dörfer (25 insgesamt, mit Kontor, ohne Portal und Wegstein) · Wegstein auf x5 · 3–4 Monsterhorte/Brutstätten · Themen-Boss auf x0.
- **Portale:** nur in der Hauptstadt x1; verbinden freigeschaltete Hauptstädte und den Hub. Rückkehrpunkt vor jeder Boss-Arena.
- **Vielfalt:** Jede Ebene unterscheidet sich von den anderen ihres Themas in ≥ 3 von 6 Aspekten (Layout, Umwelt/Gefahr, Wetter/Tageszeit, Ressourcen, Gegnermix, Ziel/Event).

| # | Thema | Ebenen | Hauptstadt | Boss | Neue Mechanik |
|---|---|---|---|---|---|
| 1 | Wälder | 1–10 | Lindenrast | Urahn Knorrmahd | Tutorial, Sammeln, Nacht |
| 2 | Seen | 11–20 | Nebelsteg | Tiefenkönigin Orvela | Wasser, Distanz |
| 3 | Jungle | 21–30 | Schlingenwacht | Smaragdtyrann Zukhar | Vertikalität, Schwärme |
| 4 | Sumpf | 31–40 | Pfahlmoor | Morastmutter Brogga | Dauerschaden, Sicht |
| 5 | Berge | 41–50 | Hochgrat | Gipfelwyrm Vhaldrak | Höhe, Absturz, Wind |
| 6 | Schnee | 51–60 | Rauhfrost | Frostmatriarchin Hrelda | Kälte, Blizzard |
| 7 | Wüste & Ruinen | 61–70 | Sandspund | Khem-Sarat | Hitze, Fallen, Rätsel |
| 8 | Höhlen | 71–80 | Tiefenlicht | Dunkelmutter Zhul | Dunkelheit, Enge |
| 9 | Himmel | 81–90 | Wolkenzinne | Windfürst Thalassar | Sprünge, Wind, Schwerkraft |
| 10 | Hölle | 91–100 | Letzter Funke | Aschefürst Vorthrax | alle Gefahren kombiniert |

**Themen-Bosse (Gatekeeper):** skalieren mit der Gruppengröße bis **20 Spieler** (LP `210 × (n/4)^0,66 ×` Normal-LP); solo ca. 8 min und extrem schwer, zu viert ca. 5 min. Beitritt nur in den ersten 60 s. Ein Sieg öffnet das Themen-Tor **für alle Server** bis zum Respawn: **8 / 12 / 16 / 24 / 48 h** (Themen 1–2 / 3–4 / 5–6 / 7–8 / 9–10); auf anderen Servern bleibt der Boss noch 15 min bekämpfbar. Das Tor sperrt nur, wer die nächste Hauptstadt nie betreten hat. Belohnung bei jedem Sieg (20 Spielminuten XP/Gold, Klassenpunkte, Monsterkerne `max(2, ceil(6/n))` je Spieler, ein Einzelstück per Verlosung); erster Sieg: Extra-Kern + Titel.

**Monster:** 110 eigene Gegner (10 je Thema + Boss), Rollen Nahkampf/Fernkampf/Magie/Unterstützer, Elite-Varianten. Kennzeichnung B (brütet), E (entwickelt sich: Jungtier → Erwachsen → Veteran/Anführer, bis +5 Stufen), BE, – (fester Spawn).
Gegnerwerte auf Stufe L: LP `30 + 9L + 0,2L²`, Schaden `8 + 2,4L`; Elite LP ×3 / Schaden ×1,5; Boss LP ×25 / Schaden ×2.

## 2. Charakter

### Rassen (12, als Zubehör am eigenen Avatar)
Bonus zusammen +5 (Mensch +6), je 2 Merkmale. Kein Merkmal ändert Sprunghöhe, Tempo oder Hitbox.

| Rasse | Boni | Merkmale (kurz) |
|---|---|---|
| Mensch | +1 auf alle | +1 Skillpunkt/20 Stufen; Aneignung +10 % schneller |
| Elf | GES 2, INT 2, WEI 1 | Fog-Radius +20 %; Gegner bemerken später |
| Zwerg | STÄ 2, KON 2, WEI 1 | Gift −25 %; Chance auf +1 Erz |
| Halbling | GES 2, CHA 2, KON 1 | alle 300 s ein Treffer → Streiftreffer; Tränke länger |
| Gnom | INT 2, GES 2, KON 1 | Minispiel-Zonen +10 %; Magieschaden −10 % |
| Ork | STÄ 3, KON 2 | alle 180 s tödlichen Treffer überleben; +10 % Schaden unter 30 % LP |
| Halbelf | CHA 2, GES/INT/WEI 1 | Nebenklasse 60 % statt 50 %; Ruf +10 % |
| Sarn | STÄ 2, KON 2, CHA 1 | Rassen-Skill Feuerkegel; Rüstung +10 % |
| Aschgeborene | INT 2, CHA 2, GES 1 | Feuer −30 %; Sicht im Dunkeln +50 % |
| Lumari | WEI 2, CHA 2, KON 1 | Heilung auf andere +10 %; Fallschaden −50 % |
| Steinhünen | STÄ 2, KON 3 | Kälte −30 %; Traglast +25 % |
| Felari | GES 3, WEI 1, CHA 1 | kein Fallschaden bis doppelte Höhe; Kurzspurt |

### Stats
- **Attribute:** STÄ (Nahkampf, Traglast), GES (Fernkampf, Präzision, Ausweichen, Krit), KON (LP, Ausdauer), INT (Magie, Mana), WEI (Heilung, Natur, Magieschutz), CHA (Unterstützung, Händlerpreise).
- **Werte:** Start 10 + Rasse + 2 auf Klassen-Hauptattribut · 2 Punkte je Stufe, +3 alle 10 Stufen (228 bis Stufe 100) · max. 150 ohne Ausrüstung · Umverteilen bis Stufe 10 frei, danach `50 × Stufe` Gold.
- **Kampf:** Trefferchance 60–98 %; ein Fehlschlag ist ein **Streiftreffer (30 %)**. Krit 5–35 %, 150 % Schaden. Schutz max. 75 %. Gleichstufiges Monster fällt nach ca. 4 Treffern.
- **Fortschritt:** XP bis zur nächsten Stufe `50 × L^2,1` ≈ 1,8·L Minuten je Stufe; Stufe 5 nach ca. 15 min. XP voll nur bei ±5 Stufen (kein „Mitziehen“).

### Klassen und Seltenheit

| Seltenheit | Erwerb | Voraussetzung | Zeit (Ziel) |
|---|---|---|---|
| Gewöhnlich (10) | Startwahl, Klassenlehrer | Stufe 5 | sofort |
| Ungewöhnlich (10) | Spielen + Training beim Lehrer | Stufe 15, Rang 5 | ≈ 4 h |
| Selten (10) | NPC-Meister + Soloprüfung | Stufe 30, Rang 10 | ≈ 34 h |
| Episch | **nur Kombination** + Einklangsstein + Gruppenprüfung | Stufe 60, beide Rang 10 | ≈ 125–150 h; Ziel ≤ 5 % der Charaktere |
| Legendär (5) | **nur Meilensteine**, nicht übertragbar | – | **je Klasse nur der erste Spieler aller Server**, max. 1 je Spieler; Anwärterliste, „Halle der Legenden“ |

- **Pfade:** Krieger → Wächter → Ritter · Berserker → Sturmbrecher → Schlachtenwüter · Faustkämpfer → Windfaust → Klingenasket · Schurke → Schattenklinge → Assassine · Jäger → Fährtenleser → Grenzjäger · Bolzenschütze → Fallensteller → Belagerungsschütze · Magier → Elementarist → Erzmagier · Kleriker → Heiler → Priester · Druide → Rankenhüter → Gestaltwandler · Barde → Spielmann → Skalde.
- **Kombination:** gleiche Seltenheit + Rezept → eine Stufe höher; unterschiedliche → höhere Eingangsstufe; Episch ist die Obergrenze. Die beiden Eingangsklassen **werden verbraucht**. Kosten 500 / 3 000 / 20 000 Gold; episch max. 1 je 14 Tage. 16 Startrezepte, z. B. Ritter + Priester = **Templer**, Assassine + Erzmagier = Schattenweber, Krieger + Kleriker = Feldkaplan.
- **Legendäre Meilensteine:** Weltenwanderer (alles erkundet + alle Bosse) · Flammenbrecher (Endboss Ebene 100 solo) · Bollwerk (25 Stadtverteidigungen in allen Themen, Top 3) · Weltenschmied (2 Meisterberufe + 10 legendäre Items) · Hortbrecher (50 Horte, 5 auf Höchststufe, 3 befreite Dörfer). Inaktiver Träger (30 Tage) → Klasse geht an den nächsten aktiven Anwärter, Titel bleibt.
- **Weitergabe:** Klassenbuch (gewöhnlich bis selten, Lernanteil = Buchqualität × Seltenheit, 14–80 %), persönliches Training (10 min, Limits je Tag), episches Training nur von Meister zu Schüler. Buch + Training zusammen **höchstens 60 %** (episch 50 %), der Rest wird selbst erspielt.

### Skills
- 3 Zweige: **Nahkampf** (Ausdauer, STÄ) · **Fernkampf** (Ausdauer, GES) · **Magie** (Mana, INT; Heilung WEI); je 8 Skills in 4 Tiers (ab Stufe 1/10/25/40), Ränge 1–5.
- 119 Skillpunkte bis Stufe 100; ein voller Zweig braucht 56 Punkte, ohne Klassen-Affinität max. Rang 3. Max. 2 fremde Klassen-Skills (per Buch/Training).
- **6 aktive Slots**, Steuerung für Touch, Maus/Tastatur und Gamepad, Zielhilfe für Touch und Gamepad, alle Tasten änderbar.

## 3. Wirtschaft

### Crafting
- **6 Berufe:** Schmied, Lederer, Bogner (Minispiel *Taktschmieden*: 5 Schläge im Takt) · Alchemist (*Temperatur halten*) · Juwelier, Schreiber (*Runenfolge*; der Schreiber stellt Bücher und Karten her; Zutaten und Preise: `design/systems/scribe.md`).
- Berufsstufe 1–50; nur **2 Hauptberufe** bis 50, andere bis 25 → Spieler brauchen einander.
- **Qualität** `E = 0,8 × Minispiel + Berufsbonus + Katalysator` → Mangelhaft · Gewöhnlich · Ungewöhnlich · Selten · Episch · Legendär (E ≥ 98, Minispiel ≥ 95, Meister, Katalysator ≥ II). Wertfaktor 0,85–1,50.
- **Ruhiger Modus** ohne Minispiel (Barrierefreiheit), erreicht max. Gewöhnlich. Die Qualität berechnet der Server aus den Eingaben.
- **Monsterkerne** (und Kernsplitter, 10:1) von Bossen; Legendäre Qualität nur über Kernrezepte.

### Markt
- **Währung:** Gold. Ein gewöhnliches Ausrüstungsteil der eigenen Stufe kostet auf jeder Stufe ca. 22 Spielminuten Einnahmen.
- **Händler (je Stadt):** Krämer, Waffen/Rüstung, Material, Alchemie, Bücher & Karten. Händler stellen nie über Gewöhnlich her.
- **Dynamischer Bestand:** Verkaufte Rohstoffe gehen ins Lager → alle 10 min verarbeitet der Händler sie zu Produkten → Bestand. Ohne Verkäufe gibt es keine dynamische Ware. Lager und Bestand verlieren 5 %/h. Preise steigen bei knappem Bestand (×0,75–1,6), Ankauf sinkt bei vollem Lager.
- **Unikate:** eindeutige ID + Besitzkette. An einen Händler verkauft, bleiben sie dort bis zum Kauf (Ankauf 40 %, Verkauf 300 %, max. 20 je Händler). Spieler sehen nur **Gerüchte** am Gildenbrett.
- **Spielerhandel:** Direkthandel für alle mit doppelter Bestätigung (Wertwarnung, Protokoll). **Handelskontor in jeder Hauptstadt und jedem Dorf**, für alle Server gleich, nur Sofortkauf, Gebühr 1–2 % + 6 % Steuer; ist das Dorf erobert, ist das Kontor gesperrt (Laufzeiten ruhen, nach 14 Tagen Ware ins Postfach, Gebühr erstattet).
- **Goldsenken ≈ 85 % der Quellen:** Verbrauchsgüter, Klassenkosten, Reparatur, Kontor, Reisen, Rezepte, Umverteilen.
- **Inaktive Konten (30 Tage ohne Login):** bei Händlern gekaufte Unikate gehen zurück (Spieler erhält 40 % als Gold) · selbst Hergestelltes und per Handel Erworbenes bleibt · Welt-Quest-Items und legendäre Klassen gehen weiter; bei der Rückkehr erscheint eine kindgerechte Meldung.

## 4. Lebendige Welt

### Kartografie
- **Fog of War pro Spieler** im Raster (z. B. 64 × 64 Felder je Ebene, 512 Byte); was erkundet ist, entscheidet nur der Server anhand der Position.
- **Karten sind Items** (Schreiber): Ausschnitt + Markierungen + Autor, handelbar beim Buch- & Kartenhändler und im Kontor.
- **Fälschen ist gewollt und erkennbar:** falsche Markierungen, nie besuchte Felder, fremder Autor. „Echtheit prüfen“ würfelt Fertigkeit gegen Fälschungsstufe. Eine Fälschung kostet nie Items. Veraltet (Monster sind weitergezogen) ≠ gefälscht.
- Grenze: Das Geländebild selbst wird nicht gefälscht, und die Karte ist 2D.

### Monster-Roaming
- **Zwei Ebenen:** Ein Leader-Server rechnet den abstrakten Weltzustand je Region (1000–2000 Regionen, Takt 5–15 min). Konkrete Monster entstehen nur in der Nähe von Spielern.
- **Brüten:** Brutstätten lassen die Population wachsen. **Entwicklung:** Die Population sammelt XP, steigt auf und verteilt Statpunkte nach Familienprofil (wie Spieler).
- **Eroberung:** Überbevölkerung → Angriff auf eine Nachbarregion. Erobern Monster ein **Dorf, wird es zum Boss-Hort** mit benanntem Anführer (Hort-Boss, gleiche Skalierung, schwächer); die Fraktion wird stärker und kann weitere Dörfer des Themas erobern. Besiegen des Anführers befreit das Dorf. Hauptstädte fallen nie dauerhaft.
- **Stadtangriffe:** Druck an der Stadtgrenze → Event (Vorwarnung), das auf jedem Server mit dieser Stadt läuft; die Ergebnisse werden zusammengezählt.
- **Abenteurergilde:** Aufträge aus Horten und Brutstätten (Jagd, Räumen, Zerstören, Eskorte, Proben).
- **Gegenkräfte (Pflicht):** Spieler-Tötungen, Stadtwachen, natürlicher Rückgang, Obergrenzen. Läuft kein Server, holt der Leader verpasste Takte bis max. 24 h nach.

## 5. Technik und Machbarkeit

| System | Urteil | MVP | Vollversion | Playtest Mensch |
|---|---|---|---|---|
| Gemeinsame Bausteine (Profil-Modul, Remote-Gateway, Item-Registry, Regionen-Raster, Places) | umsetzbar | 2–3 PW | – | ca. 3 h |
| Klassen-Seltenheit, Kombination, Weitergabe | umsetzbar | 2 PW | 3 PW | ca. 5 h |
| Kartografie | mit Einschränkungen | 2–3 PW | 4–5 PW | ca. 5–6 h |
| Markt + Unikat-Tracking + Kontor je Siedlung | mit Einschränkungen | 4–5 PW | 6–7 PW | ca. 10–13 h |
| Monster-Roaming mit Dörfern | mit Einschränkungen | 6–7 PW | 12–14 PW | ca. 14–18 h |
| Weltzustand (Themen-Tor, legendäre Klassen, Dörfer, Inaktivität) | mit Einschränkungen | 2–3 PW | 3–4 PW | ca. 6–8 h |

- **Gemeinsame Einschränkung:** Jeder Server ist eine eigene Kopie der Welt; Zustand für alle Server (Händler, Regionen, Unikate, Themen-Tore, legendäre Klassen) liegt im DataStore und gleicht sich mit bis zu ca. 60 s Verzögerung ab. Besitzwechsel sind nur je Item atomar.
- Markt und Roaming lassen sich vollständig nur mit einer **privaten Test-Experience** auf mehreren Servern testen (veröffentlicht der Mensch, ab Phase 3).
- Gesamt: MVP ca. 20 PW, Vollversion ca. 31 PW (nur Programmierung). Engpass ist die MemoryStore-Quote (64 KB + 1,2 KB je Nutzer): nur aktive Siedlungen liegen dort.
- Roblox-Grenzwerte am 2026-12-18 gegen die Docs geprüft (`design/tech/roblox-limits-docs.md`); offen bleiben v. a. MessagingService, Teleport, L9 und L19 (D-0010).

## 6. Fahrplan

| Phase | Inhalt | Wichtigste Pakete |
|---|---|---|
| 0 Klärung | Grenzwerte prüfen, Balancing-Daten nach `data/balance/`, Art-/Audio-Stil | AP-00 bis AP-03 |
| 1 Fundament | Bausteine, Charakter, Kampf-Kern, Skills, Level-Pipeline | AP-10 bis AP-14 |
| 2 Vertical Slice | Thema Wälder (Ebenen 1–10) komplett spielbar: Level, Gegner, Boss, Klassen-MVP, Crafting, Händler | AP-20 bis AP-27 |
| 3 Lebendige Welt | Kartografie, Markt, Spielerhandel, Test-Experience, Roaming, Gilde, Stadtangriffe, Vollversionen | AP-30 bis AP-37 |
| 4 Ausbau | Themen 2–10 je als Paket, legendäre Klassen | AP-4x, AP-40 |
| 5 Veröffentlichung | Experience-Seite, Release-Ablauf; Veröffentlichen, Altersfreigabe, Monetarisierung nur durch den Menschen | AP-50 bis AP-52 |

**Noch offen beim Menschen:** Monetarisierung, Altersfreigabe, Freigabe des Profil-Moduls, Playtest der Testwelt.
