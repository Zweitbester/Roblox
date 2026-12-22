# Wald-Kit, Gegner und Boss: Modelle und Import-Anleitung (T-0026, 3D-Teil)

> Stand 2026-12-22 (T-0048: Maßstab und Textur; T-0052b: Themen-Tor mit getrennten Flügeln) · Agent: 3d-artist · Grundlagen: `design/art-style.md`, `design/tech/architecture.md` (Modular-Kit), `src/shared/KitMapping.luau`, `design/world/bestiary.md`, `data/balance/forestMonsters.json`, `design/systems/boss-knorrmahd.md`
> Alle Modelle entstehen per Skript (`tools/art/blender/`), Ergebnis in `assets/models/`. Messwerte je Modell: `assets/models/manifest.json`. Material-, Licht- und Kollisions-Feinschliff: technical-artist (folgt).

## 1. Regel für Boden und Wände (wichtig, T-0024)
Der LevelBuilder fasst `Floor`, `Wall`, `WaterBed`, `Water`, `Block1` bis `Block9` und `BossArena` zu großen Rechtecken zusammen. Sobald für einen Namen ein Kit-Modell vorliegt, entfällt dort das Zusammenfassen und jedes Feld würde eine Instanz kosten (Budget 5 000 Ziel / 8 000 Grenze).

**Darum liefert dieses Paket bewusst KEINE Modelle für `Floor`, `Wall`, `WaterBed`, `Water`, `Block1` bis `Block9`, `BossArena`.** Diese Namen bleiben Platzhalter-Parts (skalierbar, zusammengefasst). Nicht unter `assets/kit/` ablegen!

Für Optik gibt es stattdessen zwei **Randstreifen**, die auf die zusammengefassten Rechtecke gesetzt werden (eine Instanz je Rechteckkante, nicht je Feld):
- `WallMossStrip` (8 x 1,6 Studs, 0,8 hoch): Moosdecke oben auf eine Wand legen. `Size.X` auf die Länge der Wandkante strecken (nur X! Y/Z bleiben), Unterkante bei Y = Wandoberkante.
- `FloorEdgeStrip` (8 x 1,4 Studs, 0,5 hoch): Gras-/Kieselrand an Übergängen Boden zu Wand oder Wasser, ebenfalls nur `Size.X` strecken.
Beides sind Dekoration: `CanCollide = false`, `CanQuery = false`, `CanTouch = false`, `Anchored = true`. Der Importer erzeugt sie nicht selbst; der level-designer oder ein Folgeticket (Dekorationsregel im LevelBuilder) setzt sie. Sie gehören **nicht** nach `assets/kit/` mit Namen aus `KitMapping`; sie dürfen dort liegen, werden aber nur gebraucht, wenn der Builder sie anfordert (bis dahin ohne Wirkung).

Markierungen und Requisiten sind normale Kit-Modelle (je Feld eine Instanz): ein Feld mit `R`, `W`, `M`, `H`, `<`, `>`, `P` kostet mit Modell 1 Instanz (Waystone und Portal: 1 Model + 2 MeshParts; Themen-Tor: 1 Model + 4 MeshParts; Portal und Themen-Tor kommen je Ebene nur in einer Gruppe vor). `M`-Felder sind zahlreich: Modell klein halten (128 Dreiecke) oder zur Laufzeit ausblenden, falls es nur Markierung ist.

