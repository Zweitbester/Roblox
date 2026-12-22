--!strict
-- WindowManager: Fensterstapel und gemeinsame Zurück-Taste (T-0038). Jedes Fenster meldet beim Öffnen
-- (opened) und Schließen (closed). Das oberste Fenster schließt über:
--   * B (Gamepad) und Rücktaste (Tastatur): ContextActionService, nur gebunden, solange ein Fenster offen ist;
--   * Esc: Roblox reserviert Esc für sein Menü, ContextActionService erreicht es nicht. Deshalb hört der
--     Manager auf das Ereignis MenuOpened des GuiService: öffnet sich das Menü durch Esc (Taste gerade
--     gedrückt) und ist ein Fenster offen, wird das oberste Fenster geschlossen und das Roblox-Menü sofort
--     wieder zugemacht (SetMenuIsOpen(false)). Ohne offenes Fenster bleibt Esc unberührt (Roblox-Menü).
--     Das Menü per Knopf (Symbol oben links) bleibt immer erreichbar.
-- Es ist immer nur ein Fenster offen: Ein neu geöffnetes schließt die anderen (T-0056).
-- Nur Navigation; keine Spiel-Logik.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local InputPriority = require(script.Parent.InputPriority)
local WindowStack = require(ReplicatedStorage.Shared.WindowStack)

local ACTION = "WindowStackBack"
local ESCAPE_RECENT_SECONDS = 0.5 -- so kurz darf der Esc-Druck zurückliegen, wenn MenuOpened feuert

local stack = WindowStack.new()
local closers: { [string]: () -> () } = {}
local bound = false
local lastEscapePress = -math.huge
local lastEscapeHandled = -math.huge

local WindowManager = {}

-- Schließt das oberste Fenster; false, wenn keines offen ist.
local function closeTop(): boolean
	local id = WindowStack.top(stack)
	if id == nil then
		return false
	end
	local close = closers[id]
	if close then
		close()
	end
	return true
end

local function onBack(
	_name: string,
	state: Enum.UserInputState,
	input: InputObject
): Enum.ContextActionResult
	if state ~= Enum.UserInputState.Begin then
		return Enum.ContextActionResult.Sink
	end
	if input.KeyCode == Enum.KeyCode.Escape then
		lastEscapeHandled = os.clock() -- Esc hat uns doch erreicht: MenuOpened darf kein zweites Fenster schließen
	end
	if closeTop() then
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end

local function bind()
	if bound then
		return
	end
	bound = true
	ContextActionService:BindActionAtPriority(
		ACTION,
		onBack,
		false,
		InputPriority.value,
		Enum.KeyCode.Backspace,
		Enum.KeyCode.ButtonB
	)
end

local function unbind()
	if not bound then
		return
	end
	bound = false
	ContextActionService:UnbindAction(ACTION)
end

-- close: wird bei Esc/B aufgerufen und soll das Fenster schließen (oder einen Unterdialog; das Fenster
-- bleibt dann im Stapel, bis es sich wirklich schließt und closed meldet).
function WindowManager.opened(id: string, close: () -> ())
	closers[id] = close
	WindowStack.push(stack, id)
	bind()
	-- Nur ein Fenster zugleich (T-0056). Ein zweiter Aufruf, falls der erste nur eine Rückfrage abgebrochen hat.
	for _, other in WindowStack.others(stack, id) do
		for _ = 1, 2 do
			local closeOther = closers[other]
			if closeOther == nil then
				break
			end
			closeOther()
		end
	end
end

-- Steuerkreuz während der Auswahl in einem offenen Fenster: gehört der Navigation, nicht den
-- Fenster-Tasten. Geschlossen wird dann mit B.
function WindowManager.isNavigating(keyCode: Enum.KeyCode): boolean
	return WindowStack.count(stack) > 0
		and GuiService.SelectedObject ~= nil
		and string.sub(keyCode.Name, 1, 4) == "DPad"
end

function WindowManager.closed(id: string)
	closers[id] = nil
	WindowStack.remove(stack, id)
	if WindowStack.count(stack) == 0 then
		unbind()
	end
end

function WindowManager.top(): string?
	return WindowStack.top(stack)
end

-- Esc-Druck merken (auch wenn Roblox ihn als verarbeitet meldet).
UserInputService.InputBegan:Connect(function(input: InputObject, _processed: boolean)
	if input.KeyCode == Enum.KeyCode.Escape then
		lastEscapePress = os.clock()
	end
end)

GuiService.MenuOpened:Connect(function()
	local now = os.clock()
	local byEscape = UserInputService:IsKeyDown(Enum.KeyCode.Escape)
		or now - lastEscapePress < ESCAPE_RECENT_SECONDS
	if not byEscape or now - lastEscapeHandled < ESCAPE_RECENT_SECONDS then
		return
	end
	if closeTop() then
		lastEscapeHandled = now
		pcall(function()
			GuiService:SetMenuIsOpen(false)
		end)
	end
end)

return WindowManager
