# Monsterverzeichnis (110 Einträge + 25 Hort-Anführer)

Alle Namen eigen (D-0007). Rolle: N Nahkampf, F Fernkampf, M Magie, U Unterstützer. **Elite** = seltener Gegner mit höherem Wert, **Boss** = Boss-Ebene.
Spalte **Brut/Entw.** für das Roaming-System (T-0007): **B** brütet am Hort/Brutstätte (Population wächst, solange der Hort besteht), **E** entwickelt sich (Jungtier -> Erwachsen -> Veteran/Anführer; stärker durch Zeit, Kämpfe und gewonnene Gebiete), **BE** beides, **–** keines (feste Spawns). Alle Stufenbereiche sind Planwerte (Ebene = Stufe), entwickelte Anführer dürfen bis +5 Stufen darüber liegen.

## 1 Wälder (Stufe 1-10)
| Name | Familie | Rolle | Stufen | Verhalten | Brut/Entw. |
|---|---|---|---|---|---|
| Dornenhase | Waldtiere | N | 1-5 | Springt Spieler an, flieht bei wenig LP. | B |
| Wurzelkriecher | Pflanzenwesen | N | 1-6 | Verharrt getarnt am Boden, greift beim Näherkommen an. | – |
| Waldräuber | Räuber | F | 2-9 | Schießt aus Deckung und wechselt die Position. | – |
| Grauwolf | Waldtiere | N | 2-8 | Jagt im Rudel und umringt Einzelne. | BE |
| Sporling | Pilzvolk | U | 3-8 | Streut Sporen (Gift), heilt Pilzverbündete. | B |
| Hornkeiler (Elite) | Waldtiere | N | 4-8 | Stürmt in gerader Linie, durchbricht Hindernisse. | BE |
| Baumhexe | Waldgeister | M | 5-9 | Beschwört Ranken, verflucht Heilung. | – |
| Nachtkauz | Waldtiere | F | 6-9 | Stößt aus der Luft herab, nachts doppelt aktiv. | B |
| Rindenwächter | Pflanzenwesen | N | 5-10 | Langsamer Tank, schützt Nachbarn mit Rinde. | – |
| Glühwisp | Waldgeister | M | 6-10 | Schwebt, schießt Lichtkugeln, lockt zu Fallen. | – |
| **Boss Urahn Knorrmahd** | Pflanzenwesen | N | 10 | Ruft Wurzeln, gebärt Adds, 3 Phasen. | – |

### Werte der Wald-Gegner (T-0023)

Daten: `data/balance/forestMonsters.json`; Regeln und Begründung: `design/systems/combat.md`; Prüfung: `tools/balance/forest_balance.py`. Stufe des Gegners = Nummer der Ebene, begrenzt auf den Stufenbereich. LP und Rohschaden aus den Formeln in `stats.md` (Elite bereits eingerechnet), Faktoren je Gegner in der Datei. XP je Kill gilt für einen gleichstufigen Spieler und enthält den auslaufenden Starterbonus (Ebene 1 bis 10, D-0021). Alle Zahlen sind Startwerte für den Playtest. Der Boss steht in `design/systems/boss-knorrmahd.md`.

