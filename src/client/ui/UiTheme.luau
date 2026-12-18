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
}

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
}

-- UIScale: Entwurfshöhe 800 Pixel, damit Handy (klein) und 4K (groß) lesbar bleiben.
UiTheme.scale = { referenceHeight = 800, min = 0.7, max = 1.75 }

function UiTheme.scaleFor(viewportHeight: number): number
	local s = UiTheme.scale
	return math.clamp(viewportHeight / s.referenceHeight, s.min, s.max)
end

return UiTheme
