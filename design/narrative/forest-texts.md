# Narrative-Notizen Wälder (T-0031, Texte)

**Ton:** warm, ein Augenzwinkern, kurze Sätze, direkte Ansprache (du). Gefahr wird nie grausam beschrieben (Gegner "werden besiegt", niemand stirbt). Alle Texte de/en in `data/localization/` (`world.json`, `tutorial.json`, `client.json`).

**Prämisse Forst:** Der Wispernde Forst ist erst freundlich und wird mit jeder Ebene verwunschener. Urahn Knorrmahd, der älteste Baum, hütet das Tor zu den Seen.

**Figuren:** Tilda Weidenkorb (Händlerin Lindenrast, freundlich, praktisch, gibt Tipps). Hort-Anführer Sporenmutter Ilzwe (Moosbruck) und Rudelherr Scharfzahn (Eulenhalt) haben nur Name und Kurzbeschreibung.

**Tutorial-Ablauf (Lindenrast-Lichtung):** move, camera, jump, target, attack, skill, resource, treeOpen, treeLearn, treeAssign, danach `tut.finish`. Je Schritt drei Varianten (`.touch`, `.kbm`, `.pad`); der Client wählt per letzter Eingabeart. Tipps `tut.tip.*` für Ladebildschirm oder Pausen.

**Längenbudget (Annahme, ui-ux-designer bitte bestätigen):** Namen bis 24 Zeichen, Hinweiszeilen bis 90, Beschreibungen bis 120, Dialogzeilen bis 100 Zeichen (en bis ca. 30 % länger erlaubt).

**Platzhalter:** `{playerName}`, `{count}`, `{n}`, `{level}`, `{current}`, `{total}`.