| Gegner | Rolle | Stufen | Gruppe | LP (erste / letzte Stufe) | Rohschaden je Treffer | Tempo | Aggro / Angriff | Schlagabstand | XP je Kill | Respawn |
|---|---|---|---|---|---|---|---|---|---|---|
| Dornenhase | N | 1-5 | 1-2 | 27 / 56 | 7,3 / 14,0 | 14 | 18 / 5 | 1,3 s | 4 / 21 | 25 s |
| Wurzelkriecher | N | 1-6 | 1 | 39 / 91 | 10,4 / 22,4 | 10 | 10 / 6 | 1,5 s | 5 / 31 | 35 s |
| Waldräuber | F | 2-9 | 1-2 | 39 / 102 | 9,0 / 20,7 | 13 | 28 / 32 | 2,0 s | 11 / 41 | 40 s |
| Grauwolf | N | 2-8 | 2-3 | 29 / 69 | 5,1 / 10,9 | 16 | 22 / 6 | 1,2 s | 10 / 34 | 45 s |
| Sporling | U | 3-8 | 2-3 | 47 / 92 | 4,6 / 8,2 | 11 | 22 / 20 | 2,0 s | 16 / 38 | 40 s |
| Hornkeiler (Elite) | N | 4-8 | 1 | 208 / 344 | 21,1 / 32,6 | 12 | 24 / 7 | 2,0 s | 64 / 115 | 120 s |
| Baumhexe | M | 5-9 | 1 | 64 / 102 | 20,0 / 29,6 | 10 | 26 / 30 | 2,5 s | 32 / 50 | 60 s |
| Nachtkauz | F | 6-9 | 1-2 | 64 / 89 | 22,4 / 29,6 | 18 | 30 / 22 | 3,0 s | 31 / 41 | 40 s |
| Rindenwächter | N | 5-10 | 1 | 96 / 168 | 14,0 / 22,4 | 8 | 16 / 7 | 2,0 s | 39 / 66 | 60 s |
| Glühwisp | M | 6-10 | 1-2 | 55 / 84 | 17,9 / 25,6 | 10 | 26 / 30 | 2,0 s | 34 / 48 | 45 s |

Fähigkeiten (jede mit Vorwarnung von mindestens 0,6 s; Zauber sind unterbrechbar):

- **Dornenhase:** Sprung auf das Ziel (14 Studs, 0,6 s Vorwarnung, alle 10 s, Faktor 1,0); flieht einmal bei 25 % LP für 4 s und kehrt mit +10 % LP zurück.
- **Wurzelkriecher:** Getarnt bis 10 Studs; erster Schlag nach 0,6 s Auftauchen mit Faktor 1,5.
- **Waldräuber:** Schießt aus 32 Studs; wechselt alle 6 s die Position (10 Studs, bevorzugt Deckung).
- **Grauwolf:** Ruft bei Aggro das Rudel (20 Studs); Rudelmitglieder umringen das Ziel (mindestens 60° Abstand).
- **Sporling:** Sporenwolke (20 Studs, Radius 6, 0,8 s Vorwarnung, 5 s lang, je Sekunde Faktor 0,15, alle 10 s); heilt Pilzverbündete um 15 % der max. LP (Zauber 1,2 s, alle 8 s, unterbrechbar).
- **Hornkeiler (Elite):** Ansturm in gerader Linie (24 Studs, Breite 4, 1,2 s Vorwarnung, Faktor 1,3, alle 10 s), zerbricht Hindernisse, danach 2 s benommen, wenn er ein Hindernis trifft.
- **Baumhexe:** Ranken (Bodenmarkierung Radius 4, 1,5 s, Faktor 0,8, 40 % langsamer für 3 s, alle 12 s); Heilfluch (Zauber 1,0 s, Heilung −50 % für 8 s, alle 16 s, unterbrechbar).
- **Nachtkauz:** Sturzflug mit Schattenmarkierung (Radius 3, 1,0 s Vorwarnung, Faktor 1,2) alle 3 s; nachts doppelt so oft, sobald es Tag und Nacht gibt.
- **Rindenwächter:** Rüstung 6 + 6 × Stufe; Rindenschild auf Verbündete (12 Studs, 15 % ihrer max. LP für 6 s, Zauber 1,0 s, alle 12 s, unterbrechbar).
- **Glühwisp:** Lichtkugeln (langsames Geschoss, Tempo 24, ausweichbar); hält 18 Studs Abstand; Anlocken an Fallen nur, falls das Level welche hat (optional).

Ergebnis der Simulation (Krieger und Magier, Basisangriff, Spielerrüstung 0): Normalgegner fallen nach 3 bis 5 Treffern (Rindenwächter 7 bis 8, Hornkeiler 13); eine Gruppe kostet höchstens 40 % der LP (Elite 46 %). Gruppen: gleiche Aggro im Radius (Dornenhase 10, Grauwolf 20, Sporling und Waldräuber 15, Nachtkauz 15, Glühwisp 12). Fähigkeiten und deren Datenschlüssel: `combat.md`. Texte (Namen, Beschreibungen) laufen über die Lokalisierung (`enemy.<id>.name`).


