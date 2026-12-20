# System: Klassen-Skills (Zahlen)

> Ticket T-0011 · Stand 2026-12-18 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: `classes.md` (Klassen, Rang, Slots), `skills.md` (Zweige, Slots, Kontrolleffekte, Steuerung), `stats.md` (Schadensformel)
> Werte: `data/balance/classSkills.json` (Skill-Zahlen), `data/balance/classes.json` (Zuordnung `skills`, `ownSkills`, Kombinationswerte)

## Ziel / Spielgefühl
- Jede Klasse fühlt sich mit ihrem **Kennzeichen-Skill** ab Rang 1 sofort anders an; Rang 3, 6 und 10 bringen spürbare Neuerungen.
- Klassen-Skills sind kleine, klare Bausteine (ein Effekt, eine Taste), damit Kombinationsklassen mit acht und mehr Skills nicht überfordern: Es gelten weiter **höchstens 6 aktive Slots** (`skills.md`).
- Seltenere Klassen machen mehr Wirkung je Skill (Seltenheitsfaktor), aber nie ein neues Grundprinzip.

Pillar-Bezug (vorläufig): Eigener Weg (Klassen-Sammlung), Gemeinsam (Gruppen-Skills der Unterstützer).

## Regeln
1. **Je Klasse 4 Klassen-Skills**, frei bei Klassenrang 1 / 3 / 6 / 10 (`classes.md` Regel 4). Klassen-Skills steigen **wie Zweig-Skills im Rang durch Einsatz** (D-0027; Rang 1 bis 10, Obergrenze 10 Hauptklasse, 5 Nebenklasse und Fremd-Skill): `classSkills.json` enthält die Werte von Rang 1, der Hauptwert wächst mit dem Rang um 4 % je Zahlenrang (`skills.json` → `rankUse.classSkills`), dazu schalten die Rang-Boni (`skillBonuses.json`) besondere Wirkungen frei (`skills.md`). Die Stärke wächst außerdem über das Attribut des Zweigs (`stats.md`: Skillfaktor × Attributbonus). Passive Klassen-Skills haben keine Ränge. Das Balance-Budget unten gilt für Rang 1; höhere Ränge liegen bewusst darüber (Rang 10: +26 % Hauptwert plus Boni).
2. **Ressource und Attribut** folgen dem Zweig (`branch`): Nahkampf = Wut, Fernkampf = Energie, Magie = Mana (D-0026; `skills.md`) (Grundkosten × (1 + L/10), `skills.md`). Heilung nutzt WEI, sonst das Attribut des Zweigs.
3. **Grundklassen** haben 4 eigene Skills (Rang 1 = Kennzeichen-Skill aus `classes.md`).
4. **Pfadklassen** (ungewöhnlich, selten) übernehmen **Rang 1 und 3** ihrer Grundklasse und haben **2 eigene Skills** für Rang 6 und 10. Die Klasse der Grundklasse bleibt eine eigene Klasse in der Sammlung; ihre Rang-6/10-Skills gehören nur ihr.
5. **Kombinationsklassen** erhalten **alle Skills ihrer beiden Eingänge ab Rang 1** (die Eingänge waren auf Rang 10, das Können geht nicht verloren) plus **2 eigene** (Rang 1 und Rang 10). Da nur 6 Slots gelten, wählt der Spieler.
6. **Legendäre Klassen** haben 4 eigene Skills (Rang 1/3/6/10) und eine Aura (nur Aussehen, keine Werte).
7. **Nebenklasse:** bis zu 2 Klassen-Skills in Slots (`classes.md`); sie zählen zu den 6 Slots.
8. **Kontrolleffekte** (Betäubung, Festhalten, Verlangsamung, Zurückstoßen, Heranziehen) folgen `skills.md` (Elite halbe Dauer; Boss immun gegen Festhalten/Betäuben, Verlangsamung halbiert). Zusätzlich: Zurückstoßen wirkt bei Elite zu 50 %, bei Bossen nicht; Spott wirkt bei Bossen mit halber Dauer.
9. **Überleben-Effekte** (`surviveLethalOnce`): Das Ziel überlebt den nächsten tödlichen Treffer mit 1 LP; wirkt nicht gegen Todeszauber-Mechaniken, die in einem Boss-Fahrplan ausdrücklich als „nicht verhinderbar“ stehen (Level-/Boss-Design).

## Wirkungsbausteine (Vokabular für Programmierer)

| Art (`kind`) | Bedeutung | wichtige Felder |
|---|---|---|
| `strike` | Einzeltreffer(-folge) auf ein Ziel | `factor`, `hits`, `rangeStuds`, `dotTicks` + `dotFactor` (Schaden über Zeit), `dashStuds`, `knockbackStuds`, `pullStuds`, `stunSeconds`, `rootSeconds`, `slow`, `armorBreak` |
| `area` | Schaden je Ziel in einer Fläche (`radiusStuds`) oder Form (`shape` = `cone` oder `line`, `lengthStuds`, `coneDegrees`) | `factor` (je Ziel und Treffer), `hits`, `durationSeconds` |
| `zone` | Bodenfläche mit Dauer | `radiusStuds`, `durationSeconds`, `factor` + `hits`, `slow`, `rootSeconds` |
| `trap` | Falle: wartet, löst einmal aus | `factor`, `radiusStuds`, `lifetimeSeconds`, `maxActive`, `mines` |
| `summon` | Begleiter, Geschütz, Trugbild | `factor` je Angriff, `hits` (gesamt), `lifetimeSeconds`, `attackIntervalSeconds`, `maxActive` |
| `heal` | Heilung | `factor` (je Ziel, gesamt), `healFractionOfMaxHp`, `target` (`self`, `ally`, `group`) |
| `cleanse` | Entfernt Schaden über Zeit/Verlangsamung, heilt | `factor` |
| `shield` | Schild | `absorbFractionOfCasterMaxHp` oder `absorbFractionOfTargetMaxHp`, `durationSeconds` |
| `buff` / `debuff` | Wertänderung auf Zeit | `effect`, `value`, `durationSeconds`, `target`, `radiusStuds`, `extra` |
| `taunt` | Spott | `radiusStuds`, `durationSeconds`, `bossDurationFactor` |
| `mobility` | Versetzen | `teleportStuds`, `teleportBehindStuds`, `nextHitCrit` |
| `reveal` | Zeigt Gegner/Fährten | `radiusStuds`, `durationSeconds` |
| `utility` | sonstige Fähigkeit (Verbergen, Mana) | `effect`, `durationSeconds` |
| `duel` | Ein Gegner wird markiert | `damageDealtToTarget`, `damageTakenFromTarget`, `durationSeconds` |
| `ward` | Schutz vor tödlichem Treffer | `effect = surviveLethalOnce`, `durationSeconds` |
| `passive` | immer aktiv, kein Slot, keine Kosten | je Skill |