## 2. Maßstab, Achsen, Pivot, Palette
- **1 Blender-Einheit = 1 Stud.** Ein Feld = 8 x 8 Studs.
- Blender: Z oben, Figur blickt nach +Y, +X ist rechts. Export FBX mit Y oben / -Z vorn: Roblox-Blickrichtung (`LookVector`) = -Z = Blender +Y. In der FBX gilt: Rohwert = Stud, `UnitScaleFactor` 1, alle Knoten-Skalierungen 1 (`global_scale = 0.01` hebt Blenders festen Faktor 100 auf, T-0048). `check_fbx.py` prüft das nach jedem Export auf Dateiebene.
- **Pivot:** Mitte der Unterkante (Kit) bzw. zwischen den Füßen am Boden (Gegner, Root-Knochen). `PlayerSpawn`: Unterkante bei -1 (Oberkante des Modells = 0). Die Skripte prüfen das automatisch.
- **Farben:** alle Modelle teilen **eine** Palettentextur `assets/models/forest_palette.png` (128 x 128 px, 8 x 8 Farbfelder, Farben aus `art-style.md` Abschnitt 3 und 6). Die UVs jeder Fläche zeigen auf die Mitte eines Feldes, daher keine Streckung, kein Bluten. Flat Shading. Das ist die einzige Abweichung von „keine Texturen im MVP“: ohne Textur oder Vertex-Farben hätte ein MeshPart nur eine Farbe. **Freigabe durch den Menschen nötig (offener Punkt 1).** Die Textur ist in jede FBX eingebettet (Verweis nur mit Dateiname, kein Pfad) und liegt zusätzlich als `forest_palette.png` in jedem FBX-Ordner; die Skripte schreiben beides. Zeigt Studio ein Modell ohne Farbe, die PNG einmal hochladen und als `TextureID` setzen (oder `SurfaceAppearance.ColorMap`). Den Upload macht der Mensch; möglichst ein gemeinsames Bild für alle MeshParts verwenden.
- Teile `*_Glow` (leuchtende Kristalle, Portalfläche, Siegel, Augen sind im Hauptmesh): in Studio `Material = Neon`.

## 3. Import-Schritte in Studio (Mensch)
**Erste Maßprobe (einmalig, vor allem anderen):** `assets/models/kit/Mushrooms.fbx` importieren (3D-Importer). Soll: Größe etwa 3,2 x 1,8 x 2,1 Studs, mit Farben und ohne Texturfehler. Danach `PlayerSpawn.fbx` (8 x 1 x 8) und `enemies/grauwolf/Grauwolf.fbx` (1,9 x 3,7 x 5,8). Weicht ein Maß um einen Faktor ab (z. B. 100 oder 0,01) oder blickt `ThemeGate` nicht mit der Vorderseite nach -Z, bitte mit den gemessenen Zahlen melden. Alte Importe (100-fach zu groß) im Place löschen und neu importieren.

**Importer-Einstellungen (3D-Importer, Registerkarte General):**
- Import Only As Model: an für Kit (Requisiten, Markierungen); bei Gegnern **aus** (Rig/Knochen erhalten, Rig-Typ „Custom“ bzw. keine Humanoid-Zuordnung).
- Insert in Workspace: an; Anchored: an für Kit; Gegner nicht verankert (Spielcode steuert).
- Upload to Roblox: **aus** für die Prüfung; hochladen entscheidet der Mensch.
- Scale: 1 (keine Umrechnung nötig; bietet der Importer eine Maßeinheit an, `Stud` wählen und in der Vorschau die Größe prüfen). Normals: Importer-Standard (Flat Shading kommt aus den harten Normalen der FBX). Merge Meshes: **aus** bei `Waystone`, `Portal` (zwei Teile) und `ThemeGate` (vier Teile), sonst egal.
- `RenderFidelity` = Automatic. `CollisionFidelity`: Box bei allem Begehbaren/Hindernis (Bäume, Steine, Baumstumpf, Baumstamm, Wegstein, Themen-Tor), **kein** Hull/Precise. Dekoration ohne Kollision: Markierungen (`ReturnPoint`, `MonsterSpawn`, `Hort`, `ExitUp`, `ExitDown`, `PlayerSpawn`), Büsche, Gras, Pilze, Randstreifen, Portal-Leuchtfläche: `CanCollide = false`, `CanQuery = false`, `CanTouch = false`. `Portal`-Rahmen: Box-Kollision nur an den Pfosten ist nicht möglich (ein Teil); darum `CanCollide = false` oder per Hand zwei unsichtbare Collider (technical-artist).