## 2 Seen (Stufe 11-20)
| Name | Familie | Rolle | Stufen | Verhalten | Brut/Entw. |
|---|---|---|---|---|---|
| Uferkrebs | Krustentiere | N | 11-16 | Gräbt sich ein, packt Beine (Fessel). | B |
| Uferplünderer | Räuber | F | 12-19 | Schleudert Netze und Harpunen vom Steg. | – |
| Nebelnixe | Wassergeister | M | 13-18 | Lockt Spieler Richtung Wasser (Charm). | – |
| Tiefenaal | Fische | N | 12-18 | Greift aus dem Wasser an, zieht sich zurück. | BE |
| Gifthaube | Quallen | F | 13-18 | Treibt in Schwärmen, Giftstachel auf Distanz. | B |
| Wellenbrecher | Wasserelementare | N | 14-19 | Schlägt Wellen, stößt zurück. | – |
| Sirenenrabe | Wasservögel | U | 14-19 | Ruft Verstärkung, hetzt Schwächste. | B |
| Schlickgolem (Elite) | Golems | N | 16-20 | Zäher Tank, verlangsamt mit Schlick. | – |
| Gezeitenhexer | Wassergeister | M | 16-20 | Flutet Zonen, heilt Verbündete im Wasser. | – |
| Perlenwächter | Weichtiere | U | 15-20 | Schützt Schätze, schließt sich als Schild. | – |
| **Boss Tiefenkönigin Orvela** | Wassergeister | M | 20 | Hebt Pegel, ruft Fluten und Aale. | – |

## 3 Jungle (Stufe 21-30)
| Name | Familie | Rolle | Stufen | Verhalten | Brut/Entw. |
|---|---|---|---|---|---|
| Lianenwürger | Pflanzenwesen | N | 21-27 | Hängt von oben, würgt (Fessel). | – |
| Schneideameise | Insekten | N | 21-28 | Kommt in Schwärmen, Säure auf dem Boden. | BE |
| Pfeilunke | Amphibien | F | 22-28 | Giftpfeil-Spucke aus der Entfernung. | B |
| Schattenpuma | Raubtiere | N | 24-30 | Lauert, springt aus Deckung, flieht und kehrt zurück. | BE |
| Kreischaffe | Affenvolk | U | 21-30 | Alarmiert Gruppe, wirft Früchte. | B |
| Blütenschamane | Tahri-Volk | M | 26-30 | Pollen-Betäubung, ruft Blumenwesen. | – |
| Stammesjäger | Tahri-Volk | F | 24-30 | Wirft Speere, legt Fallen. | – |
| Webwitwe | Spinnen | F | 25-29 | Spinnt Netze, spuckt Fesselseide. | B |
| Tempelwächter-Idol | Konstrukte | N | 29-30 | Wacht an Altären, erwacht bei Berührung. | – |
| Kronenpython (Elite) | Reptilien | N | 28-30 | Würgegriff aus der Baumkrone. | E |
| **Boss Smaragdtyrann Zukhar** | Reptilien | N | 30 | Riesenechse, Sprungangriffe, ruft Affen. | – |

## 4 Sumpf (Stufe 31-40)
| Name | Familie | Rolle | Stufen | Verhalten | Brut/Entw. |
|---|---|---|---|---|---|
| Saugwurm | Würmer | N | 31-37 | Haftet an Spielern, entzieht LP. | B |
| Torfwandler | Untote | N | 32-40 | Langsam, zäh, erhebt sich neu bei Nähe zum Moor. | – |
| Trugfunke | Irrlichter | M | 33-39 | Lockt in Löcher, explodiert am Ziel. | B |
| Blähkröte | Amphibien | F | 31-37 | Bläht auf, spuckt Gift, platzt bei Tod. | B |
| Fiebermücke | Insekten | F | 33-38 | Schwärme verbreiten Fieber (Debuff). | BE |
| Schlammbeißer | Reptilien | N | 35-38 | Tauchblitz-Angriff aus dem Wasser. | E |
| Brackhexe | Moorhexen | M | 36-40 | Fluchzauber, Kessel-Feuer. | – |
| Faulstamm | Pflanzenwesen | N | 36-40 | Stationärer Tank, stößt Sporen aus. | B |
| Schilfkrieger | Mooraner | N | 34-39 | Hinterhalt aus dem Schilf, wirft Netze. | – |
| Pestbalg (Elite) | Seuchenwesen | U | 36-40 | Verseucht Zonen, stärkt Untote. | E |
| **Boss Morastmutter Brogga** | Seuchenwesen | M | 40 | Fluten Gift, gebärt Egel. | – |