`factor` ist wie überall der Skillfaktor der Schadensformel (`stats.md`); der Basisangriff hat Faktor 1,0.

## Balance-Budget (Formeln, geprüft in `tools/balance/check_balance_data.py`)

Damit 132 Skills vergleichbar bleiben, gilt ein einfaches Budget (Werte in `classSkills.json` → `budget`):

| Größe | Formel |
|---|---|
| Einzelziel-Schaden (`strike`, `summon`) | `B = 1,5 + 0,09 × Abklingzeit` (Summe aus `factor × hits` und `dotTicks × dotFactor`) |
| Flächen-Schaden je Ziel (`area`, `zone`, `trap`) | `B × 0,55` |
| Heilung je Ziel (`heal`, `cleanse`) | `H = 1,4 + 0,05 × Abklingzeit` |
| Obergrenze | `Budget × 1,3 × Seltenheitsfaktor` |
| Untergrenze | `Budget × 0,75` (mit Zusatzeffekt wie Betäuben, Heranziehen, Rüstung aufreißen: `× 0,35`) |
| Seltenheitsfaktor | gewöhnlich 1,0 · ungewöhnlich 1,1 · selten 1,2 · episch 1,3 · legendär 1,5 |
| Buff/Debuff | Wert × Dauer / Abklingzeit ≤ `0,07 × Seltenheitsfaktor` (also im Schnitt höchstens +7 % Wirkung) |
| Kosten Schaden-Skills (Wut oder Energie) | `min(100, 8 + 2 × Abklingzeit)` ± 50 % |
| Kosten Schaden-Skills (Mana, Grundkosten) | `min(60, 5 + 0,8 × Abklingzeit)` ± 50 % |

Begründung: Die Zweig-Skills in `skills.md` liegen bereits auf dieser Linie (Wuchtschlag 1,8 bei 4 s gegen Budget 1,86; Durchschlagsschuss 3,0 bei 18 s gegen 3,12; Erdspalter 2,5 bei 15 s gegen 2,85; Wirbelhieb je Ziel 1,2 gegen 1,21). Ein Klassen-Skill darf nicht mehr Schaden je Sekunde Abklingzeit bringen als ein Zweig-Skill derselben Stufe, sonst werden Zweig-Skills überflüssig.

## Kombinationsklassen: Attribute, Affinität, LP, Rüstung (Antwort auf T-0009)

Regeln (Eingang A = erster Eintrag im Rezept):
1. **Hauptattribut** = Hauptattribut von A.
2. **Zweitattribut** = Hauptattribut von B; ist es gleich dem Hauptattribut, das Zweitattribut von B, sonst das von A.
3. **Affinität** = beide Affinitäten der Eingänge (ohne Doppel). Skill-Rang bis 5 in beiden Zweigen (`skills.md`).
4. **LP-Faktor** = aufgerundeter Mittelwert der Eingänge + 1 (`classes.md` Regel 5).
5. **Rüstungsart** = die von A (Hauptklasse bestimmt, was man trägt). Leichtere Rüstung darf jeder tragen; schwerere nicht.
6. Attributbonus und KP-Basis wie die Seltenheit der Kombinationsklasse (`classes.md`).

| Klasse | Eingänge (A + B) | Haupt / Zweit | Affinität | LP-Faktor | Rüstung |
|---|---|---|---|---|---|
| templer | ritter + priester | strength / wisdom | melee + magic | 12 | heavy |
| schattenweber | assassine + erzmagier | dexterity / intelligence | melee + magic | 8 | light |
| bestienherr | grenzjaeger + gestaltwandler | dexterity / wisdom | ranged + magic | 9 | medium |
| kriegssaenger | schlachtenwueter + skalde | strength / charisma | melee + magic | 10 | medium |
| lichtmagus | erzmagier + priester | intelligence / wisdom | magic | 9 | cloth |
| klingenfuerst | ritter + schlachtenwueter | strength / constitution | melee | 13 | heavy |
| wildfaust | klingenasket + gestaltwandler | dexterity / wisdom | melee + magic | 9 | light |
| runenkanonier | belagerungsschuetze + erzmagier | dexterity / intelligence | ranged + magic | 9 | medium |
| zauberklinge | waechter + elementarist | strength / intelligence | melee + magic | 10 | heavy |
| wildhueter | faehrtenleser + rankenhueter | dexterity / wisdom | ranged + magic | 9 | medium |
| gaukler | schattenklinge + spielmann | dexterity / charisma | melee + magic | 9 | light |
| atemmeister | windfaust + heiler | dexterity / wisdom | melee + magic | 10 | light |
| feldkaplan | krieger + kleriker | strength / wisdom | melee + magic | 12 | heavy |
| zauberschuetze | jaeger + magier | dexterity / intelligence | ranged + magic | 8 | medium |
| schwindler | schurke + barde | dexterity / charisma | melee + magic | 9 | light |
| runenritter | ritter + elementarist | strength / intelligence | melee + magic | 10 | heavy |

Werte stehen je Klasse in `classes.json`; die Prüfung rechnet die Regeln nach.

## Skill-Tabellen

Namen sind Arbeitstitel, Endtexte kommen über die Lokalisierungstabelle (`skill.<id>.name`, `skill.<id>.desc`). Spalte „Werte“: alle Zahlen des Skills; `extra` bündelt Nebenwirkungen.

### Grundklassen (gewöhnlich, Faktor 1,0)