**Kit-Modell speichern (Name = Bauteil-Name aus `KitMapping`):**
1. FBX importieren. Hat die Datei mehrere Teile (`Waystone`, `Portal`, `ThemeGate`), entsteht ein `Model` mit mehreren MeshParts: Model in den Bauteil-Namen umbenennen, `PrimaryPart` auf das Hauptteil (ohne Zusatz wie `_Glow` oder `_DoorL`) setzen. Die Teilnamen müssen erhalten bleiben (siehe `ThemeGate` unten). Einzelteile (alle anderen) sind ein `MeshPart` mit dem Bauteil-Namen.
2. **Pivot an die Unterkante** (Mitte der Grundfläche). Befehlsleiste, Modell bzw. MeshPart auswählen:
   ```lua
   local obj = game:GetService("Selection"):Get()[1]
   if obj:IsA("Model") then
       local cf, size = obj:GetBoundingBox()
       obj.WorldPivot = cf * CFrame.new(0, -size.Y / 2, 0)
   else
       obj.PivotOffset = CFrame.new(0, -obj.Size.Y / 2, 0)
   end
   ```
   (Die Meshes sind in der Grundfläche zentriert und stehen mit der Unterkante auf 0.)
3. Rechtsklick > „Als Datei speichern“ (Save to File) > Format `.rbxm` > `assets/kit/<Bauteil-Name>.rbxm` (Dateiname = Instanzname, eine Datei je Bauteil; Git LFS).
4. Nur Namen aus `KitMapping.kitNames()` (hier: `ReturnPoint`, `Waystone`, `MonsterSpawn`, `Hort`, `ExitUp`, `ExitDown`, `PlayerSpawn`, `Portal`, `ThemeGate`) werden vom Importer gezogen. Requisiten (Bäume usw.) und Randstreifen brauchen eine eigene Ablage (Vorschlag: `assets/kit/props/`, `ReplicatedStorage.Kit.Props`) bis der level-designer sie anfordert.

**Gegner und Boss (Rig und Animationen):**
- Dateien je Gegner in `assets/models/enemies/<name>/`: `<Name>.fbx` (Mesh + Rig in Bindepose), `<Name>_idle.fbx`, `_laufen`, `_angreifen`, `_sterben`; Boss in `assets/models/bosses/knorrmahd/` zusätzlich `_phasenwechsel`. Jede Datei enthält Mesh, Armature und genau eine Animation (30 fps, Schleife: `idle`, `laufen`).
- Das Mesh ist ein **Skinned Mesh**: eine Armature mit `Root` als Wurzelknochen, starre Gewichte (je Eckpunkt ein Knochen, Gewicht 1,0). Standardgegner 5 bis 9 Knochen (Grenze 15), Boss 16 (Grenze 24).
- Import: `<Name>.fbx` mit Rig-Typ „Custom“; die Knochennamen (`Root`, `Body`, `Head`, `Leg_F_R` ...) stehen in `manifest.json` unter `bonesList`.
- **Animationen (T-0051a):** Open Cloud nimmt sie nur als `.rbxm` mit `KeyframeSequence` an, nicht als FBX. Quelle sind `assets/models/anims/<Name>_<clip>.json` (`export_anim_json.py`, geprüft mit `check_anim_json.py`); `.venv/Scripts/python tools/art/studio/anim_json_to_rbxmx.py [Namensanfang]` schreibt daraus die Sequenzen samt Schleife, Priorität und `KeyframeMarker` `Hit` (nur `angreifen`) als `.rbxmx` nach `assets/models/anims/upload/`; diese Dateien werden hochgeladen. Die `_<clip>.fbx` bleiben als Referenz. Umrechnung: `Pose.CFrame = D * matrix_basis * D` mit `D = diag(-1, 1, -1)`. Längen und Trefferzeiten: `production/handoffs/T-0051a.md`.
- Schwebende Gegner (`Nachtkauz`, `Gluehwisp`): Mesh-Unterkante 1,8 Studs über dem Pivot, Root am Boden. Spielcode hält die Flughöhe über den Root; die Animationen `idle`/`laufen` enthalten das Auf und Ab.
- `sterben` bleibt in der Endpose stehen (nicht loopen). `angreifen` ist je Gegner ein Clip (Nahkampf, Schuss, Zauber, Sturzflug); die Wirkung am Trefferzeitpunkt (Bildnummern unten) löst der Spielcode aus.