## 5 Berge (Stufe 41-50)
| Name | Familie | Rolle | Stufen | Verhalten | Brut/Entw. |
|---|---|---|---|---|---|
| Felsbock | Bergtiere | N | 41-48 | Rammt, sucht Absturzkanten. | B |
| Geröllkoloss | Golems | N | 42-47 | Langsam, lässt Steine fallen. | – |
| Klippenadler | Greifvögel | F | 43-50 | Sturzflug, wirft Steine. | BE |
| Stollenräuber | Räuber | F | 44-49 | Verschanzt sich in Stollen, nutzt Sprengsätze. | – |
| Sturmschwinge | Drachenartige | M | 47-50 | Kleiner Drache, Windstöße. | BE |
| Gipfelhüne (Elite) | Riesen | N | 49 | Wirft Felsen, stampft. | E |
| Donnerfunke | Gewitterwesen | M | 46-47 | Blitzkugeln, lädt Metallrüstung auf. | – |
| Eisenbär | Bergtiere | N | 42-48 | Tanklastiger Rudelbär, brüllt für Wut-Buff. | BE |
| Grathexe | Harpyien | F | 43-50 | Kreischt (Betäubung), greift Einzelne. | B |
| Erzkäfer | Insekten | U | 44-47 | Gepanzert, schützt Käfer-Kolonie. | B |
| **Boss Gipfelwyrm Vhaldrak** | Drachenartige | M | 50 | Flug- und Bodenphasen, Windbrand. | – |

## 6 Schnee (Stufe 51-60)
| Name | Familie | Rolle | Stufen | Verhalten | Brut/Entw. |
|---|---|---|---|---|---|
| Rauhreifwolf | Frostwölfe | N | 51-58 | Rudeljäger, heult und ruft Verstärkung. | BE |
| Firnschrat (Elite) | Zotteltiere | N | 58 | Wuchtiger Einzelgänger, Schneewurf. | E |
| Frostblock | Eisgolems | N | 56-60 | Hart, langsam, erwacht aus Eisbrocken. | B |
| Zottelkoloss | Zotteltiere | N | 55 | Herdentank, stampft Boden (Betäubung). | BE |
| Frostjäger | Eisjäger | F | 51-60 | Eisbogen, verlangsamt. | – |
| Frostweberin | Eisgeister | M | 57-60 | Webt Eisgitter, friert Ziele ein. | – |
| Spaltenlauerer | Eiswesen | F | 53-56 | Lauert in Spalten, zieht in die Tiefe. | – |
| Gefrorener Wächter | Untote | N | 59-60 | Hält Tore, bewegt sich erst bei Angriff. | – |
| Wehenwisp | Eisgeister | U | 54-60 | Verstärkt Blizzard, versteckt Gegner. | – |
| Eiswurm | Würmer | N | 52-58 | Bricht aus dem Eis, Biss mit Kälte-Debuff. | B |
| **Boss Frostmatriarchin Hrelda** | Eisgeister | M | 60 | Friert Arena, ruft Frostwölfe. | – |

