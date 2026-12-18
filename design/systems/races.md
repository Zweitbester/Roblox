# System: Rassen

> Ticket T-0005, angepasst in T-0008 · Stand 2026-12-18 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: R-0001, Auslegung D-0007 (klassische Fantasy-Archetypen, eigene Namen, Zahlen und Texte), D-0008 Punkt 3 (Rassen als Zubehör am eigenen Avatar)
> Werte: `data/balance/races.json` (T-0009)

## Ziel / Spielgefühl
- Die Rasse ist die erste Entscheidung und soll in 10 Sekunden verständlich sein: ein Bild, ein Satz, zwei Merkmale.
- Rassen geben einen **Startvorteil**, keinen Zwang. Jede Rasse kann jede Klasse spielen; die Empfehlung ist nur ein Hinweis.
- Unterschiede spürt man in Situationen (Höhlen, Kälte, Feuer, Handel), nicht in reinen Zahlenvorteilen.

## Regeln
1. Jeder Charakter wählt bei der Erstellung genau eine Rasse.
2. Attributboni werden einmalig auf die Grundwerte (10 je Attribut, siehe `stats.md`) addiert. Summe der Boni: **+5** je Rasse (Mensch: +1 auf alle sechs = +6, dafür schwächere Merkmale).
3. Kein Rassenmerkmal verändert **Sprunghöhe, Laufgrundtempo oder Größe der Trefferfläche**. Grund: Level-Design (Stufen, Podeste) und faire Trefferabfrage hängen davon ab.
4. Rassenmerkmale sind passiv. Einzige Ausnahme ist der Rassen-Skill der Sarn; er belegt wie jeder aktive Skill einen der 6 Skill-Slots (siehe `skills.md`).
5. Rassenwechsel: einmal kostenlos bis Stufe 10, danach über einen seltenen Gegenstand aus dem Spiel (Kein Kaufangebot festgelegt – Monetarisierung entscheidet der Mensch).
6. Darstellung (D-0008): Die Rasse wird als **Zubehör am eigenen Roblox-Avatar** gezeigt (z. B. Ohren, Hörner, Schuppen, Hautmuster, leuchtende Augen), keine eigenen Rassenmodelle. Das Zubehör ändert die Trefferfläche nicht (Regel 3); Größe und Proportionen des Avatars bleiben, wie der Spieler sie gewählt hat.

## Die 12 Rassen

Abkürzungen: STÄ Stärke, GES Geschick, KON Konstitution, INT Intelligenz, WEI Weisheit, CHA Charisma.

| # | Rasse | Kurzbeschreibung | Boni | Merkmal 1 | Merkmal 2 | Empfohlene Klassen |
|---|---|---|---|---|---|---|
| 1 | Mensch | Anpassungsfähig, in allen Städten zu Hause | +1 auf alle | **Vielseitig:** +1 Skillpunkt je 20 Stufen (max. +5) | **Lernwillig:** Aneignung von Klassen/Skills per Buch oder Training +10 % schneller | alle |
| 2 | Elf | Schlank, langlebig, mit feinen Sinnen | GES +2, INT +2, WEI +1 | **Feine Sinne:** Aufdeckradius im Fog of War +20 % | **Leiser Schritt:** Wahrnehmungsradius von Gegnern −15 % | Jäger, Magier, Druide |
| 3 | Zwerg | Stämmiges Bergvolk, Meister von Erz und Stein | STÄ +2, KON +2, WEI +1 | **Zäh:** Giftschaden −25 % | **Erzgespür:** 15 % Chance auf +1 Erz beim Abbau | Krieger, Kleriker, Faustkämpfer |
| 4 | Halbling | Klein, flink, mit erstaunlichem Glück | GES +2, CHA +2, KON +1 | **Glückspilz:** alle 300 s wird ein feindlicher Treffer zum Streiftreffer (30 % Schaden) | **Genügsam:** Nahrungs- und Trankwirkungen halten 30 % länger | Schurke, Barde, Jäger |
| 5 | Gnom | Neugierige Tüftler mit wachem Verstand | INT +2, GES +2, KON +1 | **Tüftler:** Trefferzonen in Crafting-Minispielen +10 % breiter | **Zauberfest:** magischer Schaden −10 % | Magier, Bolzenschütze, Barde |
| 6 | Ork | Kräftiges Kriegervolk mit eisernem Willen | STÄ +3, KON +2 | **Unbeugsam:** einmal alle 180 s überlebt man einen tödlichen Treffer mit 1 LP | **Kampfrausch:** +10 % Schaden unter 30 % LP | Berserker, Krieger, Faustkämpfer |
| 7 | Halbelf | Zwischen zwei Völkern, geschickt im Umgang mit beiden | CHA +2, GES +1, INT +1, WEI +1 | **Zwei Wege:** Passivwirkung der Nebenklasse 60 % statt 50 % | **Vermittler:** Ruf bei Städten und Gilden +10 % | Barde, Kleriker, Kombinationsklassen |
| 8 | Sarn | Geschupptes Volk aus den Glutbergen, stolz und standhaft | STÄ +2, KON +2, CHA +1 | **Glutatem (Rassen-Skill):** Feuerkegel 10 Studs, Schaden 2,0 × Basisangriff, Abklingzeit 60 s | **Schuppenhaut:** Rüstung +10 % | Krieger, Berserker, Kleriker |
| 9 | Aschgeborene | Menschenähnlich, Haut mit glimmenden Adern, Erbe eines alten Feuerpakts | INT +2, CHA +2, GES +1 | **Feuerfest:** Feuerschaden −30 % | **Glutblick:** Sichtradius in Dunkelheit (Höhlen, Nacht) +50 % | Magier, Barde, Schurke |
| 10 | Lumari | Ruhiges Volk mit leuchtenden Augen, dem Himmel verbunden | WEI +2, CHA +2, KON +1 | **Lichtbringer:** Heilung auf andere +10 % | **Sanfter Fall:** Fallschaden −50 % | Kleriker, Druide, Barde |
| 11 | Steinhünen | Hünenhafte Bergbewohner, ruhig und unerschütterlich | STÄ +2, KON +3 | **Bergblut:** Kälteschaden −30 %, immun gegen Höhenkälte (Berge/Schnee) | **Lastträger:** Traglast +25 % | Krieger, Faustkämpfer, Berserker |
| 12 | Felari | Katzenhaftes Volk, wendig und neugierig | GES +3, WEI +1, CHA +1 | **Katzenlandung:** kein Fallschaden bis zur doppelten Normalhöhe | **Spurt:** alle 20 s für 3 s +30 % Lauftempo (automatisch beim Sprinten) | Schurke, Jäger, Faustkämpfer |