## 4. Kit-Modelle
Dreiecke gegen Budget (`art-style.md` Abschnitt 2); Maße in Studs (Breite x Höhe x Tiefe).

| Name (= Datei) | Bauteil | Dreiecke | Maße | Hinweis |
|---|---|---|---|---|
| `ReturnPoint` | Kit | 116 | 6,0 x 2,2 x 6,0 | Achteck-Platte, Kristall (Sicherheitsblau). Tag `ReturnPoint` setzt der Importer. |
| `Waystone` | Kit | 112 | 4,0 x 5,95 x 4,0 | Obelisk; Teile `Waystone` + `Waystone_Glow` (Neon). Footprint 4 |
| `MonsterSpawn` | Kit | 128 | 5,2 x 1,2 x 5,2 | dunkle Scheibe mit Dornen; ggf. zur Laufzeit ausblenden |
| `Hort` | Kit | 256 | 5,7 x 3,0 x 5,7 | Wurzelnest mit Dornen und Eiern |
| `ExitUp` | Kit | 72 | 6,0 x 1,4 x 6,0 | Stufen aufwärts (+Y), gelber Pfeil |
| `ExitDown` | Kit | 56 | 6,0 x 0,4 x 6,0 | eingelassene Platte, Pfeil abwärts |
| `PlayerSpawn` | Kit | 76 | 8,0 x 1,0 x 8,0 | Unterkante -1, Oberkante 0 (Boden); `SpawnLocation` bleibt unsichtbar |
| `Portal` | Kit | 240 | 6,1 x 10,2 x 2,2 | Steinbogen; Teile `Portal` + `Portal_Glow` (Neon, Fläche in der Öffnung) |
| `ThemeGate` | Kit | 356 | 8,0 x 12,0 x 2,9 | Holztor mit Dornenranken; 4 Teile, siehe unter der Tabelle. Offen: Spielcode blendet Flügel und Siegel aus, keine Animation |
| `TreeOak1` | Requisit | 196 | 6,3 x 9,0 x 6,0 | Eiche rund (Budget 400) |
| `TreeOak2` | Requisit | 180 | 5,0 x 11,3 x 6,4 | Eiche schlank |
| `TreePine` | Requisit | 88 | 5,9 x 8,9 x 5,8 | Fichte |
| `Bush1` / `Bush2` | Requisit | 120 / 120 | 3,5 x 2,2 x 3,0 / 3,2 x 2,0 x 2,3 | Busch, Busch mit Beeren |
| `Rock1` / `Rock2` | Requisit | 80 / 80 | 3,3 x 2,1 x 3,0 / 3,7 x 2,6 x 3,3 | Fels, Felsgruppe mit Moos |
| `Stump` | Requisit | 112 | 2,6 x 1,6 x 2,7 | Baumstumpf |
| `FallenLog` | Requisit | 80 | 5,3 x 2,1 x 2,3 | liegender Stamm (Länge entlang X) |
| `Mushrooms` | Requisit | 144 | 3,2 x 1,8 x 2,1 | Pilzgruppe |
| `GrassTuft` | Requisit | 56 | 1,2 x 1,7 x 1,5 | Grasbüschel |
| `WallMossStrip` | Randstreifen | 60 | 8,0 x 0,8 x 1,6 | nur `Size.X` strecken |
| `FloorEdgeStrip` | Randstreifen | 60 | 8,0 x 0,5 x 1,4 | nur `Size.X` strecken |

**Teile von `ThemeGate` (Namen verbindlich, der Code verlässt sich darauf):**