## 7 Wüste & Ruinen (Stufe 61-70)
| Name | Familie | Rolle | Stufen | Verhalten | Brut/Entw. |
|---|---|---|---|---|---|
| Glutstachler | Insekten | N | 61-68 | Skorpion, Gift-Stich, gräbt sich ein. | BE |
| Dünenwurm | Würmer | N | 62-68 | Greift von unten, zieht Sand mit. | E |
| Bandwandler | Untote | N | 66-70 | Mumie, bandet Ziele (Fessel). | B |
| Gräberschakal | Wüstentiere | N | 61-66 | Rudel, plündert Gefallene. | BE |
| Staubweber | Sandmagier | M | 64-65 | Sandwände, Blendung. | – |
| Ruinenautomat | Konstrukte | F | 67-69 | Strahlt auf Linie, wiederherstellbar. | – |
| Glutgeist | Elementare | M | 65-69 | Fata-Morgana-Täuschung, Feuerbälle. | – |
| Schwärmkäfer | Insekten | N | 64-68 | Fliegen in Massen, fressen Rüstung. | B |
| Dünenreiter (Elite) | Nomaden | N | 63-64 | Reitet Echse, Stürme in Linie. | E |
| Grabpriester | Untote | U | 66-70 | Beschwört Untote, heilt sie. | B |
| **Boss Der Verdorrte Herrscher Khem-Sarat** | Untote | M | 70 | Ruft Sand, beschwört Wächter, 3 Phasen. | – |

## 8 Höhlen (Stufe 71-80)
| Name | Familie | Rolle | Stufen | Verhalten | Brut/Entw. |
|---|---|---|---|---|---|
| Schreiflügler | Fledertiere | F | 71-80 | Schreit (Betäubung), Sturzflug. | BE |
| Kalkkriecher | Steinwesen | N | 71-76 | Tropft von Decken, langsam, zäh. | B |
| Leuchtmade | Insekten | U | 71-75 | Leuchtet, blendet, lockt Gegner. | B |
| Blindmolch | Amphibien | N | 72-79 | Reagiert auf Geräusch, schnelle Bisse. | E |
| Sporenfürst (Elite) | Pilzwesen | U | 75-79 | Befällt Gegner, beschwört Sporlinge. | BE |
| Grubenräuber | Räuber | F | 73-78 | Legt Fallen, schießt aus Nischen. | – |
| Edelsteinwächter | Golems | N | 76-78 | Kristallrüstung, reflektiert Zauber. | – |
| Magmaschnecke | Elementare | F | 78 | Spuckt Lava, hinterlässt Glutspur. | B |
| Schattenschleicher | Schattenwesen | N | 75-80 | Unsichtbar im Dunkeln, greift von hinten an. | E |
| Hallgeist | Echogeister | M | 73-80 | Echoruf wiederholt Zauber verzögert. | – |
| **Boss Dunkelmutter Zhul** | Schattenwesen | M | 80 | Löscht Lichter, brütet Schatten. | – |

## 9 Himmel (Stufe 81-90)
| Name | Familie | Rolle | Stufen | Verhalten | Brut/Entw. |
|---|---|---|---|---|---|
| Windschwinge | Windvögel | N | 81-88 | Stößt Spieler von Plattformen. | B |
| Sturmgeier | Windvögel | F | 82-88 | Kreist, wirft Federn, trägt Beute. | BE |
| Donnervogel | Gewitterwesen | M | 84-90 | Blitzschlag auf Ziele, Flügeldonner. | E |
| Wolkenwandler | Geister | U | 82-90 | Verbirgt Gegner in Nebel, heilt. | – |
| Himmelsritter | Himmelswächter | N | 83-89 | Disziplinierter Schildträger, Formationen. | – |
| Sternenwächter | Konstrukte | F | 87-89 | Sternenstrahlen, Bewacht Türme. | – |
| Lichtprediger | Lichtwesen | U | 85-89 | Segnet Verbündete, blendet Gegner. | – |
| Gewitterbalg (Elite) | Gewitterwesen | F | 84-90 | Treibende Wolke, lädt Gebiet elektrisch auf. | E |
| Mondfalter | Falter | U | 81-88 | Staubwolke senkt Sicht, Raupen entwickeln sich. | BE |
| Himmelsgolem | Golems | N | 86-89 | Gärtner-Konstrukt, hebt Spieler, schleudert. | – |
| **Boss Windfürst Thalassar** | Windvögel | M | 90 | Wind- und Blitzphasen, wirft Spieler. | – |

