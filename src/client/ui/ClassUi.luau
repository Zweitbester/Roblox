--!strict
-- ClassUi: Verbindung zwischen Klassenfenster (Classes.client) und Skill-Oberfläche (SkillBar.client), damit
-- Knopf, Taste und das jeweils andere Fenster einander nicht im Weg stehen (T-0034). Keine Darstellung.

local ClassUi = {}

local toggleWindow: (() -> ())? = nil
local hideWindow: (() -> ())? = nil
local hideOthers: { () -> () } = {}

-- Das Klassenfenster meldet seine Schnittstelle an (einmal, beim Start).
function ClassUi.register(toggle: () -> (), hide: () -> ())
	toggleWindow = toggle
	hideWindow = hide
end

-- Andere Fenster (Skillbaum) melden, wie sie sich schließen lassen.
function ClassUi.registerOther(hide: () -> ())
	table.insert(hideOthers, hide)
end

-- Klassenfenster öffnen oder schließen; beim Öffnen schließen sich die anderen Fenster.
function ClassUi.toggle()
	if toggleWindow == nil then
		return
	end
	for _, hide in hideOthers do
		hide()
	end
	toggleWindow()
end

-- Klassenfenster schließen (z. B. wenn der Skillbaum öffnet).
function ClassUi.hide()
	if hideWindow then
		hideWindow()
	end
end

return ClassUi
