# Roblox-Grenzwerte laut Creator Docs (abgerufen 2026-12-18)

Quelle: offizielle Seiten unter create.roblox.com/docs, per Web abgerufen (HTTP 200). Nur dokumentierte Zahlen. Grundlage für T-0010.

## DataStore – error-codes-and-limits
- Name von Store/Key/Scope: je max. 50 Zeichen
- Wert je Key (serialisiert): max. 4 194 304 Byte (4 MiB), Fehler 105
- Metadaten: Key 50, Value 250, gesamt 300 Zeichen
- Durchsatz je Key (gleitend 60 s): Lesen 25 MB/min, Schreiben 4 MB/min; je Request auf volles KB aufgerundet
- Speicherquote: 500 MB + 1 MB × Lifetime-User (komprimiert, neueste Version)
- Experience-Limit/min (inkl. Open Cloud): Read 300 + CU×40, Write 300 + CU×20, List 300 + CU×2, Remove 300 + CU×40 (Ordered identisch)
- Server-Limit/min: Standard Read/Write/Remove 60 + Spieler×40, List 5 + Spieler×2; Ordered Read 60 + Spieler×40, Write/Remove 30 + Spieler×5, List 5 + Spieler×2
- Warteschlange je Request-Typ: max. 30 (Fehler 301–306)
- JSON-Tiefe max. 400; Ordered-Seitengröße 1–100
- Studio-Run-Mode: niedrigere statische Limits; Server-Start: einmaliger Burst

## DataStore – versioning-listing-and-caching
- Backup-Version: erster Write je Key je UTC-Stunde; Versionen verfallen 30 Tage nach Überschreiben, neueste nie
- GetAsync-Cache 4 s (UseCache = false umgeht ihn); gecachte Reads zählen nicht
- `buffer` wird als Datentyp unterstützt; inf/-inf/nan nicht speichern

## MemoryStore
- Speicherquote: 64 KB + 1,2 KB × Nutzer (sinkt erst 8 Tage nach Verlassen)
- Request Units: 1000 + 120 × gleichzeitige Nutzer pro Minute (Universe-weit)
- Je Struktur (SortedMap/Queue): max. 1 000 000 Items, 100 MB, 100 000 RU/min; Partition ca. 30 000 RU/min (Schätzung)
- HashMap je Key: ca. 5 000 Write-RU/min, 15 000 Read-RU/min (Schätzung)
- Wert je Item: max. 32 KB
- TTL: Standard und Maximum 45 Tage (3 888 000 s)
- Queue:ReadAsync fragt alle 2 s ab

## MessagingService, Teleport, Streaming
- Messaging- und Teleport-Seite nennen keine Zahlen-Grenzwerte → weiter „Annahme, prüfen“ (ggf. eigene Limits-Seite)
- Streaming: StreamingMinRadius Standard 64, StreamingTargetRadius Standard 1024

## Nicht gefunden
- EditableImage: auf keiner der Seiten