## 10 Hölle (Stufe 91-100)
| Name | Familie | Rolle | Stufen | Verhalten | Brut/Entw. |
|---|---|---|---|---|---|
| Funkenteufel | Teufelswesen | M | 91-100 | Kleine, flinke Feuerwerfer, teleportieren kurz. | B |
| Aschenhund | Aschetiere | N | 92-97 | Rudeljäger, hinterlässt Brandspur. | BE |
| Schwurbrecher | Untote | N | 94-96 | Verdammter Krieger, ruft frühere Gefährten. | E |
| Lavaschlund | Feuerelementare | F | 93-97 | Speit Lava, fließt über Boden. | B |
| Seelenschinder | Seelenwesen | U | 94-99 | Saugt Mana, stärkt Teufel mit Seelen. | BE |
| Knochenschnitter | Untote | N | 94-100 | Sensenkämpfer, schnelle Flächenhiebe. | B |
| Höllenschmied (Elite) | Teufelswesen | N | 93-99 | Schmiedet Waffen auf dem Feld, rüstet Gegner. | E |
| Schwefelgeier | Aschetiere | F | 92-98 | Kreist, speit Schwefelwolken. | B |
| Pechdämon | Teufelswesen | M | 96-99 | Pechwurf, Feuerexplosion auf Pech. | – |
| Kettenwärter | Teufelswesen | N | 95-100 | Zieht Spieler mit Ketten heran, Betäubung. | E |
| **Boss Aschefürst Vorthrax** | Teufelswesen | M | 100 | 4 Phasen, kombiniert alle Gefahren der Welt. | – |

## Roaming-Hinweise (für T-0007)
- **Brutstätten (Hort):** Alle Ebenen mit "Hort" in den Themenlisten; Monster mit B/BE erzeugen dort Nachwuchs. Gildenaufträge reduzieren oder räumen Horte; Bevölkerung sinkt, Stadt-Angriffsrisiko sinkt.
- **Entwicklung (E):** Stufen steigen durch Zeit und gewonnene Kämpfe (Plan: bis +5 über Grundstufe; Anführer mit Namen).
- **Angriffsevents auf Städte:** je Thema die Leitfamilien der Boss-Nähe (z. B. Rauhreifwölfe auf Rauhfrost, Funkenteufel und Knochenschnitter auf Letzter Funke).
- Bosse sind Einzelfälle (kein Roaming). Themen-Bosse (x0) sind Gatekeeper, siehe `world-plan.md`.

## Eroberung: Boss-Horte in Dörfern (D-0008)

**Regeln (Welt-Sicht, Zahlen beim game-designer in `design/systems/stats.md`):**
- Nur Dörfer sind eroberbar; Hauptstädte (Ebene x1) nie dauerhaft. Eine Familie kann erobern, wenn sie **B** oder **BE/E** hat (brütet oder entwickelt sich) und in der Tabelle unten steht.
- Erobert eine Familie ein Dorf, entsteht ein **Boss-Hort** mit einem **benannten Anführer** dieser Familie (+5 Stufen über der Dorfebene, siehe Entwicklungsregel). Die Dienste des Dorfes (Gilden-Aushang, Händler, Rast) sind gesperrt, Brut und Patrouillen der Familie nehmen auf der Ebene und den Nachbarebenen zu.
- **Fraktionsentwicklung:** Jede Eroberung stärkt die Familie dieses Themas (neue Stufe der Fraktion: Eroberer -> Kriegsbande -> Reich). Eine entwickelte Fraktion kann weitere Dörfer des Themas erobern, nie die Hauptstadt (nur Angriffsevents). Schwellen und Dauer: game-designer.
- **Rückeroberung:** Anführer besiegen; das Dorf kehrt zurück, die Fraktion fällt auf ihre Anfangsstufe zurück. Nach dem Sieg bleibt der Anführer eine Weile weg (Respawn-Zeit: game-designer). Gruppe empfohlen; Werte skalieren mit der Gruppengröße.
- Hort-Anführer lassen **keine Unikate** fallen, nur **Kernsplitter** (3 je Teilnehmer) und mit 25 % Chance einen **Monsterkern** (`design/systems/stats.md`, `conquest.md`, `crafting.md`). Unikate gibt es nur von den Themen-Bossen (Ebene x0).
- Gilde: Aufträge „Dorf zurückerobern“, „Vorboten abwehren“, „Aufklärung“ je Hauptstadt (siehe `world-plan.md`).

