--!strict
-- Only one gameplay menu is open at a time (Mochila, Ciências, the book
-- page). Opening one closes the other, blocks gameplay actions through
-- ActionInput and, with a gamepad, selects the menu's first button. The B
-- button closes the open menu.
--
--   Menus.register("Mochila", hideMochila) -- hides the UI, nothing else
--   Menus.open("Mochila", firstButton)
--   Menus.close("Mochila")

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local ActionInput = require(script.Parent.Parent:WaitForChild("Input"):WaitForChild("ActionInput"))

local Menus = {}

local hiders: { [string]: () -> () } = {}
local current: string? = nil
local started = false

function Menus.usingGamepad(): boolean
	local last = UserInputService:GetLastInputType()
	return string.find(last.Name, "Gamepad", 1, true) ~= nil
end

-- `hide` makes the menu's UI invisible; Menus calls it when the menu closes.
function Menus.register(name: string, hide: () -> ())
	hiders[name] = hide
end

function Menus.isOpen(name: string): boolean
	return current == name
end

function Menus.current(): string?
	return current
end

-- Points the gamepad selection at a button of the open menu.
function Menus.select(object: GuiObject?)
	if object and Menus.usingGamepad() then
		GuiService.SelectedObject = object
	end
end

function Menus.close(name: string)
	if current ~= name then
		return
	end
	current = nil
	ActionInput.unblock(name)
	GuiService.SelectedObject = nil
	local hide = hiders[name]
	if hide then
		hide()
	end
end

function Menus.open(name: string, firstSelection: GuiObject?)
	local open = current
	if open == name then
		Menus.select(firstSelection)
		return
	end
	if open then
		Menus.close(open)
	end
	current = name
	ActionInput.block(name)
	Menus.select(firstSelection)
end

function Menus.start()
	if started then
		return
	end
	started = true
	UserInputService.InputBegan:Connect(function(input)
		local open = current
		if open and input.KeyCode == Enum.KeyCode.ButtonB then
			-- Deferred, so ActionInput still sees the menu open for this
			-- press and B does not also dash.
			task.defer(Menus.close, open)
		end
	end)
end

return Menus
