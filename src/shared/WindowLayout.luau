--!strict
-- WindowLayout: freie Fläche für Fenster neben dem Roblox-Chat (T-0038). Rein, Pixel in Bildschirmkoordinaten
-- des ScreenGui. Der Chat sitzt meist oben links. Regel: Ist rechts (oder links) vom Chat genug Breite, liegt
-- das Fenster dort; sonst unter (oder über) dem Chat, wenn die Höhe reicht; sonst die ganze Fläche
-- (Überlappung ist dann nicht zu vermeiden). Optional bleibt unten ein Streifen (bottomReserve) für das HUD frei.

export type Rect = { x: number, y: number, width: number, height: number }

export type Area = {
	rect: Rect,
	mode: string, -- "full", "besideChat" oder "belowChat" (oder "aboveChat" bei Chat unten)
}

local WindowLayout = {}

-- Kleinste Rechteckfläche, die beide Rechtecke enthält; nil-Teile werden ignoriert.
function WindowLayout.union(a: Rect?, b: Rect?): Rect?
	if a == nil then
		return b
	end
	if b == nil then
		return a
	end
	local left = math.min(a.x, b.x)
	local top = math.min(a.y, b.y)
	local right = math.max(a.x + a.width, b.x + b.width)
	local bottom = math.max(a.y + a.height, b.y + b.height)
	return { x = left, y = top, width = right - left, height = bottom - top }
end

-- viewWidth/viewHeight: Größe des ScreenGui. chat: Rechteck des Chats (nil = kein Chat). margin: Abstand
-- zum Chat. minWidth/minHeight: kleinste brauchbare Fensterfläche.
function WindowLayout.area(
	viewWidth: number,
	viewHeight: number,
	chat: Rect?,
	margin: number,
	minWidth: number,
	minHeight: number,
	bottomReserve: number?
): Area
	-- Unterer Streifen gehört dem HUD (EXP-Leiste, Skill-Leiste, Knöpfe); bleibt dafür zu wenig Höhe, entfällt er.
	local reserve = bottomReserve or 0
	if reserve < 0 or viewHeight - reserve < minHeight then
		reserve = 0
	end
	viewHeight -= reserve
	local full: Rect = { x = 0, y = 0, width = viewWidth, height = viewHeight }
	if chat == nil or chat.width <= 0 or chat.height <= 0 then
		return { rect = full, mode = "full" }
	end
	-- Chat ganz außerhalb des Bildschirms oder ohne Überlappung mit der Mitte: nichts zu tun.
	if
		chat.x >= viewWidth
		or chat.y >= viewHeight
		or chat.x + chat.width <= 0
		or chat.y + chat.height <= 0
	then
		return { rect = full, mode = "full" }
	end

	local chatOnLeft = chat.x + chat.width / 2 < viewWidth / 2
	local chatOnTop = chat.y + chat.height / 2 < viewHeight / 2

	local sideX = if chatOnLeft then chat.x + chat.width + margin else 0
	local sideWidth = if chatOnLeft then viewWidth - sideX else chat.x - margin
	if sideWidth >= minWidth then
		return {
			rect = { x = sideX, y = 0, width = sideWidth, height = viewHeight },
			mode = "besideChat",
		}
	end

	local rowY = if chatOnTop then chat.y + chat.height + margin else 0
	local rowHeight = if chatOnTop then viewHeight - rowY else chat.y - margin
	if rowHeight >= minHeight then
		return {
			rect = { x = 0, y = rowY, width = viewWidth, height = rowHeight },
			mode = if chatOnTop then "belowChat" else "aboveChat",
		}
	end
	return { rect = full, mode = "full" }
end

return WindowLayout
