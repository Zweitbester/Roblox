--!strict
-- UiKit: kleine Bauhilfen für UI-Code (Instanzen mit Eigenschaften, Rahmen, Beschriftung, Schaltfläche) im
-- gemeinsamen Stil (UiTheme). Wird von der Skill-Leiste und dem Skillbaum genutzt (T-0019).

local UiTheme = require(script.Parent.UiTheme)

local colors = UiTheme.colors
local sizes = UiTheme.size

local UiKit = {}

-- Erzeugt eine Instanz, setzt die Eigenschaften und hängt sie zuletzt an parent.
function UiKit.new(className: string, props: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(className)
	for name, value in props do
		instance[name] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

function UiKit.addCorner(parent: Instance): UICorner
	return UiKit.new("UICorner", { CornerRadius = UDim.new(0, sizes.corner) }, parent)
end

function UiKit.addStroke(parent: Instance, color: Color3, thickness: number): UIStroke
	return UiKit.new("UIStroke", {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

function UiKit.addPadding(parent: Instance, amount: number)
	UiKit.new("UIPadding", {
		PaddingTop = UDim.new(0, amount),
		PaddingBottom = UDim.new(0, amount),
		PaddingLeft = UDim.new(0, amount),
		PaddingRight = UDim.new(0, amount),
	}, parent)
end

-- Beschriftung ohne Hintergrund; props überschreibt die Voreinstellung.
function UiKit.label(props: { [string]: any }, parent: Instance?): TextLabel
	local base: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = UiTheme.font,
		TextColor3 = colors.text,
		TextSize = UiTheme.textSize.body,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
	}
	for key, value in props do
		base[key] = value
	end
	return UiKit.new("TextLabel", base, parent)
end

-- Schaltfläche mit Rahmen; Größe und Text setzt der Aufrufer.
function UiKit.button(name: string, parent: Instance?): TextButton
	local b: TextButton = UiKit.new("TextButton", {
		Name = name,
		AutoButtonColor = true,
		BackgroundColor3 = colors.surfaceRaised,
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.button,
		TextColor3 = colors.text,
		TextWrapped = true,
	}, parent)
	UiKit.addCorner(b)
	UiKit.addStroke(b, colors.textMuted, sizes.stroke)
	return b
end

-- Setzt eine Eigenschaft nur bei Änderung (spart Arbeit beim Zeichnen jedes Bildes).
function UiKit.set(instance: any, property: string, value: any)
	if instance[property] ~= value then
		instance[property] = value
	end
end

-- Ist die letzte Eingabe ein Gamepad?
function UiKit.isGamepadInput(inputType: Enum.UserInputType): boolean
	return string.sub(inputType.Name, 1, 7) == "Gamepad"
end

return UiKit