| MeshPart | Inhalt | Dreiecke | Offenes Tor |
|---|---|---|---|
| `ThemeGate` | Rahmen: Pfosten, Sturz, Goldplättchen; geschlossene Körper, ohne Flügel vollständig | 84 | bleibt |
| `ThemeGate_DoorL` | Flügel bei -X: Bohlen, Schlagleiste, Bänder, Dornenranke | 96 | ausblenden |
| `ThemeGate_DoorR` | Flügel bei +X (rechts aus Sicht des Tors, von vorn gesehen links) | 96 | ausblenden |
| `ThemeGate_Glow` | Siegel in Boss-Violett, beidseitig (`Material = Neon`) | 80 | ausblenden |

Die Flügel stoßen in der Mitte ohne Spalt aneinander und reichen in Pfosten und Sturz hinein. Die Ranken gehören zu den Flügeln, weil sie quer vor der Öffnung liegen. Import: Merge Meshes **aus**, `PrimaryPart` = `ThemeGate`, `CollisionFidelity` = Box; den Durchgang sperrt im Spiel allein die Sperre des `KitImporter`. Vorschau: `assets/models/kit/ThemeGate.png` (geschlossen), `ThemeGate_offen.png` (nur Rahmen).

Die Gesamtgröße aller Kit-Dateien liegt bei wenigen hundert KB; Requisiten sind mit gleicher `MeshId` instanzierbar.

## 5. Gegner (je ein Mesh, Rig und 4 Clips)
Budget: Standard 800 Dreiecke und 15 Knochen, Elite 1 200. Die Clip-Längen stehen in `manifest.json` (`clips`).

| Gegner | Ordner/Name | Dreiecke | Maße (B x H x T) | Knochen | Besonderheit |
|---|---|---|---|---|---|
| Dornenhase | `dornenhase/Dornenhase` | 376 | 1,4 x 2,6 x 3,0 | 8 | Hüpfgang; Sprung-Angriff Treffer bei Bild 10 |
| Wurzelkriecher | `wurzelkriecher/Wurzelkriecher` | 404 | 4,7 x 2,5 x 3,1 | 9 | flach, 6 Wurzelbeine, Knospe schnappt (Treffer Bild 11) |
| Waldräuber | `waldraeuber/Waldraeuber` | 280 | 2,3 x 5,9 x 1,7 | 8 | Bogen am linken Arm; Schuss Bild 14 bis 18 (`Hit` = Abschuss, Bild 14) |
| Grauwolf | `grauwolf/Grauwolf` | 412 | 1,9 x 3,7 x 5,8 | 9 | Kiefer-Knochen; Biss Bild 10 |
| Sporling | `sporling/Sporling` | 408 | 3,9 x 3,4 x 3,9 | 7 | Pilzhut-Knochen; Sporenstoß Bild 12 |
| Hornkeiler (Elite) | `hornkeiler/Hornkeiler` | 616 | 4,1 x 4,5 x 7,3 | 9 | Hörner, Hauer; Ansturm-Pose Bild 10 |
| Baumhexe | `baumhexe/Baumhexe` | 532 | 3,2 x 7,3 x 3,2 | 7 | schwebende Robe; Stab am rechten Arm; Zauber Bild 18 |
| Nachtkauz | `nachtkauz/Nachtkauz` | 384 | 7,7 x 3,4 x 3,1 | 6 | schwebt (Unterkante 1,8); Sturzflug Bild 11 |
| Rindenwächter | `rindenwaechter/Rindenwaechter` | 372 | 6,6 x 8,8 x 2,6 | 8 | Rindenschild am linken Arm; Schlag Bild 20 |
| Glühwisp | `gluehwisp/Gluehwisp` | 252 | 3,1 x 2,5 x 3,0 | 5 | schwebt (Unterkante 1,8); Ring-Knochen dreht sich; Schuss Bild 12 |

Dateinamen ohne Umlaute (`waldraeuber`, `rindenwaechter`, `gluehwisp`) passen zu den Schlüsseln in `data/balance/forestMonsters.json`. Hitbox und Schwebehöhe setzt der Spielcode (gameplay-programmer) nach den Maßen oben.