#### krieger

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Herausfordern (`herausfordern`) | Zieht Gegner im Umkreis auf sich | taunt | 15 | 12 s | radiusStuds 12; durationSeconds 4; bossDurationFactor 0.5 |
| 3 | Schildwall (`schildwall`) | Erlittener Schaden sinkt | buff | 25 | 25 s | target self; effect damageTakenReduction; value 0.3; durationSeconds 5 |
| 6 | Schildschlag (`schildschlag`) | Wuchtiger Schlag, betäubt kurz | strike | 28 | 14 s | factor 1.9; rangeStuds 4; stunSeconds 1.5 |
| 10 | Ruf des Bollwerks (`bollwerkRuf`) | Schild für die ganze Gruppe | shield | 45 | 60 s | target group; radiusStuds 20; absorbFractionOfCasterMaxHp 0.25; durationSeconds 8 |
#### berserker

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Wutstau (`wutstau`) | Jeder erlittene Treffer erhöht den Schaden | passive | – | – | damagePerHitTaken 0.02; maxDamageBonus 0.2 |
| 3 | Raserei (`raserei`) | Schaden heilt dich teilweise | buff | 25 | 30 s | target self; effect lifesteal; value 0.08; durationSeconds 8 |
| 6 | Henkersschlag (`henkersschlag`) | Mehr Schaden gegen fast besiegte Gegner | strike | 28 | 10 s | factor 2.4; rangeStuds 4; bonusVsLowHp hpBelow 0.3, bonus 0.5 |
| 10 | Amoklauf (`amoklauf`) | Mehr Schaden, aber auch mehr erlittener Schaden | buff | 60 | 90 s | target self; effect damageDealt; value 0.3; durationSeconds 8; drawback damageTakenIncrease 0.15 |
#### faustkaempfer

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Schlagserie (`schlagserie`) | Jeder 4. Basisangriff trifft doppelt | passive | – | – | everyNthBasicAttack 4; damageMultiplier 2.0 |
| 3 | Sprungtritt (`sprungtritt`) | Satz zum Ziel mit Tritt | strike | 18 | 8 s | factor 1.7; rangeStuds 10; dashStuds 10 |
| 6 | Innere Ruhe (`innereRuhe`) | Heilt dich über Zeit, Ausdauer füllt sich schneller | heal | 10 | 25 s | target self; healFractionOfMaxHp 0.12; durationSeconds 4; extra staminaRegenBonus 0.5 |
| 10 | Tausend Fäuste (`tausendFaeuste`) | Schlagfolge von 12 Treffern in 3 s | strike | 55 | 40 s | factor 0.4; hits 12; rangeStuds 4; durationSeconds 3 |
#### schurke

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Hinterhalt (`hinterhalt`) | Erster Treffer aus dem Verborgenen +50 % | passive | – | – | firstHitBonus 0.5; requires hidden |
| 3 | Verschwinden (`verschwinden`) | Wird unsichtbar, Gegner verlieren dich | utility | 20 | 30 s | effect hide; durationSeconds 3; dropsAggro True |
| 6 | Giftklinge (`giftklinge`) | Treffer mit Gift über Zeit | strike | 20 | 9 s | factor 1.2; rangeStuds 4; dotTicks 4; dotFactor 0.2; dotSeconds 4 |
| 10 | Todeszeichen (`todeszeichen`) | Markiert ein Ziel, nach 5 s folgt der große Schlag | strike | 45 | 40 s | factor 5.6; rangeStuds 4; delaySeconds 5 |
#### jaeger

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Spurenblick (`spurenblick`) | Zeigt Gegner und Fährten im Umkreis | reveal | 10 | 30 s | radiusStuds 40; durationSeconds 10 |
| 3 | Tierruf (`tierruf`) | Ein Begleiter kämpft kurz mit | summon | 30 | 40 s | factor 0.3; hits 13; lifetimeSeconds 20; attackIntervalSeconds 1.5; maxActive 1 |
| 6 | Dornenfalle (`dornenfalle`) | Falle hält Gegner fest und verletzt sie | trap | 20 | 15 s | factor 1.2; radiusStuds 5; rootSeconds 3; lifetimeSeconds 40; maxActive 2 |
| 10 | Adlerauge (`adlerauge`) | Mehr kritische Treffer | buff | 25 | 60 s | target self; effect critChance; value 0.25; durationSeconds 10 |
#### bolzenschuetze

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Schwerer Bolzen (`schwererBolzen`) | Jeder 5. Basisangriff stößt zurück | passive | – | – | everyNthBasicAttack 5; factor 1.5; knockbackStuds 6; eliteKnockbackFactor 0.5; bossKnockbackFactor 0 |
| 3 | Hakenbolzen (`hakenBolzen`) | Zieht den Gegner heran | strike | 25 | 12 s | factor 1.0; rangeStuds 40; pullStuds 10 |
| 6 | Sprengbolzen (`sprengbolzen`) | Explodiert beim Aufprall | area | 28 | 12 s | factor 1.4; radiusStuds 6; rangeStuds 40 |
| 10 | Belagerungssalve (`belagerungssalve`) | Sechs Bolzen auf eine Fläche | area | 80 | 45 s | factor 0.55; hits 6; radiusStuds 10; rangeStuds 45; durationSeconds 5 |
#### magier

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Elementwahl (`elementwahl`) | Feuer, Frost oder Blitz für den Basisangriff | passive | – | – | elements fire {'burnTicks': 3, 'burnTickFactor': 0.1}, frost {'slow': 0.2, 'slowSeconds': 2}, lightning {'chainTargets': 1, 'chainFactor': 0.5} |
| 3 | Elementarschlag (`elementarschlag`) | Starker Schlag mit Elementwirkung | strike | 10 | 8 s | factor 2.2; rangeStuds 40; elementEffect True |
| 6 | Manaquell (`manaquell`) | Stellt Mana über Zeit wieder her | utility | – | 60 s | effect manaRestore; manaFraction 0.2; durationSeconds 6 |
| 10 | Sturm der Elemente (`sturmDerElemente`) | Fläche wird 5 s lang getroffen | area | 40 | 60 s | factor 0.9; hits 5; radiusStuds 12; rangeStuds 40; durationSeconds 5 |
#### kleriker

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Lichtsegen (`lichtsegen`) | Heilung über Zeit auf ein Ziel | heal | 12 | 10 s | target ally; factor 2.4; ticks 8; durationSeconds 8; rangeStuds 30 |
| 3 | Schutzsiegel (`schutzsiegel`) | Schild auf einen Verbündeten | shield | 14 | 15 s | target ally; absorbFractionOfTargetMaxHp 0.12; durationSeconds 8; rangeStuds 30 |
| 6 | Reinigung (`reinigung`) | Entfernt Schaden über Zeit und Verlangsamung, heilt | cleanse | 16 | 14 s | target ally; factor 1.0; rangeStuds 30 |
| 10 | Himmlischer Beistand (`himmlischerBeistand`) | Gruppe erleidet weniger Schaden und erholt sich | buff | 50 | 90 s | target group; radiusStuds 20; effect damageTakenReduction; value 0.2; durationSeconds 10; extra regenFractionPerSecond 0.01 |
#### druide

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Rankenbett (`rankenbett`) | Fläche, die Gegner verlangsamt | zone | 10 | 14 s | radiusStuds 8; durationSeconds 6; slow 0.4; bossSlowFactor 0.5 |
| 3 | Dornenpeitsche (`dornenpeitsche`) | Treffer mit Dornengift | strike | 9 | 7 s | factor 1.6; rangeStuds 20; dotTicks 3; dotFactor 0.2; dotSeconds 3 |
| 6 | Waldregen (`waldregen`) | Heilender Regen auf einer Fläche | heal | 22 | 20 s | target group; radiusStuds 12; factor 2.2; durationSeconds 6 |
| 10 | Naturgewalt (`naturgewalt`) | Schadet Gegnern und heilt Verbündete | zone | 40 | 60 s | factor 0.5; hits 8; radiusStuds 10; durationSeconds 8; alliesHealFactorTotal 2.4 |
#### barde

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Kampflied (`kampflied`) | Gruppe im Umkreis macht mehr Schaden | buff | 10 | 25 s | target group; radiusStuds 20; effect damageDealt; value 0.05; durationSeconds 20 |
| 3 | Misston (`misston`) | Gegner im Umkreis schlagen schwächer zu | debuff | 12 | 20 s | radiusStuds 10; effect enemyDamageReduction; value 0.15; durationSeconds 8 |
| 6 | Heilgesang (`heilgesang`) | Gruppe wird in 4 Takten geheilt | heal | 25 | 25 s | target group; radiusStuds 15; factor 2.0; ticks 4; durationSeconds 6 |
| 10 | Heldenhymne (`heldenhymne`) | Mehr Schaden, schnellere Abklingzeiten | buff | 60 | 120 s | target group; radiusStuds 20; effect damageDealt; value 0.12; durationSeconds 12; extra cooldownRecovery 0.25 |

