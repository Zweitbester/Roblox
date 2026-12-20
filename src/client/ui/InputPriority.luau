--!strict
-- InputPriority: gemeinsame Priorität für eigene Tastenbindungen (T-0038). Roblox' Standardkamera bindet
-- Pfeiltasten, I und O mit Priorität 2000 (Default); bei Gleichstand gewinnt die später gebundene Aktion
-- (Kamera beim Spawn). Eigene Tasten (Inventar I, Klassen C, Skillbaum K, Skill-Slots, Fensterstapel)
-- binden deshalb höher. Pfeiltasten und O bleiben der Kamera.

local InputPriority = {}

InputPriority.value = Enum.ContextActionPriority.High.Value + 1

return InputPriority
