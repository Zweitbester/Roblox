# UI: Inventar und Händler (T-0030, schlichte Fassung)

- **Inventar:** Taste I, Gamepad Steuerkreuz links, Knopf „Inventar [I]“ am linken Rand (Touch). Fenster mit Gold und Plätzen oben, Liste: Ausrüstung (zehn Plätze, Ablegen), Gegenstände (Ausrüsten mit Vergleichstext ▲/▼/=), Vorrat (Stapel; Klassenbücher mit „Lesen“). B oder Esc schließt.
- **Händler:** ProximityPrompt an Tilda Weidenkorb in Lindenrast (E, Antippen, Gamepad X). Reiter Kaufen, Besondere Ware, Verkaufen. Kauf über 10 % des Golds: Maus/Touch 1 s halten, Gamepad zweimal drücken. Rückmeldungen als Dialogzeilen aus `world.json`.
- Texte: `data/localization/inventory.json` (Oberfläche) und `world.json` (Händlerin). Maße: UiTheme (Touch-Ziel 56).
- Offen: Symbole und Icons je Gegenstand (pixel-artist), Münzklang beim Kauf (sound-designer), Gewicht und Tragkraft.