### 1 Wälder

| Dorf (Ebene) | Familie | Hort-Anführer | Fähigkeiten | Zustand des Dorfes im Hort |
|---|---|---|---|---|
| Moosbruck (3) | Pilzvolk (Sporling) | **Sporenmutter Ilzwe** | Streut Sporenwolken, ruft Sporlinge nach | Das Dorf erstickt unter Sporenwolken, Fruchtkörper wachsen aus den Hütten. |
| Eulenhalt (8) | Waldtiere (Grauwolf) | **Rudelherr Scharfzahn** | Ruft Rudel, springt in Phasen aus der Deckung | Die Stege sind zerbissen, Knochen und Fellnester in den Baumhäusern. |

### 2 Seen

| Dorf (Ebene) | Familie | Hort-Anführer | Fähigkeiten | Zustand des Dorfes im Hort |
|---|---|---|---|---|
| Schilfhain (13) | Fische (Tiefenaal) | **Aalbaron Glitschmar** | Greift aus dem Wasser an, flutet Stege | Die Inseln versinken halb, Aale kreisen unter den Stegen. |
| Lotushalt (16) | Quallen (Gifthaube) | **Schirmkönig Pallowen** | Gifthauben-Schwarm als Schild, Gift-Zonen | Gift treibt über den Teich, leuchtende Quallen hängen in den Lauben. |
| Mondsteg (18) | Wasservögel (Sirenenrabe) | **Rufmeisterin Kreischhild** | Ruft Rabenschwärme, hetzt den Schwächsten | Krächzende Raben auf jedem Pfahl, die Laternen sind erloschen. |

### 3 Jungle

| Dorf (Ebene) | Familie | Hort-Anführer | Fähigkeiten | Zustand des Dorfes im Hort |
|---|---|---|---|---|
| Lianenrast (22) | Insekten (Schneideameise) | **Sägekönigin Ssirrka** | Säure-Spuren, Ameisenwellen aus Tunneln | Ameisenstraßen durchziehen das Dorf, die Hütten sind durchfressen. |
| Terrassenhalt (24) | Affenvolk (Kreischaffe) | **Affenhäuptling Brülltok** | Brüllruf (Gruppen-Buff), wirft Früchte und Fässer | Plünderer-Trommeln hallen, Beute türmt sich auf den Terrassen. |
| Blütenwacht (26) | Spinnen (Webwitwe) | **Fadenmutter Nixel** | Webt Fessel-Netze, ruft Jungspinnen | Seidenfäden überspannen alle Wege, Kokons hängen in den Blüten. |

### 4 Sumpf

| Dorf (Ebene) | Familie | Hort-Anführer | Fähigkeiten | Zustand des Dorfes im Hort |
|---|---|---|---|---|
| Torfstieg (32) | Würmer (Saugwurm) | **Egelfürst Sauggrum** | Haftet, entzieht LP, ruft Egel | Die Pfade sind rutschig, Saugwürmer winden sich in den Hütten. |
| Reusenau (37) | Reptilien (Schlammbeißer) | **Panzerbeißer Grubbak** | Tauchblitz-Angriffe, wirft Spieler ins Wasser | Reusen sind zerschlagen, im Wasser lauern Schatten. |

### 5 Berge

| Dorf (Ebene) | Familie | Hort-Anführer | Fähigkeiten | Zustand des Dorfes im Hort |
|---|---|---|---|---|
| Steinwacht (42) | Bergtiere (Eisenbär) | **Bärenfürst Granitzahn** | Brüllen (Wut-Buff), Rammangriffe | Barrikaden sind zerrissen, Bärenhöhlen in den Wachhäusern. |
| Windhalm (47) | Drachenartige (Sturmschwinge) | **Sturmmutter Vilnara** | Windstöße, Sturzflüge, ruft Jungdrachen | Windräder drehen leer, Drachenhorste auf den Dächern. |

### 6 Schnee

