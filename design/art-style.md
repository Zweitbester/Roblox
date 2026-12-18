# Art-Stil – Low-Poly-Fantasy (Entwurf T-0021, Art-Teil)

> Stand 2026-12-18 · Agent: technical-artist · Grundlagen: `design/concept-brief.md`, `design/world/world-plan.md`, `design/world/themes/*.md`
> Alle Werte sind Planwerte und werden im Studio-Playtest (Mensch, auch auf einem schwachen Handy) geprüft und nachgezogen. Audio: `design/audio-style.md` (eigenes Dokument).

## 1. Grundstil
- **Leitidee: "Geschnitzte Spielzeugwelt".** Große, klare Formen, flache Farbflächen, harte Kanten, wenig Textur. Die Welt wirkt wie aus Holz und Filz geschnitzt, nicht fotorealistisch.
- **Silhouette zuerst:** Jedes Objekt muss auf 3 Zoll Bildschirmbreite an der Umrisslinie erkennbar sein. Details nur dort, wo der Spieler hinschaut (Gesichter, Waffen, Portale).
- **Farbe trägt die Information:** je Thema eine eigene Palette (Abschnitt 3), dazu eine feste, themenübergreifende Signalfarbpalette (Abschnitt 6).
- **Flat Shading** (harte Normalen) bei Blender-Export; kein Smooth Shading außer bei Kugeln/Wasserkörpern.
- **Keine Texturen im MVP.** Farbe über `Color3` plus `Material`. Ausnahmen (je freigegeben): Gesichter/Decals, Portale, wichtige Einzelstücke per `SurfaceAppearance`.
- **Formensprache je Rolle:** Spieler-freundlich = rund/weich, Gegner = spitz/eckig, Bosse = übergroß mit einem markanten Merkmal (Krone, Horn, Auge), Gefahrenzonen = rot-orange Kontur.
- Keine Marken, keine Nachbildung anderer Spiele; Formen und Farben sind eigen.

## 2. Polygonbudget (Blender, Dreiecke)
Richtwerte je Einzelmodell; Szenen-Budget in Abschnitt 8.

| Kategorie | Dreiecke | Hinweis |
|---|---|---|
| Kleinprop (Pilz, Stein, Fass) | 30–150 | oft als gemeinsames Mesh instanziert |
| Baum / Busch / Fels (Standard) | 100–400 | 2 Varianten je Typ reichen, per Rotation/Skalierung mischen |
| Gebäude-Modul (Wand, Dach, Steg) | 100–300 | modular, 8 Studs Raster (`cellSize`) |
| Ganzes Haus | 400–1 000 | aus Modulen, nicht ein Mesh |
| Standardgegner | 400–800 | max. 15 Knochen (Rig 6–12 empfohlen) |
| Elite | 800–1 200 | |
| Themen-Boss | 2 000–4 000 | genau ein Modell je Arena, darf mehr |
| Spieler-Zubehör (Rassenteile) | 100–400 je Teil | Avatar-Zubehör, `Accessory` |
| Waffe/Werkzeug (Hand) | 100–300 | |
| Portal / Wegstein / Themen-Tor | 500–1 500 | Orientierungspunkte, dürfen reicher sein |

