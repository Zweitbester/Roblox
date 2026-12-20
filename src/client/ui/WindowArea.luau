--!strict
-- WindowArea: hält Fenster aus dem Bereich des Roblox-Chats (T-0038). attach legt eine Fläche an, in der das
-- Fenster liegt; sie passt sich der Chat-Größe (TextChatService) und der Bildschirmgröße an. Die Rechnung
-- steht in Shared.WindowLayout. Ohne lesbaren Chat gilt eine Ersatzfläche (UiTheme.chatFallback).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local UiKit = require(script.Parent.UiKit)
local UiTheme = require(script.Parent.UiTheme)
local WindowLayout = require(ReplicatedStorage.Shared.WindowLayout)

local MIN_SANE = 120

local WindowArea = {}

-- Rechteck einer Chat-Konfiguration in Bildschirmpixeln oder nil.
local function configRect(config: Instance?): WindowLayout.Rect?
	if config == nil then
		return nil
	end
	local ok, rect = pcall(function(): WindowLayout.Rect?
		local c = config :: any
		if c.Enabled == false then
			return nil
		end
		local position: Vector2 = c.AbsolutePosition
		local size: Vector2 = c.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return nil -- noch nicht gelayoutet
		end
		return { x = position.X, y = position.Y, width = size.X, height = size.Y }
	end)
	if ok then
		return rect
	end
	return nil
end

-- Chat-Rechteck (Fenster plus Eingabeleiste) in Bildschirmpixeln oder nil.
local function chatRect(viewWidth: number, viewHeight: number): WindowLayout.Rect?
	if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
		local window = configRect(TextChatService:FindFirstChildOfClass("ChatWindowConfiguration"))
		local bar = configRect(TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration"))
		local merged = WindowLayout.union(window, bar)
		if merged and merged.width > 0 and merged.height > 0 then
			return merged
		end
	end
	local fallback = UiTheme.chatFallback
	return {
		x = 0,
		y = 0,
		width = viewWidth * fallback.width,
		height = viewHeight * fallback.height,
	}
end

-- Legt unter parent eine Fläche an (Name "Area") und gibt sie samt refresh zurück. refresh berechnet die Lage neu.
function WindowArea.attach(gui: ScreenGui, parent: Instance): (Frame, () -> ())
	local area: Frame = UiKit.new("Frame", {
		Name = "Area",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	-- Ursprung des ScreenGui in Bildschirmpixeln. ScreenGui hat keine AbsolutePosition (Fehler der ersten
	-- Fassung: Lesen warf, Fenster öffnete nicht); die Lage liefert die volle Fläche darunter (parent).
	local function origin(): Vector2
		local ok, position = pcall(function(): Vector2
			return (parent :: any).AbsolutePosition
		end)
		if ok and typeof(position) == "Vector2" then
			return position
		end
		return Vector2.zero
	end
	local function compute()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		local rect = chatRect(size.X, size.Y)
		if rect then
			local from = origin()
			rect = {
				x = rect.x - from.X,
				y = rect.y - from.Y,
				width = rect.width,
				height = rect.height,
			}
		end
		local result = WindowLayout.area(
			size.X,
			size.Y,
			rect,
			UiTheme.size.gap,
			UiTheme.size.windowMinWidth,
			UiTheme.size.windowMinHeight,
			UiTheme.size.hudBottomReserve * UiTheme.scaleFor(size.Y)
		)
		local r = result.rect
		if r.width < MIN_SANE or r.height < MIN_SANE then
			r = { x = 0, y = 0, width = size.X, height = size.Y } -- Schutz: Fenster nie unsichtbar klein
		end
		area.Position = UDim2.fromOffset(r.x, r.y)
		area.Size = UDim2.fromOffset(r.width, r.height)
	end
	-- Ein Fehler in der Flächenberechnung darf nie ein Fenster am Öffnen hindern: protokollieren, Vollbild lassen.
	local function refresh()
		local ok, err = pcall(compute)
		if not ok then
			warn("[WindowArea] " .. tostring(err))
			area.Position = UDim2.fromOffset(0, 0)
			area.Size = UDim2.fromScale(1, 1)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
	for _, className in { "ChatWindowConfiguration", "ChatInputBarConfiguration" } do
		local config = TextChatService:FindFirstChildOfClass(className)
		if config then
			for _, property in { "AbsoluteSize", "AbsolutePosition", "Enabled" } do
				pcall(function()
					config:GetPropertyChangedSignal(property):Connect(refresh)
				end)
			end
		end
	end
	area.Parent = parent
	return area, refresh
end

return WindowArea