Hinweis zur Eigenständigkeit (D-0007): Mensch, Elf, Zwerg, Halbling, Gnom, Ork und Halbelf sind allgemeine Fantasy-Begriffe. Sarn, Aschgeborene, Lumari, Steinhünen und Felari sind eigene Namen und eigene Beschreibungen; keine Texte, Werte oder Merkmale aus Regelwerken übernommen.

## Abdeckung der Themen (Prüfung: jede Rasse hat einen „Glanzmoment“)

| Thema (T-0006) | Rassen mit Vorteil |
|---|---|
| Wälder, Jungle | Elf, Felari |
| Seen, Sumpf | Zwerg (Gift), Halbling |
| Berge, Schnee | Steinhünen, Zwerg |
| Wüste & Ruinen | Mensch, Halbelf (Handel/Ruf) |
| Höhlen | Aschgeborene, Zwerg |
| Himmel | Lumari, Felari (Fallschaden) |
| Hölle | Aschgeborene, Sarn |

## Zustände
- `Erstellung` → `Gewählt` (fest) → optional `Wechsel` (einmal frei bis Stufe 10, danach nur mit Gegenstand).

## Eingaben
- Rassenwahl im Erstellungsbildschirm: Karussell mit Antippen/Klicken/Gamepad links-rechts + A. Vorschau zeigt Boni und beide Merkmale als Symbol + Kurztext (Text aus Lokalisierungstabelle).

## Server / Client
- Server: speichert Rasse im Spielerdatensatz, rechnet Boni und Merkmale in alle Werte ein, prüft Wechselbedingungen.
- Client: nur Anzeige und Auswahl-Anfrage (`RaceSelect(raceId)`), Server prüft gültige ID und Zustand `Erstellung`.

## Randfälle
- Spieler verlässt das Spiel während der Erstellung: kein Datensatz gespeichert, Erstellung beginnt neu.
- Unbeugsam (Ork) und Glückspilz (Halbling): Abklingzeit läuft serverseitig nach Serverzeit; bei Serverwechsel wird sie mitgespeichert (Restzeit), damit Server-Hopping nichts bringt.
- Avatar mit eigenem Zubehör an derselben Stelle (z. B. Hut über Rassen-Ohren): Rassen-Zubehör hat Vorrang an seinem Befestigungspunkt; was nicht passt, wird ausgeblendet, nie entfernt. Spieler kann einzelnes Rassen-Zubehör in den Einstellungen ausblenden (nur Aussehen, Boni bleiben).

## Feedback
- Merkmal löst aus: kurzes Symbol über dem Lebensbalken + Ton; passive Boni im Charakterfenster mit Herkunft „Rasse“.

## Akzeptanzkriterien
- [ ] Genau 12 Rassen, jede mit Bonus-Summe +5 (Mensch +6) und 2 Merkmalen
- [ ] Kein Merkmal ändert Sprunghöhe, Grundtempo oder Trefferfläche
- [ ] Jede Rasse hat mindestens ein Thema mit Vorteil (Tabelle oben)
- [ ] Alle Werte stehen nach Umsetzung in `data/balance/races.json`, nicht im Code

## Offene Fragen an den Menschen
1. Sind die fünf eigenen Rassennamen (Sarn, Aschgeborene, Lumari, Steinhünen, Felari) in Ordnung oder gewünscht anders?
2. Soll es einen Rassenwechsel nach Stufe 10 überhaupt geben?