Regeln:
- Kein Modell über 4 000 Dreiecke, kein Detail unter 0,3 Studs, das auf Distanz nicht lesbar ist.
- **Modulare Wiederverwendung statt Einzelstücke:** MeshParts mit gleicher `MeshId` werden von der Engine geteilt (Speicher). Pro Thema ca. 20–30 Basisbauteile (Bäume, Felsen, Wand, Boden, Prop), den Rest erzeugt der Ebenenbau aus Rastern (ASCII-Level).
- Importeinstellungen: `RenderFidelity` Automatic; `CollisionFidelity` Box oder Hull für alles Begehbare/Kleine, `Default` nur für Brücken/Treppen mit Lauffläche, nie `PreciseConvexDecomposition`. Dekoration ohne Kollision: `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `Anchored = true`.
- Blender: Einheiten 1 m = 1 Stud-Äquivalent über Skript fest skalieren, Ursprung am Boden mittig, Face-Orientation prüfen (Backface-Culling bleibt aktiv).

## 3. Paletten je Thema
Je Thema 8 Farben: **B** Boden, **H** Hauptfläche (Vegetation/Wand), **S** Sekundär (Holz/Fels), **A1/A2** Akzente, **D** Dunkel (Schatten/Konturen), **L** Licht/Himmel/Nebel, dazu **G** Gefahr-Tönung des Themas (nie ein Signalrot, siehe Abschnitt 6). Maximal diese Farben je Thema, Varianz durch leichte Helligkeitsverschiebung (±8 % V).

| Nr. | Thema | B Boden | H Haupt | S Sekundär | A1 | A2 | D Dunkel | L Licht/Nebel | G Gefahr-Tönung |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Wälder | #6E8F4A | #3F7A3A | #8A6240 | #E8C25A | #C9553D | #24331F | #DCEBC0 | #7A3A6B |
| 2 | Seen | #D9CFA8 | #4C9AA8 | #6B7F8C | #F2E6C8 | #E08A5A | #1E3441 | #C9DCE6 | #3F5A8C |
| 3 | Jungle | #4E7A2E | #1F6B3A | #6B4A2B | #F2A93B | #D43F7A | #112A1C | #BFE3A8 | #7AC23A |
| 4 | Sumpf | #5A5F34 | #6B7A3A | #4A3F2E | #B8C24A | #8E5FA8 | #1C2118 | #A9B58C | #9AB83A |
| 5 | Berge | #8A8A84 | #6F7C86 | #5A4A40 | #D9B04A | #4A7FA8 | #26292E | #D5E0EA | #B8552E |
| 6 | Schnee | #EEF3F6 | #BFD8E6 | #7F95A8 | #FFB066 | #5ACBE0 | #2F3E52 | #F4FAFF | #6A4AA8 |
| 7 | Wüste & Ruinen | #D9B77A | #C98F4A | #8C6A44 | #2FA8A0 | #D8C24A | #3D2B20 | #F2DDB0 | #A83A5A |
| 8 | Höhlen | #3D3A4A | #4A4660 | #2B2833 | #4AE0C8 | #E05AC0 | #121018 | #7A86B8 | #E0A03A |
| 9 | Himmel | #F4F1E8 | #A8D4F0 | #D8C8F0 | #FFD86B | #FF8FB0 | #4A5F8C | #FFFFFF | #6B5AD8 |
| 10 | Hölle | #3A2A2A | #5C2E2E | #1F1A1A | #FF8A2B | #FFD04A | #0E0A0A | #8C3A2A | #FF4A1F |

Hinweise:
- Wälder, Seen und Jungle sind die hellsten, gesättigtesten Paletten (Einsteiger, Ermutigung); Sumpf bis Höhlen werden schrittweise dunkler und entsättigter; Himmel bricht mit hellem Pastell; Hölle hat die höchste Kontraststärke (dunkler Boden, glühende Akzente).
- Themenübergänge (Wurzeltunnel, Floßfahrt, Klimabruch ...): Lichtwerte über 3–5 s per `TweenService` zur nächsten Zeile überblenden (Abschnitt 4), niemals hart schalten.

## 4. Licht und Atmosphäre je Thema (Roblox)
Grundeinstellung für alle Themen:
- `Lighting.Technology` = `ShadowMap` (guter Kompromiss auf Handys). `Future` nur optional für PC/Konsole in Hauptstädten und Höhlen/Hölle (Engine fällt auf schwachen Geräten selbst zurück); Entscheidung und Messung beim Menschen (Playtest).
- `GlobalShadows` an; `ShadowSoftness` 0.2–0.4; `EnvironmentDiffuseScale`/`EnvironmentSpecularScale` 0.3–0.5 (Low-Poly wirkt sonst zu glänzend).
- `Atmosphere` in jedem Thema (günstig, ersetzt `FogEnd`-Nebel). `Sky` je Thema mit eigenem Himmel (Mensch lädt Texturen hoch; Platzhalter: Standard-`Sky` mit `StarCount` angepasst).
- Post-Effekte sparsam: je Ebene höchstens `ColorCorrectionEffect` und `BloomEffect`; `DepthOfFieldEffect` nur in Menüs/Dialogen, `SunRaysEffect` nur Wälder/Himmel. Alle Post-Effekte sind in den Einstellungen abschaltbar (Barrierefreiheit, schwache Geräte).
- Tageszeit je Ebene fest (`ClockTime`), kein Tag-Nacht-Zyklus außer in Wüste (Hitze/Kälte, Thema 7), dort langsamer Zyklus.

Werte-Tabelle (Planwerte; `Brightness` = Lighting.Brightness; Dichte/Versatz = Atmosphere.Density/Offset; Bloom = Intensity/Size/Threshold; CC = Saturation/Contrast/TintColor):

| Nr. | Thema | ClockTime | Brightness | Ambient / OutdoorAmbient | Atmosphere (Color, Density, Offset, Haze) | Post-Effekte |
|---|---|---|---|---|---|---|
| 1 | Wälder | 14 (Ebene 2 u. ä. Morgen: 8) | 2.4 | #6F8F6A / #8FB07F | #DCEBC0, 0.25, 0.1, 0.8 | CC: Sat +0.10, Con +0.05, Tint #FFF6DD; Bloom 0.3/24/1.0; SunRays 0.08 |
| 2 | Seen | 11 | 2.2 | #7F95A8 / #9DB5C9 | #C9DCE6, 0.45 (Nebel), 0.0, 1.2 | CC: Sat -0.05, Tint #E8F4FF; Bloom 0.25/24/1.0 |
| 3 | Jungle | 13 (gedämpft, Blätterdach) | 1.6 | #4F7A4A / #6FA060 | #BFE3A8, 0.40, 0.2, 1.5 | CC: Sat +0.20, Con +0.10, Tint #EEFFD8; Bloom 0.4/30/0.9 |
| 4 | Sumpf | 17.5 (Abend) | 1.2 | #55603C / #6C7A48 | #A9B58C, 0.55, 0.3, 2.0 | CC: Sat -0.20, Con +0.05, Tint #E8EDC0; Bloom 0.2/24/1.0 |
| 5 | Berge | 12 | 2.8 | #8A98A8 / #A9B9C9 | #D5E0EA, 0.18, 0.0, 0.3 (klare Fernsicht) | CC: Sat -0.05, Con +0.15, Tint #F2F7FF; SunRays 0.05 |
| 6 | Schnee | 10 (Blizzard-Ebenen: Dichte 0.7) | 3.0 | #9FB3C8 / #C0D4E6 | #F4FAFF, 0.30, 0.0, 0.6 | CC: Sat -0.15, Con +0.00, Tint #E4F1FF; Bloom 0.5/40/0.85 (Gleißen) |
| 7 | Wüste & Ruinen | Zyklus 6–18 (Nacht 22–4 kalt/blau) | 3.0 (Tag) / 1.0 (Nacht) | #A8885A / #C9A66E | #F2DDB0, 0.28, 0.0, 1.0 (Tag); #4A5F8C Nacht | CC: Sat +0.05, Con +0.10, Tint #FFE9C0; Bloom 0.35/30/0.95 |
| 8 | Höhlen | 0 (kein Himmel, Licht nur künstlich) | 0.6 | #2B2840 / #3A3852 | #7A86B8, 0.35, 0.0, 0.0 | CC: Sat +0.10, Con +0.15, Tint #E8E8FF; Bloom 0.7/36/0.7 (Leuchtkristalle) |
| 9 | Himmel | 12 | 3.2 | #B8C8E0 / #D8E4F4 | #FFFFFF, 0.10, 0.0, 0.2 (sehr klar) | CC: Sat +0.15, Con -0.05, Tint #FFF8F0; Bloom 0.5/40/0.85; SunRays 0.12 |
| 10 | Hölle | 18.5 (Glutrot-Dämmerung) | 1.0 | #4A2A28 / #7A3A2A | #8C3A2A, 0.50, 0.2, 2.2 | CC: Sat +0.10, Con +0.25, Tint #FFD0B0; Bloom 0.9/40/0.6 (Glut) |

Hinweise zur Pflege:
- Hauptstädte bekommen gegenüber ihrem Thema **+0.3 Brightness** und wärmeren Tint (sicher, einladend); Boss-Arenen **−0.3 Brightness** und +0.1 Contrast.
- Lokale Effekte (Höhlen, Boss, Gefahrenzone) über `PointLight`/`SpotLight` mit `Range` ≤ 24 und `Shadows = false`, maximal 8 sichtbare dynamische Lichter je Ansicht auf Handys. Leuchtende Flächen per `Material.Neon` statt Licht, wo möglich.
- Wetter (Regen, Schnee, Asche, Sporen) über `ParticleEmitter` um die Kamera (ein Emitter, ≤ 100 Partikel sichtbar), nicht über Weltpartikel.

## 5. Material-Ansatz
Roblox hat keine eigenen Shader. Wirkung kommt aus `Material`, Farbe, `Transparency`, `Reflectance` (sparsam) und gelegentlich `MaterialVariant`.

| Oberfläche | Material | Hinweis |
|---|---|---|
| Boden Gras/Wald | `Grass` / `LeafyGrass` | Terrain-Materialien nur, wenn Terrain genutzt wird; Entscheidung beim level-designer |
| Fels, Stein | `Slate` / `Rock` / `Basalt` | nie `Marble` (zu glänzend) |
| Holz | `Wood` / `WoodPlanks` | Farbe aus Palette S |
| Metall | `Metal` / `DiamondPlate`, `Reflectance` ≤ 0.2 | |
| Eis | `Ice` | leicht transparent (0.1–0.2) |
| Schnee | `Snow` (`Sand` als Ausweichwert) | |
| Wasser | Terrain-`Water` oder Part `Glass` mit Transparenz 0.4 | |
| Kristall/Leuchtend | `Neon` / `Glass` | Bloom wirkt nur bei Neon |
| Stoff/Haut | `Fabric` / `SmoothPlastic` | Standardgegner `SmoothPlastic` oder `Plastic` für klare Flächen |
| Lava | `Neon` + `Basalt`-Rand | Gefahrfarbe G10 |

- **Stud-Textur aus:** `Plastic` zeigt Studs; deshalb `SmoothPlastic` als Standard oder `Material` explizit wählen.
- `MaterialVariant` nur für wiederholende Oberflächen mit Freigabe (Texturen erzeugt der Mensch/Pixel-Artist; Upload nur durch den Menschen).
- Je Thema max. **5 verschiedene Materialien** im Bild, damit Batches klein bleiben.
- Einfärben über `Color3` statt Textur; Farbtabelle aus Abschnitt 3 in `data/art/palettes.json` (Folgearbeit, damit Level- und Fx-Skripte sie lesen können).

## 6. Lesbarkeit
### Signalfarben (themenübergreifend, nie als Dekofarbe verwenden)
| Bedeutung | Hex | Nutzung |
|---|---|---|
| Gefahr (Feind-Angriff, Fläche) | #FF3B30 | Telegraph-Zonen, Warnkreise, Gegner-Lebensleiste |
| Eigener Schaden / Treffer | #FFFFFF auf #E0302A | Zahlen, Highlight-Flash |
| Heilung | #4CD964 | Zahlen, Auren |
| Mana/Magie | #4A90FF | Leiste, Zauber |
| Quest / Ziel / interaktiv | #FFD60A | `Highlight` (FillTransparency 0.7, OutlineColor #FFD60A), Fragezeichen |
| Boss / Elite | #B455FF | Lebensleiste, Aura |
| Sicherer Bereich | #5AC8FA | Rückkehrpunkt, Portal, Wegstein |

- **Gefahr-Tönung G** (Abschnitt 3) ist eine Themen-Akzentfarbe für Umweltgefahr und darf nie mit #FF3B30 verwechselbar sein; Telegraphen (Angriffsflächen) sind **immer** Signalrot, Umweltgefahr (Lava, Dornen) zusätzlich mit Muster/Form (Streifen, Zacken), nicht nur Farbe (Farbenblindheit).
- Zusätzlich zu Farbe immer eine **zweite Codierung**: Form, Symbol, Beschriftung oder Animation.

### Gegner
- **Kontrastregel:** Gegner heben sich vom Boden um mindestens **3 : 1** im Helligkeitskontrast ab (relative Luminanz); Prüfung gegen die Bodenfarbe B der jeweiligen Palette. Wo B hell ist (Seen, Schnee, Himmel), sind Gegner dunkel (D) mit hellem Akzent; wo B dunkel ist (Höhlen, Hölle), sind Gegner hell/leuchtend akzentuiert (A1/A2).
- Jeder Gegner hat **eine Hauptfarbe + einen Akzent** an Auge/Waffe. Elite = größere Silhouette (+25 %) und lila Aura (#B455FF) dünn; Boss = Aura plus Lebensleiste mit Namen, immer sichtbar.
- **Angriffsvorwarnung:** 0.4–0.8 s (je nach Stärke) Telegraph, am Boden als Signalrot-Fläche (`Transparency 0.5`, Neon) und/oder Aufleuchten der Waffe; Ausnahme nur Fernkampf-Geschosse (sichtbarer Projektilkörper).
- Gegnerfamilien einer Ebene unterscheiden sich in Silhouette (rund/spitz/lang/schwebend) und nicht nur in Farbe.
- Spieler: `Highlight`-Umriss nur für Verbündete in Gruppen (blaugrün #5AC8FA, dünn), nicht für Gegner (Gegner bekommen ihn nur bei Zielmarkierung, #FF3B30).
- Namensschilder und Lebensleisten (`BillboardGui`): Sichtweite 60 Studs, 40 Studs auf Handys; Standardgegner zeigen die Leiste erst nach erstem Treffer.

### UI-Kontrast
- Text auf Hintergrund: Kontrast **mindestens 4.5 : 1** (große Schrift ≥ 24 px mindestens 3 : 1). Standard: Fläche #1B1B26 (Deckkraft 0.85) mit Text #F5F2E8; Rahmen #E8C25A (Gold), Primäraktion #E8C25A mit Text #1B1B26.
- Mindestgröße Text 16 px (Handy), Schaltflächen mindestens 48 × 48 px bei 1080p-Referenz (Touch-Ziel). Alle UI-Größen skalieren (`UIScale`, `Scale` statt `Offset`).
- UI folgt nicht den Themenpaletten, damit sie überall gleich lesbar ist; nur ein dünner Akzentrahmen darf die Themenfarbe A1 tragen.
- Schadenszahlen: Größe 18–28 px, weiße Zahl mit dunklem Umriss (`TextStrokeTransparency 0`), kurzes Aufsteigen (0.8 s); Krit gelb #FFD60A und größer. Maximal 8 Zahlen gleichzeitig je Spieler sichtbar.
- Texte aus der Lokalisierungstabelle; Layouts mit 40 % Reserve für längere Übersetzungen.
- Barrierefreiheit: Option "Effekte reduzieren" (kein Screenshake, keine Blitze, schwächerer Bloom/Partikel), Farbenblind-Hilfe (Muster/Symbole in Telegraphen), Regel: keine Blitzfolge schneller als 3 Hz.

## 7. Charakter- und Gegnerdarstellung (Kurzregeln)
- Spieler-Rassen (12) als Avatar-Zubehör: Rassenmerkmale (Ohren, Hörner, Flügel, Schweif) als `Accessory` mit ≤ 400 Dreiecken je Teil, Farbe aus freier Spielerwahl plus Rassenakzent.
- Animationen (Gegner): Idle, Gehen/Laufen, Angriff mit Wind-up, Treffer, Tod; je ≤ 2 s (Idle bis 4 s). Marker `Hit` und `Telegraph` je Angriffsanimation für den Gameplay-Code.
- Boss-Arenen: ein klarer Fokuspunkt, flacher Kampfboden, Bossgröße 3–5 × Spielergröße.

## 8. Performance-Grenzen (Handy als Maßstab)
Zielplattform: Mittelklasse-Handy (ca. 4 GB RAM) mit 30 FPS Mindest- und 60 FPS Zielwert. Alle Werte sind Planwerte, Messung im Playtest (Mensch, Stats-Fenster/MicroProfiler).

| Größe | Grenze (sichtbar, Handy) | Anmerkung |
|---|---|---|
| Dreiecke im Bild | ≤ 250 000 (Ziel 150 000) | PC/Konsole darf mehr, wird nicht gesondert gebaut |
| Instanzen je Ebene (Parts+MeshParts, Server) | ≤ 8 000 (Ziel 5 000) | Ebene 512 × 512 Studs (`world-plan.md`); Rest per `StreamingEnabled` |
| Draw-Call-Näherung: verschiedene Material/Farb-Kombinationen im Bild | ≤ 60 | Farbvarianten begrenzen, Paletten aus Abschnitt 3 einhalten |
| Dynamische Lichter im Bild | ≤ 8 (Handy), Schatten nur Sonne | |
| `ParticleEmitter` aktiv im Bild | ≤ 12; Partikel gesamt ≤ 400 | Rate ≤ 20/s je Emitter, Lifetime ≤ 2 s |
| `Beam`/`Trail` | ≤ 10 gleichzeitig | |
| Gegner mit voller Animation im Bild | ≤ 25 | weit entfernte (> 80 Studs) nur Idle oder ohne Animator-Update |
| Gegner-Rig | ≤ 15 Knochen, ≤ 800 Dreiecke | |
| Texturen/Decals | Auflösung ≤ 512 × 512, keine 1024+ auf Handys | Gesamt ≤ 50 MB Texturspeicher je Ebene |
| `StreamingEnabled` | an, `StreamingTargetRadius` 256–512 Studs auf Handys | Standard 1024 laut `feasibility.md` L22 senken; Wert im Playtest festlegen |
| Transparenz-Überlagerung | max. 3 Schichten übereinander | Overdraw vermeiden (Nebel/Schleier per Atmosphere statt Parts) |
| Post-Effekte | höchstens 2 aktiv (Bloom + ColorCorrection) | beim Qualitätsstufen-Wechsel abschaltbar |

Qualitätsstufen (Einstellung Spielerseite, plus `UserGameSettings.SavedQualityLevel`):
- **Niedrig:** keine Schatten außer Sonne, Bloom aus, Partikelrate 50 %, `StreamingTargetRadius` 256.
- **Mittel (Standard Handy):** wie oben beschrieben.
- **Hoch:** PC/Konsole, Bloom/SunRays an, Partikel 100 %, optional `Future`.

Weitere Regeln:
- **Instanzen sparen:** statische Dekoration zu wenigen MeshParts verschmelzen (Blender-Skript kombiniert nahe Props je Raster-Kachel zu einem Mesh), `Anchored = true`.
- **`PartCache`/Pooling** für Geschosse, Schadenszahlen und Partikel-Instanzen.
- **Effekte nur auf dem Client** (`src/client/fx/`), Server schickt nur Ereignisse.
- **Gegner in Entfernung** vereinfachen: außerhalb 120 Studs keine Gesichts-/Animationsupdates (Zusammenarbeit mit systems-programmer, Aktivierungsradius siehe `feasibility.md`).
- Neue Assets werden vor Übernahme gegen diese Tabelle geprüft (Review technical-artist); Ergebnisse und Messwerte später in `design/art-pipeline.md` (Folgeticket).

## 9. Offene Punkte
1. Terrain oder Parts als Boden je Ebene (Entscheidung level-designer / systems-programmer); beeinflusst Materialtabelle und Instanzbudget.
2. Alle Lichtwerte, Hex-Farben und Budgets sind ungeprüft am Gerät; Playtest auf einem schwachen Handy durch den Menschen nötig.
3. Himmel-Texturen (`Sky`) und Gesichts-Decals benötigen Quellbilder und Upload durch den Menschen; bis dahin Standard-`Sky`.
4. `data/art/palettes.json` als maschinenlesbare Palette (für Level- und Blender-Skripte) ist ein Folgeticket.
5. Entscheidung `Future`-Beleuchtung auf PC/Konsole (Mensch, nach Messung).
