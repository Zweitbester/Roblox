--!strict
-- UiTheme: gemeinsamer UI-Stil (design/art-style.md, Abschnitt "UI-Kontrast"): Farben, Schrift, Abstände.
-- Alle Größen sind Entwurfs-Pixel und werden über UIScale (UiTheme.scaleFor) an den Bildschirm angepasst.

local UiTheme = {}

UiTheme.colors = {
	surface = Color3.fromHex("1B1B26"),
	surfaceRaised = Color3.fromHex("2C2C3C"),
	text = Color3.fromHex("F5F2E8"),
	textMuted = Color3.fromHex("C9C5B8"),
	gold = Color3.fromHex("E8C25A"),
	onGold = Color3.fromHex("1B1B26"),
	error = Color3.fromHex("FF8A80"), -- heller als Signalrot: Text, kein Telegraph
	-- Skills (T-0019): Farben nie allein, immer mit Symbol und Text (Farbsehschwäche)
	melee = Color3.fromHex("FF9C7A"),
	ranged = Color3.fromHex("8FD694"),
	magic = Color3.fromHex("9DB4FF"),
	rage = Color3.fromHex("E8603C"), -- Wut (Nahkampf): warmes Rot-Orange; Balken tragen immer den Namen (Farbsehschwäche)
	energy = Color3.fromHex("C4D84B"), -- Energie (Fernkampf): gelbgrün
	mana = Color3.fromHex("5CC8F5"), -- Mana (Magie): hellblau
	barBack = Color3.fromHex("101018"),
}

-- Seltenheit (T-0034): Farbe nur als Zusatz zu Name und Ziffer (I bis V), Farbsehschwäche.
UiTheme.rarity = {
	common = Color3.fromHex("C9C5B8"),
	uncommon = Color3.fromHex("8FD694"),
	rare = Color3.fromHex("7FB8FF"),
	epic = Color3.fromHex("D2A4FF"),
	legendary = Color3.fromHex("E8C25A"),
} :: { [string]: Color3 }

-- Zweig-Symbole (Form statt nur Farbe): Nahkampf Dreieck, Fernkampf Kreis, Magie Raute.
UiTheme.branchSymbol = { melee = "▲", ranged = "●", magic = "◆" } :: { [string]: string }

UiTheme.surfaceTransparency = 0.15
UiTheme.font = Enum.Font.GothamMedium
UiTheme.fontBold = Enum.Font.GothamBold

UiTheme.textSize = {
	small = 16, -- Mindestgröße auf dem Handy
	body = 18,
	button = 20,
	title = 28,
}

UiTheme.size = {
	touchTarget = 56, -- mindestens 48
	header = 64,
	footer = 80,
	gap = 12,
	padding = 16,
	corner = 8,
	stroke = 2,
	strokeFocus = 4,
	panelMaxWidth = 1100,
	panelMaxHeight = 720,
	slot = 64, -- Skill-Knopf (Touch-Ziel, mindestens 48)
	bar = 24, -- Höhe eines Ressourcenbalkens
	expBar = 22, -- Höhe der EXP-Leiste am unteren Rand (T-0038)
	windowMinWidth = 480, -- kleinste Fensterbreite neben dem Chat, in Bildschirmpixeln (T-0038)
	windowMinHeight = 300,
	hudBottomReserve = 200, -- Entwurfs-Pixel unten für Skill-Leiste, Balken, Knöpfe und EXP-Leiste; Fenster sparen sie aus
}

-- Ersatzfläche des Chats (Anteil des Bildschirms oben links), wenn TextChatService sie nicht liefert (T-0038).
UiTheme.chatFallback = { width = 0.4, height = 0.3 }

-- UIScale: Entwurfshöhe 800 Pixel, damit Handy (klein) und 4K (groß) lesbar bleiben.
UiTheme.scale = { referenceHeight = 800, min = 0.7, max = 1.75 }

function UiTheme.scaleFor(viewportHeight: number): number
	local s = UiTheme.scale
	return math.clamp(viewportHeight / s.referenceHeight, s.min, s.max)
end

return UiTheme