### Pfadklassen (ungewöhnlich 1,1 und selten 1,2)

#### waechter (ungewöhnlich, Pfad von krieger)

Erbt Rang 1 und 3 von `krieger` (`herausfordern`, `schildwall`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Bollwerkstoß (`bollwerkstoss`) | Schlag, der dich selbst schützt | strike | 28 | 14 s | factor 2.0; rangeStuds 4; selfShieldFractionOfMaxHp 0.08 |
| 10 | Eisenwall (`eisenwall`) | Starker Schutz und Spott im Umkreis | buff | 40 | 70 s | target self; effect damageTakenReduction; value 0.45; durationSeconds 8; extra tauntRadiusStuds 15 |
#### sturmbrecher (ungewöhnlich, Pfad von berserker)

Erbt Rang 1 und 3 von `berserker` (`wutstau`, `raserei`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Brecherhieb (`brecherhieb`) | Gegner nimmt danach mehr Schaden | strike | 26 | 12 s | factor 2.6; rangeStuds 4; armorBreak damageTakenBonus 0.15, seconds 8 |
| 10 | Sturmflut (`sturmflut`) | Stürmt in einer Linie durch Gegner | area | 45 | 35 s | factor 1.8; shape line; lengthStuds 20; knockbackStuds 4 |
#### windfaust (ungewöhnlich, Pfad von faustkaempfer)

Erbt Rang 1 und 3 von `faustkaempfer` (`schlagserie`, `sprungtritt`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Windstoß (`windstoss`) | Schlagwelle voraus, stößt zurück | area | 22 | 10 s | factor 1.3; shape cone; lengthStuds 10; coneDegrees 90; knockbackStuds 5 |
| 10 | Sturmschritt (`sturmschritt`) | Schneller laufen, Ausweichen lädt schneller | buff | 30 | 50 s | target self; effect moveSpeed; value 0.25; durationSeconds 8; extra dodgeCooldownFactor 0.5 |
#### schattenklinge (ungewöhnlich, Pfad von schurke)

Erbt Rang 1 und 3 von `schurke` (`hinterhalt`, `verschwinden`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Schattenschritt (`schattenschritt`) | Erscheint hinter dem Ziel, nächster Treffer trifft kritisch | mobility | 20 | 14 s | teleportBehindStuds 20; nextHitCrit True |
| 10 | Klingentanz (`klingentanz`) | Vier schnelle Hiebe im Kreis | area | 55 | 40 s | factor 0.9; hits 4; radiusStuds 6; durationSeconds 2 |
#### faehrtenleser (ungewöhnlich, Pfad von jaeger)

Erbt Rang 1 und 3 von `jaeger` (`spurenblick`, `tierruf`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Fesselschuss (`fesselschuss`) | Treffer verlangsamt das Ziel | strike | 18 | 10 s | factor 1.4; rangeStuds 45; slow 0.5; slowSeconds 4 |
| 10 | Jagdinstinkt (`jagdinstinkt`) | Mehr Schaden und Tempo | buff | 30 | 60 s | target self; effect damageDealt; value 0.15; durationSeconds 12; extra moveSpeed 0.1 |
#### fallensteller (ungewöhnlich, Pfad von bolzenschuetze)

Erbt Rang 1 und 3 von `bolzenschuetze` (`schwererBolzen`, `hakenBolzen`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Klemmfalle (`klemmfalle`) | Falle hält Gegner fest | trap | 25 | 18 s | factor 1.5; radiusStuds 5; rootSeconds 3; lifetimeSeconds 40; maxActive 3 |
| 10 | Minenfeld (`minenfeld`) | Fünf Minen, jede trifft ein Ziel einmal | trap | 50 | 45 s | factor 1.1; radiusStuds 4; mines 5; lifetimeSeconds 20 |
#### elementarist (ungewöhnlich, Pfad von magier)

Erbt Rang 1 und 3 von `magier` (`elementwahl`, `elementarschlag`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Elementarbruch (`elementarbruch`) | Explosion mit Elementwirkung | area | 14 | 10 s | factor 1.5; radiusStuds 7; rangeStuds 40; elementEffect True |
| 10 | Elementarfokus (`elementarfokus`) | Mehr Magieschaden | buff | 30 | 60 s | target self; effect magicDamage; value 0.2; durationSeconds 10 |
#### heiler (ungewöhnlich, Pfad von kleriker)

Erbt Rang 1 und 3 von `kleriker` (`lichtsegen`, `schutzsiegel`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Gnadenstrahl (`gnadenstrahl`) | Starke Heilung nach kurzer Zauberzeit | heal | 20 | 12 s | target ally; factor 2.8; castSeconds 1.5; rangeStuds 30 |
| 10 | Lebensquell (`lebensquell`) | Gruppenheilung über 8 s | heal | 40 | 40 s | target group; radiusStuds 15; factor 2.6; durationSeconds 8 |
#### rankenhueter (ungewöhnlich, Pfad von druide)

Erbt Rang 1 und 3 von `druide` (`rankenbett`, `dornenpeitsche`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Wurzelgriff (`wurzelgriff`) | Wurzeln halten Gegner fest | zone | 16 | 14 s | factor 1.0; radiusStuds 6; rootSeconds 2.5; durationSeconds 3 |
| 10 | Dornenhain (`dornenhain`) | Dornen verletzen und verlangsamen | zone | 30 | 35 s | factor 0.25; hits 8; radiusStuds 9; durationSeconds 8; slow 0.2 |
#### spielmann (ungewöhnlich, Pfad von barde)

Erbt Rang 1 und 3 von `barde` (`kampflied`, `misston`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Ohrwurm (`ohrwurm`) | Gegner greifen langsamer an | debuff | 14 | 25 s | radiusStuds 12; effect enemyAttackSpeedReduction; value 0.2; durationSeconds 8 |
| 10 | Kriegstrommel (`kriegstrommel`) | Gruppe schlägt schneller zu | buff | 35 | 60 s | target group; radiusStuds 20; effect attackSpeed; value 0.15; durationSeconds 10; extra staminaRegenBonus 0.3 |
#### ritter (selten, Pfad von krieger)

Erbt Rang 1 und 3 von `krieger` (`herausfordern`, `schildwall`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Lanzenangriff (`lanzenangriff`) | Sturmangriff über 20 Studs | strike | 35 | 16 s | factor 2.6; rangeStuds 20; dashStuds 20; knockbackStuds 3 |
| 10 | Ehrenduell (`ehrenduell`) | Ein Gegner: mehr Schaden gegen ihn, weniger von ihm | duel | 40 | 60 s | rangeStuds 20; durationSeconds 15; damageDealtToTarget 0.3; damageTakenFromTarget -0.3 |
#### schlachtenwueter (selten, Pfad von berserker)

Erbt Rang 1 und 3 von `berserker` (`wutstau`, `raserei`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Blutwirbel (`blutwirbel`) | Zwei Wirbel um dich | area | 40 | 20 s | factor 1.3; hits 2; radiusStuds 8 |
| 10 | Schlachtrausch (`schlachtrausch`) | Mehr Schaden und Lebensraub | buff | 60 | 120 s | target self; effect damageDealt; value 0.35; durationSeconds 10; extra lifesteal 0.1 |
#### klingenasket (selten, Pfad von faustkaempfer)

Erbt Rang 1 und 3 von `faustkaempfer` (`schlagserie`, `sprungtritt`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Klingenhagel (`klingenhagel`) | Drei Hiebe im Kegel | area | 28 | 16 s | factor 0.7; hits 3; shape cone; lengthStuds 9; coneDegrees 90 |
| 10 | Gleichgewicht (`gleichgewicht`) | Ausweichen und Konter | buff | 30 | 45 s | target self; effect dodgeChance; value 0.25; durationSeconds 8; extra counterFactor 1.0 |
#### assassine (selten, Pfad von schurke)

Erbt Rang 1 und 3 von `schurke` (`hinterhalt`, `verschwinden`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Meuchelstoß (`meuchelstoss`) | Gewaltiger Stoß von hinten oder aus dem Verborgenen | strike | 40 | 24 s | factor 4.2; rangeStuds 4; requires behindOrHidden |
| 10 | Schleiertanz (`schleiertanz`) | Verborgen und schneller | utility | 30 | 60 s | effect hide; durationSeconds 5; extra moveSpeed 0.2 |
#### grenzjaeger (selten, Pfad von jaeger)

Erbt Rang 1 und 3 von `jaeger` (`spurenblick`, `tierruf`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Sperrfeuer (`sperrfeuer`) | Acht Treffer auf eine Fläche | area | 55 | 40 s | factor 0.5; hits 8; radiusStuds 8; rangeStuds 45; durationSeconds 4 |
| 10 | Meisterschütze (`meisterschuetze`) | Mehr Schaden und Reichweite | buff | 30 | 60 s | target self; effect rangedDamage; value 0.2; durationSeconds 12; extra rangeBonus 0.25 |
#### belagerungsschuetze (selten, Pfad von bolzenschuetze)

Erbt Rang 1 und 3 von `bolzenschuetze` (`schwererBolzen`, `hakenBolzen`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Breschenbolzen (`breschenbolzen`) | Reißt die Rüstung des Ziels auf | strike | 40 | 20 s | factor 4.0; rangeStuds 50; armorBreak protectionReduction 0.3, seconds 6 |
| 10 | Geschütz (`geschuetz`) | Stellt ein Geschütz auf | summon | 70 | 60 s | factor 0.9; hits 10; lifetimeSeconds 15; attackIntervalSeconds 1.5; maxActive 1 |
#### erzmagier (selten, Pfad von magier)

Erbt Rang 1 und 3 von `magier` (`elementwahl`, `elementarschlag`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Arkane Explosion (`arkaneExplosion`) | Große Explosion | area | 22 | 18 s | factor 2.2; radiusStuds 9; rangeStuds 40 |
| 10 | Zeitblase (`zeitblase`) | Gegner im Feld sind langsamer | zone | 40 | 45 s | radiusStuds 10; durationSeconds 6; slow 0.4; bossSlowFactor 0.5; extra enemyAttackSpeedReduction 0.2 |
#### priester (selten, Pfad von kleriker)

Erbt Rang 1 und 3 von `kleriker` (`lichtsegen`, `schutzsiegel`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Heiliges Feuer (`heiligesFeuer`) | Schadet Gegnern und heilt Verbündete im Feld | area | 20 | 14 s | factor 1.8; radiusStuds 6; rangeStuds 35; alliesHealFactor 1.0 |
| 10 | Letzter Segen (`letzterSegen`) | Ein Verbündeter übersteht einen tödlichen Treffer | ward | 60 | 120 s | target ally; effect surviveLethalOnce; durationSeconds 10; rangeStuds 30 |
#### gestaltwandler (selten, Pfad von druide)

Erbt Rang 1 und 3 von `druide` (`rankenbett`, `dornenpeitsche`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Bärengestalt (`baerengestalt`) | Mehr Schutz und Lebenspunkte | buff | 30 | 60 s | target self; effect damageTakenReduction; value 0.25; durationSeconds 15; extra maxHpBonus 0.15, form bear |
| 10 | Sturmgestalt (`sturmgestalt`) | Sehr schnell und wendig | buff | 25 | 60 s | target self; effect moveSpeed; value 0.4; durationSeconds 10; extra dodgeChance 0.1, form stormbird |
#### skalde (selten, Pfad von barde)

Erbt Rang 1 und 3 von `barde` (`kampflied`, `misston`).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 6 | Schlachtgesang (`schlachtgesang`) | Gruppe macht mehr Schaden | buff | 30 | 40 s | target group; radiusStuds 20; effect damageDealt; value 0.1; durationSeconds 15 |
| 10 | Epos (`epos`) | Heilt die Gruppe und füllt Ausdauer | heal | 50 | 50 s | target group; radiusStuds 15; factor 2.4; durationSeconds 6; extra staminaRestoreFraction 0.2 |

### Kombinationsklassen (eigene Skills; ungewöhnlich 1,1, selten 1,2, episch 1,3)

#### templer (epic; ritter + priester)

Erbt alle Klassen-Skills von `ritter` und `priester` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Lichtklinge (`lichtklinge`) | Schlag heilt dich teilweise | strike | 30 | 8 s | factor 2.4; rangeStuds 4; healSelfFractionOfDamage 0.15 |
| 10 | Heiliger Zorn (`heiligerZorn`) | Schadet Gegnern, heilt Verbündete | area | 70 | 90 s | factor 3.0; radiusStuds 10; alliesHealFactor 1.5 |
#### schattenweber (epic; assassine + erzmagier)

Erbt alle Klassen-Skills von `assassine` und `erzmagier` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Schattenbolzen (`schattenbolzen`) | Dunkles Geschoss | strike | 11 | 8 s | factor 2.4; rangeStuds 40 |
| 10 | Schattenhülle (`schattenhuelle`) | Verborgen, Magieschaden steigt | buff | 40 | 90 s | target self; effect magicDamage; value 0.4; durationSeconds 8; extra hide True |
#### bestienherr (epic; grenzjaeger + gestaltwandler)

Erbt alle Klassen-Skills von `grenzjaeger` und `gestaltwandler` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Rudelruf (`rudelruf`) | Zwei Wölfe kämpfen mit | summon | 45 | 45 s | factor 0.25; hits 26; lifetimeSeconds 20; attackIntervalSeconds 1.5; maxActive 2 |
| 10 | Herr der Bestien (`herrDerBestien`) | Ein mächtiger Bär zieht Gegner auf sich | summon | 80 | 120 s | factor 1.2; hits 10; lifetimeSeconds 25; attackIntervalSeconds 2.5; maxActive 1; extra tauntsEnemies True |
#### kriegssaenger (epic; schlachtenwueter + skalde)

Erbt alle Klassen-Skills von `schlachtenwueter` und `skalde` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Schlachtruf (`schlachtruf`) | Gruppe macht mehr Schaden | buff | 30 | 40 s | target group; radiusStuds 20; effect damageDealt; value 0.12; durationSeconds 10 |
| 10 | Kriegslied (`kriegslied`) | Mehr Schaden und Lebensraub für alle | buff | 60 | 180 s | target group; radiusStuds 20; effect damageDealt; value 0.2; durationSeconds 15; extra lifesteal 0.1 |
#### lichtmagus (epic; erzmagier + priester)

Erbt alle Klassen-Skills von `erzmagier` und `priester` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Lichtlanze (`lichtlanze`) | Geschoss verletzt Gegner, heilt Verbündete im Weg | strike | 12 | 8 s | factor 2.5; rangeStuds 40; alliesHealFactor 1.0 |
| 10 | Sonnensturz (`sonnensturz`) | Gleißende Fläche | area | 55 | 90 s | factor 3.5; radiusStuds 12; rangeStuds 40; alliesHealFactor 2.0 |
#### klingenfuerst (epic; ritter + schlachtenwueter)

Erbt alle Klassen-Skills von `ritter` und `schlachtenwueter` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Doppelhieb (`doppelhieb`) | Zwei Treffer | strike | 16 | 6 s | factor 1.5; hits 2; rangeStuds 4 |
| 10 | Klingensturm (`klingensturm`) | Sechs Hiebe im Kreis | area | 70 | 90 s | factor 1.0; hits 6; radiusStuds 8; durationSeconds 4 |
#### wildfaust (epic; klingenasket + gestaltwandler)

Erbt alle Klassen-Skills von `klingenasket` und `gestaltwandler` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Krallenhieb (`krallenhieb`) | Treffer mit Blutung | strike | 20 | 7 s | factor 2.0; rangeStuds 4; dotTicks 3; dotFactor 0.2; dotSeconds 3 |
| 10 | Bestienrausch (`bestienrausch`) | Schneller zuschlagen und laufen | buff | 40 | 90 s | target self; effect attackSpeed; value 0.3; durationSeconds 10; extra moveSpeed 0.2 |
#### runenkanonier (epic; belagerungsschuetze + erzmagier)

Erbt alle Klassen-Skills von `belagerungsschuetze` und `erzmagier` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Runengeschoss (`runengeschoss`) | Starkes Geschoss | strike | 30 | 12 s | factor 3.0; rangeStuds 55 |
| 10 | Runenbombardement (`runenbombardement`) | Schwerer Einschlag | area | 80 | 90 s | factor 4.0; radiusStuds 10; rangeStuds 55 |
#### zauberklinge (rare; waechter + elementarist)

Erbt alle Klassen-Skills von `waechter` und `elementarist` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Klingenzauber (`klingenzauber`) | Schlag mit Elementwirkung | strike | 20 | 8 s | factor 2.2; rangeStuds 4; elementEffect True |
| 10 | Arkane Rüstung (`arkaneRuestung`) | Schutz, der Schaden zurückwirft | buff | 45 | 90 s | target self; effect damageTakenReduction; value 0.3; durationSeconds 10; extra reflectFraction 0.2 |
#### wildhueter (rare; faehrtenleser + rankenhueter)

Erbt alle Klassen-Skills von `faehrtenleser` und `rankenhueter` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Dornenpfeil (`dornenpfeil`) | Pfeil, dessen Ranken das Ziel kurz festhalten | strike | 20 | 10 s | factor 2.0; rangeStuds 45; rootSeconds 1.5 |
| 10 | Wildnisbund (`wildnisbund`) | Schadet Gegnern, stärkt Verbündete | zone | 45 | 90 s | factor 0.3; hits 10; radiusStuds 12; durationSeconds 10; extra alliesRegenFractionPerSecond 0.02 |
#### gaukler (rare; schattenklinge + spielmann)

Erbt alle Klassen-Skills von `schattenklinge` und `spielmann` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Trugbild (`trugbild`) | Ein Trugbild zieht Gegner auf sich | summon | 25 | 25 s | effect decoy; lifetimeSeconds 8; extra tauntsEnemies True |
| 10 | Maskenball (`maskenball`) | Gegner greifen sich gegenseitig an und schlagen schwächer | debuff | 50 | 120 s | radiusStuds 12; effect enemyDamageReduction; value 0.3; durationSeconds 6; extra enemiesTargetEachOther True |
#### atemmeister (rare; windfaust + heiler)

Erbt alle Klassen-Skills von `windfaust` und `heiler` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Heilender Atem (`heilenderAtem`) | Heilt dich und Verbündete in der Nähe | heal | 20 | 20 s | target group; radiusStuds 8; healFractionOfMaxHp 0.1; durationSeconds 5 |
| 10 | Windkreis (`windkreis`) | Gruppe läuft schneller und erholt sich | buff | 40 | 90 s | target group; radiusStuds 15; effect moveSpeed; value 0.2; durationSeconds 10; extra regenFractionPerSecond 0.015 |
#### feldkaplan (uncommon; krieger + kleriker)

Erbt alle Klassen-Skills von `krieger` und `kleriker` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Schlachtsegen (`schlachtsegen`) | Schnelle Heilung | heal | 14 | 8 s | target ally; factor 1.8; rangeStuds 30 |
| 10 | Eiserner Glaube (`eisernerGlaube`) | Schutz und Erholung | buff | 35 | 90 s | target self; effect damageTakenReduction; value 0.25; durationSeconds 10; extra regenFractionPerSecond 0.01 |
#### zauberschuetze (uncommon; jaeger + magier)

Erbt alle Klassen-Skills von `jaeger` und `magier` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Zauberpfeil (`zauberpfeil`) | Pfeil mit Elementwirkung | strike | 12 | 6 s | factor 2.3; rangeStuds 50; elementEffect True |
| 10 | Pfeil der Elemente (`pfeilDerElemente`) | Durchschlägt alle Ziele in einer Linie | area | 55 | 60 s | factor 3.5; shape line; lengthStuds 40; piercing True |
#### schwindler (uncommon; schurke + barde)

Erbt alle Klassen-Skills von `schurke` und `barde` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Verwirrspiel (`verwirrspiel`) | Gegner verfehlen öfter | debuff | 18 | 20 s | radiusStuds 8; effect enemyHitChanceReduction; value 0.2; durationSeconds 6 |
| 10 | Großer Coup (`grosserCoup`) | Riesiger Schlag aus dem Verborgenen | strike | 50 | 50 s | factor 4.8; rangeStuds 4; requires hidden |
#### runenritter (rare; ritter + elementarist)

Erbt alle Klassen-Skills von `ritter` und `elementarist` (ab Rang 1 verfügbar).

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Runenhieb (`runenhieb`) | Schlag mit Elementwirkung | strike | 26 | 9 s | factor 2.5; rangeStuds 4; elementEffect True |
| 10 | Runenpanzer (`runenpanzer`) | Großer Schild, der Schaden zurückwirft | shield | 45 | 90 s | target self; absorbFractionOfCasterMaxHp 0.35; durationSeconds 12; extra reflectFraction 0.3 |

### Legendäre Klassen (Faktor 1,5)

#### weltenwanderer

Aura (nur Aussehen): `auraWeitblick`.

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Wegeskunde (`wegeskunde`) | Schneller unterwegs, größerer Kartenradius | passive | – | – | moveSpeedOutOfCombat 0.1; fogRadiusBonus 0.2 |
| 3 | Sprung der Wanderer (`sprungDerWanderer`) | Versetzt 30 Studs | mobility | 15 | 20 s | teleportStuds 30 |
| 6 | Kartenblick (`kartenblick`) | Zeigt Gegner und Fundorte weit voraus | reveal | 25 | 45 s | radiusStuds 80; durationSeconds 15 |
| 10 | Horizont (`horizont`) | Gruppe läuft schneller | buff | 50 | 120 s | target group; radiusStuds 20; effect moveSpeed; value 0.25; durationSeconds 15; extra staminaRegenBonus 0.3 |
#### flammenbrecher

Aura (nur Aussehen): `auraGlut`.

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Funkenschlag (`funkenschlag`) | Feuergeschoss | strike | 11 | 8 s | factor 2.8; rangeStuds 40 |
| 3 | Glutpanzer (`glutpanzer`) | Schutz, Angreifer verbrennen | buff | 30 | 40 s | target self; effect damageTakenReduction; value 0.2; durationSeconds 8; extra thornsFactor 0.2 |
| 6 | Aschestoß (`aschestoss`) | Feuerwelle im Kegel | area | 20 | 18 s | factor 2.4; shape cone; lengthStuds 10; coneDegrees 90 |
| 10 | Flammensturm (`flammensturm`) | Acht Feuerschläge auf eine Fläche | area | 60 | 120 s | factor 1.0; hits 8; radiusStuds 12; rangeStuds 40; durationSeconds 8 |
#### bollwerk

Aura (nur Aussehen): `auraBollwerk`.

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Standhaft (`standhaft`) | Nicht zurückstoßbar, weniger Schaden | passive | – | – | knockbackImmune True; damageTakenReduction 0.05 |
| 3 | Schildwand (`schildwand`) | Schild für die Gruppe | shield | 35 | 40 s | target group; radiusStuds 15; absorbFractionOfCasterMaxHp 0.2; durationSeconds 8 |
| 6 | Mauer aus Licht (`mauerAusLicht`) | Feld, in dem Verbündete weniger Schaden erleiden | zone | 40 | 60 s | radiusStuds 10; durationSeconds 8; extra alliesDamageTakenReduction 0.25 |
| 10 | Letzte Bastion (`letzteBastion`) | Gruppe übersteht einen tödlichen Treffer | ward | 70 | 180 s | target group; radiusStuds 20; effect surviveLethalOnce; durationSeconds 10 |
#### weltenschmied

Aura (nur Aussehen): `auraAmbossfunken`.

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Meisterhand (`meisterhand`) | Bessere Ergebnisse beim Herstellen | passive | – | – | craftingQualityBonus 2 |
| 3 | Waffe schärfen (`waffeSchaerfen`) | Gruppe macht 60 s mehr Schaden | buff | 20 | 90 s | target group; radiusStuds 10; effect damageDealt; value 0.1; durationSeconds 60 |
| 6 | Rüstung härten (`ruestungHaerten`) | Gruppe erleidet 60 s weniger Schaden | buff | 20 | 90 s | target group; radiusStuds 10; effect damageTakenReduction; value 0.1; durationSeconds 60 |
| 10 | Schmiedefeuer (`schmiedefeuer`) | Drei Feuerschläge um dich | area | 45 | 25 s | factor 1.0; hits 3; radiusStuds 8; durationSeconds 3 |
#### hortbrecher

Aura (nur Aussehen): `auraHort`.

| Rang | Skill | Wirkung | Art | Kosten | Abklingzeit | Werte |
|---|---|---|---|---|---|---|
| 1 | Brutbrecher (`brutbrecher`) | Mehr Schaden gegen Horde-Gegner | passive | – | – | damageVsHordeEnemies 0.15 |
| 3 | Hornstoß (`hornstoss`) | Stoß in einer Linie, stößt zurück | area | 35 | 14 s | factor 2.2; shape line; lengthStuds 14; knockbackStuds 5 |
| 6 | Brandfackel (`brandfackel`) | Feuerfläche | zone | 25 | 30 s | factor 0.5; hits 6; radiusStuds 8; durationSeconds 6 |
| 10 | Zerschmetterer (`zerschmetterer`) | Gewaltiger Einzelschlag | strike | 55 | 50 s | factor 6.0; rangeStuds 4 |

## Zustände
Je Skill und Spieler: `gesperrt` (Klassenrang zu niedrig) → `verfügbar` → im Slot: `bereit` / `abklingend` / `nicht genug Ressource` / `aktiv (Wirkdauer)`. Klassenwechsel entfernt die Skills der alten Hauptklasse aus den Slots (Slots bleiben leer, nichts geht verloren).

## Server / Client
- Server allein: Prüfung (Klassenrang, Slot, Ressource, Abklingzeit, Reichweite, Sichtlinie), Schaden, Heilung, Schilde, Beschwörungen (Zählung `maxActive`), Fallen, Spott und Duell; Begleiter und Geschütze gehören dem Server (keine Physik-Hoheit beim Client).
- Client: `UseSkill(slot, targetId?, position?)` wie in `skills.md`; keine eigenen Anfragen für Klassen-Skills.
- Obergrenzen gegen Missbrauch: je Spieler höchstens 3 Beschwörungen und 6 Fallen/Minen gleichzeitig (Serverlast).

## Randfälle
- Spieler verlässt das Spiel: Beschwörungen, Fallen, Zonen und Spott enden sofort; Schilde und Buffs auf anderen Spielern laufen weiter, bis ihre Dauer endet.
- Kombinationsklasse hat zwei gleiche Wirkungen (z. B. zwei Gruppen-Buffs auf Schaden): Verschiedene Quellen stapeln nicht; es zählt der höhere Wert, die Dauer wird erneuert.
- Spieler stirbt: Begleiter und Geschütz verschwinden, Buffs auf ihm enden.
- `surviveLethalOnce` und ein zweiter tödlicher Treffer im selben Server-Tick: Das Ziel überlebt nur einmal je Wirkdauer.
- Spott auf Gegner, die gerade Boss-Mechaniken ausführen: Spott wirkt nicht auf Gegner mit Vorwarnungs-Angriff (kein Abbruch von Telegraph-Angriffen).
- Duell (`duel`) auf Bossen: erlaubt, Spott-Anteil halbiert (`bossDurationFactor`).

## Feedback
- Zweig-Farbe und -Form wie `skills.md`; Klassen-Skills tragen zusätzlich das Klassenwappen als Symbol.
- Passive Skills zeigen einen kleinen Zähler (z. B. Wutstau 6/10, Schlagserie 3/4), damit sie lesbar sind.

## Akzeptanzkriterien
- [ ] Jede Klasse hat die richtige Skill-Zahl: 4 (Grund, Pfad, legendär), Kombination = Eingänge + 2 (Prüfskript)
- [ ] Alle 132 Skills haben Zahlen in `classSkills.json` und liegen im Budget (`check_balance_data.py` ohne Fehler)
- [ ] Kein Skill gehört zwei Klassen als „eigener“ Skill; Pfadklassen erben Rang 1/3 der Grundklasse
- [ ] Kombinationsklassen: Haupt-/Zweitattribut, Affinität, LP-Faktor und Rüstung nach den Regeln (Prüfskript)
- [ ] Kontrolleffekte auf Bossen verhalten sich nach Regel 8 (Test mit Boss-Dummy)
- [ ] `surviveLethalOnce` verhindert genau einen tödlichen Treffer (Test)

## Offene Fragen an den Menschen
Keine. Die Balance der Skill-Zahlen ist Startwert und wird im Playtest geprüft (Analytics: Einsatzhäufigkeit je Skill, Schaden je Skill).