| Dorf (Ebene) | Familie | Hort-Anführer | Fähigkeiten | Zustand des Dorfes im Hort |
|---|---|---|---|---|
| Rauchfang (53) | Frostwölfe (Rauhreifwolf) | **Eiswölfin Skarrva** | Heulen ruft Rudel, Frostbiss | Das Feuer ist erloschen, Eis überzieht die Hütten, Heulen aus allen Gassen. |
| Tauspalt (56) | Würmer (Eiswurm) | **Wurmkönig Glatzmor** | Bricht aus dem Eis, Kälte-Debuff | Das Eis ist zersprungen, Wurmgänge durchziehen den Dorfplatz. |

### 7 Wüste & Ruinen

| Dorf (Ebene) | Familie | Hort-Anführer | Fähigkeiten | Zustand des Dorfes im Hort |
|---|---|---|---|---|
| Dornbrunn (64) | Wüstentiere (Gräberschakal) | **Schakalkhan Rasrokh** | Rudelbefehle, plündert Gefallene | Der Brunnen ist versiegt, Plünderbanner wehen auf den Zelten. |
| Kupferhof (67) | Insekten (Glutstachler) | **Stachelkönig Ssharak** | Gift-Stiche, gräbt sich ein, Stachelsalven | Skorpionnester in den Werkstätten, Funken statt Hammerklang. |
| Sonnenwacht (69) | Untote (Grabpriester) | **Grabpriesterin Ommeth** | Beschwört Untote, heilt sie, Sandwellen | Die Spiegel zeigen Schatten, Binden hängen aus allen Fenstern. |

### 8 Höhlen

| Dorf (Ebene) | Familie | Hort-Anführer | Fähigkeiten | Zustand des Dorfes im Hort |
|---|---|---|---|---|
| Tropfenheim (72) | Fledertiere (Schreiflügler) | **Schlotmatriarchin Kriichel** | Schreie (Betäubung), Luftangriffe, ruft Kolonie | Das Dorf hängt voller Fledermäuse, Guano und Schreie. |
| Steinschlund (74) | Amphibien (Blindmolch) | **Molchfürst Blubbrok** | Reagiert auf Geräusche, schnelle Bisse, Schlammwellen | Der Anleger ist zerfressen, im Wasser regt sich etwas Riesiges. |
| Glimmerhain (77) | Schattenwesen (Schattenschleicher) | **Dunkelvogt Ssevar** | Löscht Lichter, greift aus dem Dunkel | Alle Kristalle sind erloschen, die Dunkelheit selbst scheint zu atmen. |

### 9 Himmel

| Dorf (Ebene) | Familie | Hort-Anführer | Fähigkeiten | Zustand des Dorfes im Hort |
|---|---|---|---|---|
| Federsteig (82) | Windvögel (Windschwinge) | **Horstherr Kaldwing** | Stößt von Plattformen, ruft Schwingen | Die Inseln sind kahl, riesige Nester auf den Hütten. |
| Blitzwarte (84) | Gewitterwesen (Donnervogel) | **Donnerkönigin Zerrelle** | Blitzschlag, Flügeldonner | Die Blitzmasten sind geschmolzen, Donner rollt ununterbrochen. |
| Sterngarten (87) | Falter (Mondfalter) | **Falterkaiserin Selvira** | Staubwolken, ruft Raupen und Falter | Staub liegt dick über den Beeten, Kokons hängen in der Warte. |

### 10 Hölle

| Dorf (Ebene) | Familie | Hort-Anführer | Fähigkeiten | Zustand des Dorfes im Hort |
|---|---|---|---|---|
| Glutwacht (93) | Teufelswesen (Funkenteufel) | **Funkenbaron Zischkar** | Teleportiert, Feuerwürfe, ruft Funken | Das Fort glimmt rot, Funkenteufel lachen auf den Zinnen. |
| Kettenrast (98) | Teufelswesen (Kettenwärter) | **Zuchtmeister Karrgoth** | Zieht mit Ketten heran, Betäubung, ruft Wärter | Ketten hängen von allen Dächern, Gefangene in den Käfigen. |

Hort-Anführer sind Einzelfälle mit Namen und Boss-Verhalten; sie zählen nicht zu den 110 Einträgen. Erobert-Zustand ist Weltzustand (serverübergreifend).