## 6. Boss Urahn Knorrmahd
`assets/models/bosses/knorrmahd/Knorrmahd.fbx` plus `_idle`, `_laufen`, `_angreifen`, `_sterben`, `_phasenwechsel` (Upload über JSON und `KeyframeSequence`, siehe Abschnitt 5; `Hit` bei Bild 38).
- 2 836 Dreiecke (Budget 4 000), 16 Knochen, 19,8 x 27,1 x 10,6 Studs (Armspannweite 19,8; Arena-Mindestradius 40 bleibt frei).
- Knochen: `Root`, `Hips`, `Chest`, `Head`, `Crown`, `Beard`, `ArmUp_R/L`, `ArmLow_R/L`, `LegUp_R/L`, `LegLow_R/L`, `Tendril_R/L`.
- `angreifen` (Wurzelhieb, 70 Bilder = 2,3 s): Ausholen bis Bild 30 = **1,0 s Vorwarnung** wie im Boss-Dokument, Schlag Bild 38, Rückkehr bis 70. Bodenmarkierung muss ab Bild 0 sichtbar sein.
- `phasenwechsel`: **90 Bilder = 3,0 s** Brüllen (Unverwundbarkeit), Zittern zwischen Bild 20 und 70.
- `sterben`: 75 Bilder, kippt nach hinten, bleibt liegen. `idle` 90 Bilder (Schleife), `laufen` 36 Bilder (Schleife).
- Augen leuchten: im Mesh gelb (`glow`); Neon-Teil in Studio nur, wenn der technical-artist das Mesh teilen lässt (offener Punkt 3).

## 7. Neu bauen
Aus der Projektwurzel:
```
bash tools/art/blender/build_forest.sh              # alles (Kit, 10 Gegner, Boss)
blender -b --factory-startup -P tools/art/blender/forest_kit.py -- --only Waystone,Portal
blender -b --factory-startup -P tools/art/blender/forest_enemies.py -- --only Grauwolf --no-preview
blender -b --factory-startup -P tools/art/blender/boss_knorrmahd.py -- --no-preview
blender -b --factory-startup -P tools/art/blender/forest_enemies.py -- --clips idle,laufen   # nur diese Clip-FBX
.venv/Scripts/python tools/art/blender/check_fbx.py   # alle FBX gegen manifest.json prüfen
blender -b --factory-startup -P tools/art/blender/export_anim_json.py    # Animationsdaten (JSON)
blender -b --factory-startup -P tools/art/blender/check_anim_json.py     # JSON gegen Studio-Auszug und FBX
```
Parameter nach `--`: `--only Name,Name`, `--no-preview`, `--out <Ordner>`. `--scale` gibt es nicht mehr: Es hätte die Skalierung auf die Wurzelknoten (Armature) gelegt. Ein Skript bricht mit Fehlercode ab, wenn Budget, Maße (Grundfläche/Höhe), Pivot (Unterkante, Mitte), Knochenzahl oder Knochengewichte verletzt sind oder die geschriebene FBX die Dateiprüfung nicht besteht (Einheit, Skalierung, Größe, eingebettete Textur, Pfade). `common.py` enthält Palette (`PALETTE`, nur hinten erweitern!), Mesher, Rig-/Animations-Helfer, Export, Vorschau-Render (Workbench) und Manifest.

## 8. Offene Punkte
1. **Palettentextur** statt reiner `Color3`: Freigabe durch den Menschen nötig (Abweichung von `art-style.md` Abschnitt 1). Alternative wäre ein Mesh je Farbe (mehr Instanzen).
2. **Maßprobe und Achsenrichtung** (Abschnitt 3), Texturimport und das Einlesen der Skinned-Mesh-Animationen in Studio sind nicht lokal prüfbar; bitte mit `Mushrooms.fbx`, `PlayerSpawn.fbx` und `Grauwolf` testen.
3. Augen/Glut der Gegner sind im Hauptmesh; für Neon-Wirkung bräuchte es getrennte Teile (Folgeticket, falls im Playtest gewünscht).
4. Instanzbudget: `M`-Felder (128 Dreiecke) und `H`-Felder sind je Feld eine Instanz; Messung im Playtest (Mensch).
