--[[
	MOUSE (Myriagone) — ESP / Keys / Auto-Win / Invisibility / Infinite Stamina
	Invisibility core from helloCCPD's MM2 script, collision stripped + floor snap added.
	UI: Rayfield by Sirius, with a built-in fallback window.

	Engine order: sirius.menu -> GitHub raw (pinned) -> GitHub raw (main) -> built-in UI
]]

print("[Venice:MOUSE] start")

if not game:IsLoaded() then game.Loaded:Wait() end
task.wait(0.5)

local Players          = game:GetService("Players")
local RunService       = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting         = game:GetService("Lighting")
local LocalPlayer      = Players.LocalPlayer

-- =====================================================================
-- CONFIG
-- =====================================================================
local C = {
	MonsterEsp = false, PlayerEsp = false, FriendEsp = true, KeyEsp = false,
	Tracers = false, ShowDistance = true, SafeDistance = 65,
	Invis = false, FriendPin = false, Noclip = false, AutoPrompts = false,
	InfiniteStamina = false, WalkSpeed = 16, SpeedFloor = 16,
	ExtraKeywords = "mouse",
}

local MONSTER_WORDS = { "mouse", "mickey", "minnie", "entity", "monster", "stalker", "steamboat", "chaser", "rat" }
local KEY_WORDS = { "key", "keys", "keycard" }
local STAMINA_WORDS = { "stamina", "stam", "energy", "endurance", "sprint", "boost" }
local COLORS = {
	Monster = Color3.fromRGB(255, 60, 60),
	Friend  = Color3.fromRGB(60, 255, 120),
	Player  = Color3.fromRGB(80, 170, 255),
	Key     = Color3.fromRGB(255, 215, 0),
}
local VALID_LIMBS = {
	["Head"] = true, ["Torso"] = true, ["UpperTorso"] = true, ["LowerTorso"] = true,
	["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true,
	["LeftUpperArm"] = true, ["LeftLowerArm"] = true, ["LeftHand"] = true,
	["RightUpperArm"] = true, ["RightLowerArm"] = true, ["RightHand"] = true,
	["LeftUpperLeg"] = true, ["LeftLowerLeg"] = true, ["LeftFoot"] = true,
	["RightUpperLeg"] = true, ["RightLowerLeg"] = true, ["RightFoot"] = true,
}

local espData, connected, staminaValues, staminaMax = {}, {}, {}, {}
local monsterModels = {}
local savedPos, lastSave, antiAfk = nil, 0, false
local builtGui = nil

local Invis = {
	on = false, mapCF = nil, mapVel = Vector3.zero, skyCF = nil,
	savedParts = {}, savedDecals = {}, savedEffects = {},
	outline = nil, limbs = nil, outHum = nil, outHRP = nil,
	conn = nil, hb = nil, savedHip = nil,
}

local function log(...) print("[Venice:MOUSE]", ...) end
local function notify(title, text) log(title .. ":", text) end

local function getChar() return LocalPlayer.Character end
local function getHRP()
	local c = getChar()
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum()
	local c = getChar()
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function mapPos()
	local hrp = getHRP()
	if Invis.on and Invis.mapCF then return Invis.mapCF.Position end
	return hrp and hrp.Position or Vector3.zero
end

local function keywords()
	local list = {}
	for _, w in ipairs(MONSTER_WORDS) do table.insert(list, w) end
	for w in string.gmatch(C.ExtraKeywords or "", "[^,%s]+") do
		if #w > 1 then table.insert(list, string.lower(w)) end
	end
	return list
end

local function matches(name, list)
	name = string.lower(name or "")
	for _, w in ipairs(list) do
		if string.find(name, w, 1, true) then return true end
	end
	return false
end

local function isPlayerChar(inst)
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character and (p.Character == inst or inst:IsDescendantOf(p.Character)) then return true end
	end
	return false
end

-- =====================================================================
-- UI BACKEND
-- =====================================================================
local MIRRORS = {
	"https://sirius.menu/rayfield",
	"https://raw.githubusercontent.com/SiriusSoftwareLtd/Rayfield/main/source.lua",
	"https://raw.githubusercontent.com/SiriusSoftwareLtd/Rayfield/master/source.lua",
}

local Rayfield, engineName, loadErrors = nil, nil, {}

local function tryLoadRayfield()
	for _, url in ipairs(MIRRORS) do
		local ok, res = pcall(function()
			return loadstring(game:HttpGet(url, true))()
		end)
		if ok and type(res) == "table" and type(res.CreateWindow) == "function" then
			return res
		end
		table.insert(loadErrors, url .. " -> " .. tostring(res))
		log("mirror failed:", url, res)
	end
	return nil
end

Rayfield = tryLoadRayfield()

local Tabs = {}

local function buildFallbackUI()
	local parent
	if type(gethui) == "function" then
		local ok, h = pcall(gethui)
		if ok and h then parent = h end
	end
	if not parent then parent = LocalPlayer:WaitForChild("PlayerGui") end

	local gui = Instance.new("ScreenGui")
	gui.Name = "VeniceMOUSE"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 999999
	if not pcall(function() gui.Parent = parent end) then
		gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	end
	builtGui = gui

	local main = Instance.new("Frame")
	main.Size = UDim2.fromOffset(340, 420)
	main.Position = UDim2.new(0.5, 0, 0.5, 0)
	main.AnchorPoint = Vector2.new(0.5, 0.5)
	main.BackgroundColor3 = Color3.fromRGB(24, 26, 30)
	main.BorderSizePixel = 0
	main.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = main

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 30)
	title.BackgroundColor3 = Color3.fromRGB(34, 38, 44)
	title.BorderSizePixel = 0
	title.Text = "  MOUSE | Venice"
	title.TextColor3 = Color3.fromRGB(235, 235, 235)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = main
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(0, 8)
	tc.Parent = title

	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(30, 30)
	close.Position = UDim2.new(1, -30, 0, 0)
	close.BackgroundTransparency = 1
	close.Text = "X"
	close.TextColor3 = Color3.fromRGB(235, 100, 100)
	close.Font = Enum.Font.GothamBold
	close.TextSize = 14
	close.Parent = title
	close.MouseButton1Click:Connect(function() gui.Enabled = not gui.Enabled end)

	local dragging, dragStart, startPos
	title.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = i.Position
			startPos = main.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			local d = i.Position - dragStart
			main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)

	local bar = Instance.new("ScrollingFrame")
	bar.Size = UDim2.new(1, -12, 0, 26)
	bar.Position = UDim2.fromOffset(6, 36)
	bar.BackgroundTransparency = 1
	bar.BorderSizePixel = 0
	bar.ScrollBarThickness = 2
	bar.ScrollDirection = Enum.ScrollDirection.Horizontal
	bar.CanvasSize = UDim2.new(0, 0, 0, 0)
	bar.AutomaticCanvasSize = Enum.AutomaticSize.X
	bar.Parent = main
	local bl = Instance.new("UIListLayout")
	bl.FillDirection = Enum.FillDirection.Horizontal
	bl.Padding = UDim.new(0, 4)
	bl.Parent = bar

	local holder = Instance.new("Frame")
	holder.Size = UDim2.new(1, -12, 1, -70)
	holder.Position = UDim2.fromOffset(6, 64)
	holder.BackgroundTransparency = 1
	holder.Parent = main

	local pages = {}
	local function showPage(page, btn)
		for _, p in ipairs(pages) do p.frame.Visible = false end
		for _, p in ipairs(pages) do
			p.btn.BackgroundColor3 = p.btn == btn and Color3.fromRGB(0, 120, 210) or Color3.fromRGB(44, 48, 55)
		end
		page.Visible = true
	end

	local function newTab(name)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.fromOffset(74, 24)
		btn.BackgroundColor3 = Color3.fromRGB(44, 48, 55)
		btn.BorderSizePixel = 0
		btn.Text = name
		btn.TextColor3 = Color3.fromRGB(230, 230, 230)
		btn.Font = Enum.Font.GothamSemibold
		btn.TextSize = 11
		btn.Parent = bar
		local c2 = Instance.new("UICorner")
		c2.CornerRadius = UDim.new(0, 5)
		c2.Parent = btn

		local page = Instance.new("ScrollingFrame")
		page.Size = UDim2.fromScale(1, 1)
		page.BackgroundTransparency = 1
		page.BorderSizePixel = 0
		page.ScrollBarThickness = 3
		page.CanvasSize = UDim2.new(0, 0, 0, 0)
		page.AutomaticCanvasSize = Enum.AutomaticSize.Y
		page.Visible = false
		page.Parent = holder
		local pl = Instance.new("UIListLayout")
		pl.Padding = UDim.new(0, 4)
		pl.SortOrder = Enum.SortOrder.LayoutOrder
		pl.Parent = page

		table.insert(pages, { frame = page, btn = btn })
		btn.MouseButton1Click:Connect(function() showPage(page, btn) end)
		if #pages == 1 then showPage(page, btn) end

		local api = {}
		local function row(h)
			local f = Instance.new("Frame")
			f.Size = UDim2.new(1, -6, 0, h)
			f.BackgroundColor3 = Color3.fromRGB(34, 38, 44)
			f.BorderSizePixel = 0
			f.Parent = page
			local c3 = Instance.new("UICorner")
			c3.CornerRadius = UDim.new(0, 5)
			c3.Parent = f
			return f
		end

		api.Section = function(text)
			local l = Instance.new("TextLabel")
			l.Size = UDim2.new(1, -6, 0, 20)
			l.BackgroundTransparency = 1
			l.Text = string.upper(text)
			l.TextColor3 = Color3.fromRGB(120, 170, 220)
			l.Font = Enum.Font.GothamBold
			l.TextSize = 10
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Parent = page
		end

		api.Toggle = function(name, def, _flag, cb)
			local f = row(28)
			local l = Instance.new("TextLabel")
			l.Size = UDim2.new(1, -50, 1, 0)
			l.Position = UDim2.fromOffset(8, 0)
			l.BackgroundTransparency = 1
			l.Text = name
			l.TextColor3 = Color3.fromRGB(225, 225, 225)
			l.Font = Enum.Font.Gotham
			l.TextSize = 11
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Parent = f
			local sw = Instance.new("TextButton")
			sw.Size = UDim2.fromOffset(42, 18)
			sw.Position = UDim2.new(1, -50, 0.5, -9)
			sw.BorderSizePixel = 0
			sw.Font = Enum.Font.GothamBold
			sw.TextSize = 10
			sw.Parent = f
			local sc = Instance.new("UICorner")
			sc.CornerRadius = UDim.new(0, 4)
			sc.Parent = sw
			local state = def and true or false
			local function paint()
				sw.BackgroundColor3 = state and Color3.fromRGB(0, 150, 90) or Color3.fromRGB(70, 74, 80)
				sw.Text = state and "ON" or "OFF"
				sw.TextColor3 = Color3.fromRGB(240, 240, 240)
			end
			paint()
			sw.MouseButton1Click:Connect(function()
				state = not state
				paint()
				pcall(cb, state)
			end)
		end

		api.Button = function(name, cb)
			local b = Instance.new("TextButton")
			b.Size = UDim2.new(1, -6, 0, 28)
			b.BackgroundColor3 = Color3.fromRGB(0, 100, 175)
			b.BorderSizePixel = 0
			b.Text = name
			b.TextColor3 = Color3.fromRGB(240, 240, 240)
			b.Font = Enum.Font.GothamSemibold
			b.TextSize = 11
			b.Parent = page
			local c4 = Instance.new("UICorner")
			c4.CornerRadius = UDim.new(0, 5)
			c4.Parent = b
			b.MouseButton1Click:Connect(function() pcall(cb) end)
		end

		api.Slider = function(name, min, max, inc, def, suffix, _flag, cb)
			local f = row(30)
			local l = Instance.new("TextLabel")
			l.Size = UDim2.new(1, -110, 1, 0)
			l.Position = UDim2.fromOffset(8, 0)
			l.BackgroundTransparency = 1
			l.Text = name
			l.TextColor3 = Color3.fromRGB(225, 225, 225)
			l.Font = Enum.Font.Gotham
			l.TextSize = 11
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Parent = f
			local val = def
			local minus = Instance.new("TextButton")
			minus.Size = UDim2.fromOffset(20, 20)
			minus.Position = UDim2.new(1, -84, 0.5, -10)
			minus.BackgroundColor3 = Color3.fromRGB(60, 64, 70)
			minus.BorderSizePixel = 0
			minus.Text = "-"
			minus.TextColor3 = Color3.fromRGB(240, 240, 240)
			minus.Font = Enum.Font.GothamBold
			minus.Parent = f
			local disp = Instance.new("TextLabel")
			disp.Size = UDim2.fromOffset(46, 20)
			disp.Position = UDim2.new(1, -62, 0.5, -10)
			disp.BackgroundTransparency = 1
			disp.Text = tostring(val) .. (suffix or "")
			disp.TextColor3 = Color3.fromRGB(200, 220, 240)
			disp.Font = Enum.Font.GothamBold
			disp.TextSize = 10
			disp.Parent = f
			local plus = Instance.new("TextButton")
			plus.Size = UDim2.fromOffset(20, 20)
			plus.Position = UDim2.new(1, -24, 0.5, -10)
			plus.BackgroundColor3 = Color3.fromRGB(60, 64, 70)
			plus.BorderSizePixel = 0
			plus.Text = "+"
			plus.TextColor3 = Color3.fromRGB(240, 240, 240)
			plus.Font = Enum.Font.GothamBold
			plus.Parent = f
			local function set(v)
				val = math.clamp(v, min, max)
				disp.Text = tostring(val) .. (suffix or "")
				pcall(cb, val)
			end
			minus.MouseButton1Click:Connect(function() set(val - inc) end)
			plus.MouseButton1Click:Connect(function() set(val + inc) end)
		end

		api.Input = function(name, def, ph, _flag, cb)
			local f = row(46)
			local l = Instance.new("TextLabel")
			l.Size = UDim2.new(1, -12, 0, 16)
			l.Position = UDim2.fromOffset(8, 0)
			l.BackgroundTransparency = 1
			l.Text = name
			l.TextColor3 = Color3.fromRGB(225, 225, 225)
			l.Font = Enum.Font.Gotham
			l.TextSize = 10
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Parent = f
			local box = Instance.new("TextBox")
			box.Size = UDim2.new(1, -16, 0, 22)
			box.Position = UDim2.fromOffset(8, 18)
			box.BackgroundColor3 = Color3.fromRGB(26, 29, 33)
			box.BorderSizePixel = 0
			box.Text = def or ""
			box.PlaceholderText = ph or ""
			box.TextColor3 = Color3.fromRGB(230, 230, 230)
			box.Font = Enum.Font.Gotham
			box.TextSize = 11
			box.ClearTextOnFocus = false
			box.Parent = f
			box.FocusLost:Connect(function() pcall(cb, box.Text) end)
		end

		return api
	end

	Tabs.new = newTab
	return gui
end

local function buildRayfieldUI()
	local ok, win = pcall(Rayfield.CreateWindow, Rayfield, {
		Name = "MOUSE | Venice",
		LoadingTitle = "MOUSE",
		LoadingSubtitle = "ESP · Keys · Invisibility · Stamina",
		Theme = "DarkBlue",
		ConfigurationSaving = { Enabled = false },
		KeySystem = false,
	})
	if not ok or not win then
		table.insert(loadErrors, "CreateWindow -> " .. tostring(win))
		pcall(function() Rayfield:Destroy() end)
		return false
	end

	local function tab(name)
		local t = win:CreateTab(name, 4483362458)
		return {
			Section = function(n) t:CreateSection(n) end,
			Toggle = function(n, d, f, cb) t:CreateToggle({ Name = n, CurrentValue = d, Flag = f, Callback = cb }) end,
			Button = function(n, cb) t:CreateButton({ Name = n, Callback = cb }) end,
			Slider = function(n, min, max, inc, d, suf, f, cb)
				t:CreateSlider({ Name = n, Range = { min, max }, Increment = inc, CurrentValue = d, Suffix = suf, Flag = f, Callback = cb })
			end,
			Input = function(n, d, ph, f, cb)
				t:CreateInput({ Name = n, CurrentValue = d, PlaceholderText = ph, RemoveTextAfterFocusLost = false, Flag = f, Callback = cb })
			end,
		}
	end

	Tabs.Visuals = tab("Visuals")
	Tabs.Keys = tab("Keys & Win")
	Tabs.Protect = tab("Protection")
	Tabs.Player = tab("Player")
	Tabs.Debug = tab("Debug")
	return true
end

if Rayfield then
	engineName = "Rayfield"
	if not buildRayfieldUI() then Rayfield = nil end
end

if not Rayfield then
	engineName = "built-in UI (Rayfield unavailable)"
	pcall(buildFallbackUI)
	local nt = Tabs.new
	Tabs.Visuals = nt("Visuals")
	Tabs.Keys = nt("Keys")
	Tabs.Protect = nt("Protect")
	Tabs.Player = nt("Player")
	Tabs.Debug = nt("Debug")
end

log("UI engine:", engineName)
if #loadErrors > 0 then log("loader notes:", table.concat(loadErrors, " | ")) end

-- =====================================================================
-- ESP
-- =====================================================================
local function worldToScreen(pos)
	local cam = workspace.CurrentCamera
	local sp, on = cam:WorldToViewportPoint(pos)
	if not on then return nil end
	return Vector2.new(sp.X, sp.Y)
end

local function buildEsp(model, color, labelText)
	if espData[model] then return end
	local e = { color = color }
	local hl = Instance.new("Highlight")
	hl.Name = "V_ESP"
	hl.FillColor = color
	hl.FillTransparency = 0.55
	hl.OutlineColor = color
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Adornee = model
	hl.Parent = model
	e.hl = hl

	if C.ShowDistance then
		local part = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart") or model:FindFirstChildWhichIsA("BasePart", true)
		if part then
			local bb = Instance.new("BillboardGui")
			bb.Name = "V_LBL"
			bb.AlwaysOnTop = true
			bb.Size = UDim2.fromOffset(220, 32)
			bb.StudsOffset = Vector3.new(0, 3.2, 0)
			bb.Adornee = part
			bb.Parent = part
			local txt = Instance.new("TextLabel")
			txt.BackgroundTransparency = 1
			txt.Size = UDim2.fromScale(1, 1)
			txt.Font = Enum.Font.GothamBold
			txt.TextSize = 13
			txt.TextColor3 = color
			txt.TextStrokeTransparency = 0.35
			txt.Text = labelText or model.Name
			txt.Parent = bb
			e.bb, e.txt = bb, txt
		end
	end

	if C.Tracers and type(Drawing) == "table" then
		local ok, line = pcall(function()
			local l = Drawing.new("Line")
			l.Thickness = 1.6
			l.Color = color
			l.Visible = false
			return l
		end)
		if ok then e.tracer = line end
	end

	espData[model] = e
end

local function destroyEsp(model)
	local e = espData[model]
	if not e then return end
	if e.hl then e.hl:Destroy() end
	if e.bb then e.bb:Destroy() end
	if e.tracer then pcall(function() e.tracer:Remove() end) end
	espData[model] = nil
end

local function clearEsp()
	for m in pairs(espData) do destroyEsp(m) end
end

local function refreshMonsterCache()
	monsterModels = {}
	local words = keywords()
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Model") and not isPlayerChar(d) and matches(d.Name, words) and d:FindFirstChildWhichIsA("BasePart", true) then
			table.insert(monsterModels, d)
		end
	end
end

local function syncEsp()
	refreshMonsterCache()
	local wanted = {}
	if C.MonsterEsp then
		for _, m in ipairs(monsterModels) do wanted[m] = { color = COLORS.Monster, label = "MOUSE" } end
	end
	if C.PlayerEsp or C.FriendEsp then
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer and plr.Character then
				local fr = false
				pcall(function() fr = LocalPlayer:IsFriendsWith(plr.UserId) end)
				if (fr and C.FriendEsp) or (not fr and C.PlayerEsp) then
					wanted[plr.Character] = { color = fr and COLORS.Friend or COLORS.Player, label = plr.DisplayName }
				end
			end
		end
	end
	if C.KeyEsp then
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") and matches(d.Name, KEY_WORDS) and not isPlayerChar(d) then
				wanted[d] = { color = COLORS.Key, label = "KEY" }
			end
		end
	end
	for m, info in pairs(wanted) do
		if not espData[m] then buildEsp(m, info.color, info.label) end
	end
	for m in pairs(espData) do
		if not wanted[m] then destroyEsp(m) end
	end
end

task.spawn(function()
	while true do
		task.wait(0.1)
		local cam = workspace.CurrentCamera
		local origin = mapPos()
		local vp = cam.ViewportSize
		for model, e in pairs(espData) do
			if not model.Parent then
				destroyEsp(model)
			else
				local part = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart") or model:FindFirstChildWhichIsA("BasePart", true)
				local pos = part and part.Position
				if e.txt and pos then
					local base = string.match(e.txt.Text, "^[^%[]*") or e.txt.Text
					e.txt.Text = string.format("%s[%dm]", base, math.floor((pos - origin).Magnitude))
				end
				if e.tracer then
					local sp = pos and worldToScreen(pos)
					if sp and vp.X > 0 then
						e.tracer.From = Vector2.new(vp.X / 2, vp.Y)
						e.tracer.To = sp
						e.tracer.Visible = true
					else
						e.tracer.Visible = false
					end
				end
			end
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(0.8)
		pcall(syncEsp)
	end
end)

-- =====================================================================
-- INVISIBILITY  (core from helloCCPD/MM2-OP-SCRIPT, collision removed)
-- =====================================================================
local function cleanupOutline()
	if Invis.outline then Invis.outline:Destroy() end
	Invis.outline, Invis.limbs, Invis.outHum, Invis.outHRP = nil, nil, nil, nil
end

local function buildOutline(char, hrp, hum)
	cleanupOutline()
	local m = Instance.new("Model")
	m.Name = "V_InvisOutline"

	local oHRP = Instance.new("Part")
	oHRP.Name = "HumanoidRootPart"
	oHRP.Size = Vector3.new(0.05, 0.05, 0.05)
	oHRP.CFrame = hrp.CFrame
	oHRP.Anchored = true
	oHRP.CanCollide = false
	oHRP.CanTouch = false
	oHRP.CanQuery = false
	oHRP.CastShadow = false
	oHRP.Transparency = 1
	oHRP.Parent = m

	local nc = Instance.new("NoCollisionConstraint")
	nc.Part0 = oHRP
	nc.Part1 = hrp
	nc.Parent = oHRP

	local oh = Instance.new("Humanoid")
	oh.Name = "Humanoid"
	oh.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	oh.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	oh.EvaluateStateMachine = false
	if hum then
		pcall(function()
			oh.RigType = hum.RigType
			oh.HipHeight = hum.HipHeight
		end)
	end
	oh.Parent = m

	local limbs = Instance.new("Model")
	limbs.Name = "Limbs"
	limbs.Parent = m

	local hl = Instance.new("Highlight")
	hl.Name = "OutlineHighlight"
	hl.FillColor = Color3.fromRGB(0, 255, 255)
	hl.OutlineColor = Color3.fromRGB(0, 255, 255)
	hl.FillTransparency = 1
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Adornee = limbs
	hl.Parent = limbs

	for _, part in ipairs(char:GetChildren()) do
		if part:IsA("BasePart") and VALID_LIMBS[part.Name] then
			local proxy = Instance.new("Part")
			proxy.Name = "Outline_" .. part.Name
			proxy.Size = part.Size
			proxy.CFrame = part.CFrame
			proxy.Anchored = true
			proxy.CanCollide = false
			proxy.CanTouch = false
			proxy.CanQuery = false
			proxy.CastShadow = false
			proxy.Material = Enum.Material.SmoothPlastic
			proxy.Color = Color3.fromRGB(0, 255, 255)
			proxy.Transparency = 0.95
			proxy.Parent = limbs

			local lnc = Instance.new("NoCollisionConstraint")
			lnc.Part0 = proxy
			lnc.Part1 = hrp
			lnc.Parent = proxy

			if part:IsA("MeshPart") and part.MeshId ~= "" then
				local sm = Instance.new("SpecialMesh")
				sm.MeshType = Enum.MeshType.FileMesh
				sm.MeshId = part.MeshId
				if part.MeshSize.Magnitude > 0 then sm.Scale = part.Size / part.MeshSize end
				sm.Parent = proxy
			else
				local existing = part:FindFirstChildOfClass("SpecialMesh")
				if existing then
					local clone = existing:Clone()
					clone.TextureId = ""
					clone.Parent = proxy
				end
			end
		end
	end

	m.PrimaryPart = oHRP
	m.Parent = workspace
	Invis.outline, Invis.limbs, Invis.outHum, Invis.outHRP = m, limbs, oh, oHRP
end

local function hideChar(char, hrp, refCF)
	for _, o in ipairs(char:GetDescendants()) do
		if o:IsA("BasePart") and o ~= hrp then
			if Invis.savedParts[o] == nil then
				Invis.savedParts[o] = {
					rel = refCF:ToObjectSpace(o.CFrame),
					t = o.Transparency,
					ltm = o.LocalTransparencyModifier,
					col = o.CanCollide,
				}
			end
			o.CanCollide = false
			o.CanTouch = true
			o.Transparency = 1
			o.LocalTransparencyModifier = 1
		elseif o:IsA("Decal") or o:IsA("Texture") then
			if Invis.savedDecals[o] == nil then Invis.savedDecals[o] = o.Transparency end
			o.Transparency = 1
		elseif o:IsA("Beam") or o:IsA("ParticleEmitter") or o:IsA("Trail") or o:IsA("Fire") or o:IsA("Smoke") or o:IsA("Sparkles") then
			if Invis.savedEffects[o] == nil then Invis.savedEffects[o] = o.Enabled end
			o.Enabled = false
		end
	end
	hrp.CanCollide = false
	hrp.CanTouch = true
end

local function disableInvis()
	Invis.on = false
	if Invis.conn then Invis.conn:Disconnect() Invis.conn = nil end
	if Invis.hb then Invis.hb:Disconnect() Invis.hb = nil end
	pcall(function() RunService:UnbindFromRenderStep("V_InvisRestore") end)
	cleanupOutline()

	local char, hrp, hum = getChar(), getHRP(), getHum()
	if char and hrp then
		local restore = Invis.mapCF or hrp.CFrame
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = restore

		for part, data in pairs(Invis.savedParts) do
			if part and part.Parent then
				part.AssemblyLinearVelocity = Vector3.zero
				part.AssemblyAngularVelocity = Vector3.zero
				part.Transparency = data.t
				part.LocalTransparencyModifier = data.ltm or 0
				part.CanCollide = data.col
				part.CanTouch = true
			end
		end
		for decal, t in pairs(Invis.savedDecals) do
			if decal and decal.Parent then decal.Transparency = t end
		end
		for effect, en in pairs(Invis.savedEffects) do
			if effect and effect.Parent then effect.Enabled = en end
		end
		hrp.CanCollide = true
		hrp.CanTouch = true
		hrp.CFrame = restore
	end

	if hum then
		if Invis.savedHip ~= nil then hum.HipHeight = Invis.savedHip end
		pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, true) end)
		hum.MaxHealth = 100
		hum.Health = 100
		pcall(function() hum:ChangeState(Enum.HumanoidStateType.Running) end)
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		workspace.CurrentCamera.CameraSubject = hum
	end

	Invis.savedParts, Invis.savedDecals, Invis.savedEffects = {}, {}, {}
	Invis.mapCF, Invis.mapVel, Invis.skyCF = nil, Vector3.zero, nil
end

local function enableInvis()
	local char, hrp, hum = getChar(), getHRP(), getHum()
	if not char or not hrp or not hum then
		notify("Invisibility", "Character not ready, try again.")
		return
	end
	if Invis.conn then Invis.conn:Disconnect() Invis.conn = nil end
	if Invis.hb then Invis.hb:Disconnect() Invis.hb = nil end
	pcall(function() RunService:UnbindFromRenderStep("V_InvisRestore") end)

	Invis.savedParts, Invis.savedDecals, Invis.savedEffects = {}, {}, {}
	Invis.mapCF = hrp.CFrame
	Invis.mapVel = hrp.AssemblyLinearVelocity
	Invis.skyCF = nil
	Invis.savedHip = hum.HipHeight
	if hum.RigType == Enum.HumanoidRigType.R6 and hum.HipHeight == 0 then hum.HipHeight = 2 end

	hideChar(char, hrp, Invis.mapCF)
	buildOutline(char, hrp, hum)
	Invis.on = true

	workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	if Invis.outHum then workspace.CurrentCamera.CameraSubject = Invis.outHum end

	-- STEP 1: put the real body back on the map before the humanoid and physics run,
	-- and snap it to the floor with a raycast since nothing collides anymore.
	RunService:BindToRenderStep("V_InvisRestore", Enum.RenderPriority.First.Value, function()
		if not Invis.on then return end
		local c, hRoot, hHum = getChar(), getHRP(), getHum()
		if not c or not hRoot or not hHum then return end

		if Invis.skyCF
			and (hRoot.Position - Invis.skyCF.Position).Magnitude > 100
			and hRoot.Position.Y < ((Invis.mapCF and Invis.mapCF.Position.Y or 0) + 2500) then
			Invis.mapCF = hRoot.CFrame
			Invis.mapVel = hRoot.AssemblyLinearVelocity
		end

		local mapCF = Invis.mapCF or hRoot.CFrame

		if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			local look = workspace.CurrentCamera.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.001 then
				mapCF = CFrame.new(mapCF.Position, mapCF.Position + flat.Unit)
			end
		end

		local vel = hRoot.AssemblyLinearVelocity
		if math.abs(vel.Y) < 25 and not hHum.Jumping then
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = { c, Invis.outline }
			local reach = math.max(hHum.HipHeight, 2) + 8
			local hit = workspace:Raycast(mapCF.Position, Vector3.new(0, -reach, 0), rp)
			if hit then
				local targetY = hit.Position.Y + (hRoot.Size.Y / 2) + math.max(hHum.HipHeight, 2) + 0.05
				local delta = mapCF.Position.Y - targetY
				if delta < 8 and delta > -1.5 then
					mapCF = CFrame.new(Vector3.new(mapCF.Position.X, targetY, mapCF.Position.Z)) * (mapCF - mapCF.Position)
					if hHum.FloorMaterial == Enum.Material.Air then
						pcall(function() hHum:ChangeState(Enum.HumanoidStateType.Running) end)
					end
				end
			end
		end

		Invis.mapCF = mapCF
		hRoot.CFrame = mapCF
		hRoot.AssemblyLinearVelocity = Invis.mapVel or Vector3.zero
		hRoot.AssemblyAngularVelocity = Vector3.zero
	end)

	-- STEP 2: before physics, hard-lock zero collision and re-assert the body position.
	Invis.conn = RunService.Stepped:Connect(function()
		if not Invis.on then return end
		local c, hRoot, hHum = getChar(), getHRP(), getHum()
		if not c or not hRoot or not hHum then return end

		if Invis.mapCF and Invis.skyCF and (hRoot.Position - Invis.skyCF.Position).Magnitude < 100 then
			hRoot.CFrame = Invis.mapCF
			hRoot.AssemblyLinearVelocity = Invis.mapVel or Vector3.zero
		end

		if Invis.outline then
			for _, o in ipairs(Invis.outline:GetDescendants()) do
				if o:IsA("BasePart") then
					o.CanCollide = false
					o.CanTouch = false
					o.CanQuery = false
				end
			end
		end

		hHum.MaxHealth = 9e9
		hHum.Health = 9e9
		pcall(function() hHum:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end)

		for _, p in ipairs(c:GetDescendants()) do
			if p:IsA("BasePart") then
				p.CanTouch = true
				p.CanCollide = false          -- no collision, walls included
				p.Transparency = 1
				p.LocalTransparencyModifier = 1
			end
		end
	end)

	-- STEP 3: after physics, capture real movement then hand the server a body 5000 studs up.
	Invis.hb = RunService.Heartbeat:Connect(function()
		if not Invis.on then return end
		local c, hRoot, hHum = getChar(), getHRP(), getHum()
		if not c or not hRoot or not hHum then return end

		local mapCF = hRoot.CFrame
		if Invis.skyCF and (mapCF.Position - Invis.skyCF.Position).Magnitude < 100 then
			mapCF = Invis.mapCF or mapCF
		else
			Invis.mapCF = mapCF
			Invis.mapVel = hRoot.AssemblyLinearVelocity
		end

		hideChar(c, hRoot, mapCF)

		if not Invis.outline or not Invis.outline.Parent or not Invis.outHum then
			buildOutline(c, hRoot, hHum)
		end
		if Invis.outHRP then
			Invis.outHRP.CanCollide = false
			Invis.outHRP.CFrame = mapCF
		end
		if Invis.outHum and workspace.CurrentCamera.CameraSubject ~= Invis.outHum then
			workspace.CurrentCamera.CameraSubject = Invis.outHum
		end

		if Invis.limbs then
			for part, data in pairs(Invis.savedParts) do
				if part and part.Parent and VALID_LIMBS[part.Name] then
					local proxy = Invis.limbs:FindFirstChild("Outline_" .. part.Name)
					if proxy and proxy:IsA("BasePart") then
						proxy.CanCollide = false
						if (part.Position - mapCF.Position).Magnitude < 50 then
							proxy.CFrame = part.CFrame
						else
							proxy.CFrame = mapCF * data.rel
						end
					end
				end
			end
		end

		Invis.skyCF = CFrame.new(mapCF.Position.X, mapCF.Position.Y + 5000, mapCF.Position.Z) * (mapCF - mapCF.Position)
		hRoot.CFrame = Invis.skyCF
		hRoot.AssemblyLinearVelocity = Vector3.zero
		hRoot.AssemblyAngularVelocity = Vector3.zero
	end)
end

-- =====================================================================
-- PROMPTS / TELEPORT
-- =====================================================================
local function tpTo(cf)
	local dest = cf + Vector3.new(0, 4, 0)
	if Invis.on then
		Invis.mapCF = dest
		Invis.mapVel = Vector3.zero
		local hrp = getHRP()
		if hrp then hrp.CFrame = dest end
		if Invis.outHRP then Invis.outHRP.CFrame = dest end
	else
		local hrp = getHRP()
		if hrp then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = dest
		end
	end
end

local function firePrompt(p)
	if not p or not p:IsA("ProximityPrompt") then return false end
	local ok = pcall(function()
		if type(fireproximityprompt) == "function" then
			fireproximityprompt(p)
		else
			error("no fireproximityprompt")
		end
	end)
	if ok then return true end
	return (pcall(function()
		p:InputHoldBegin()
		task.wait(0.06)
		p:InputHoldEnd()
	end))
end

local function promptPart(p)
	local parent = p.Parent
	if parent and parent:IsA("Attachment") then parent = parent.Parent end
	if parent and parent:IsA("BasePart") then return parent end
	if parent and parent:IsA("Model") then return parent.PrimaryPart end
	return nil
end

local function collectPrompts(keysOnly)
	local origin = mapPos()
	local out = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d.Enabled then
			local part = promptPart(d)
			if part then
				local isKey = matches(d.Name, KEY_WORDS) or matches(part.Name, KEY_WORDS)
				if (not keysOnly) or isKey then
					table.insert(out, { prompt = d, part = part, isKey = isKey, dist = (part.Position - origin).Magnitude })
				end
			end
		end
	end
	table.sort(out, function(a, b) return a.dist < b.dist end)
	return out
end

local function collectKeys()
	local keys = collectPrompts(true)
	if #keys == 0 then
		notify("Keys", "No key prompts found — try Key ESP or the Debug dump.")
		return 0
	end
	for _, k in ipairs(keys) do
		tpTo(k.part.CFrame)
		task.wait(0.18)
		firePrompt(k.prompt)
		task.wait(0.2)
	end
	notify("Keys", string.format("Fired %d key prompts.", #keys))
	return #keys
end

local function runObjectives(passes)
	for _ = 1, (passes or 1) do
		local list = collectPrompts(false)
		if #list == 0 then
			notify("Objectives", "No prompts found in workspace.")
			return
		end
		for _, o in ipairs(list) do
			if o.prompt.Parent then
				tpTo(o.part.CFrame)
				task.wait(0.15)
				firePrompt(o.prompt)
				task.wait(0.28)
			end
		end
		task.wait(0.4)
	end
	notify("Objectives", "Passes done — check the door / crane.")
end

-- =====================================================================
-- FRIEND HEALTH PIN + DODGE
-- =====================================================================
local function pinHealth(char)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	hum.MaxHealth = 1e7
	hum.Health = 1e7
	if connected[char] then return end
	connected[char] = hum.HealthChanged:Connect(function(h)
		if C.FriendPin and h < hum.MaxHealth then hum.Health = hum.MaxHealth end
	end)
end

local function unpinHealth(char)
	local c = connected[char]
	if not c then return end
	c:Disconnect()
	connected[char] = nil
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.MaxHealth = 100
		if hum.Health > 100 then hum.Health = 100 end
	end
end

task.spawn(function()
	while true do
		task.wait(0.25)
		if C.FriendPin then
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= LocalPlayer and plr.Character and plr.Character:FindFirstChildOfClass("Humanoid") then
					local fr = false
					pcall(function() fr = LocalPlayer:IsFriendsWith(plr.UserId) end)
					if fr then pinHealth(plr.Character) end
				end
			end
		end
	end
end)

local function nearestMonsterDistance()
	local origin = mapPos()
	local best = math.huge
	for _, m in ipairs(monsterModels) do
		local part = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
		if part then
			local d = (part.Position - origin).Magnitude
			if d < best then best = d end
		end
	end
	return best
end

task.spawn(function()
	while true do
		task.wait(0.3)
		if C.Invis then
			local pos = mapPos()
			local d = nearestMonsterDistance()
			if d > C.SafeDistance * 1.4 then
				savedPos, lastSave = CFrame.new(pos), os.clock()
			elseif d < C.SafeDistance and savedPos and (os.clock() - lastSave) > 1.2 then
				if (pos - savedPos.Position).Magnitude > 12 then
					tpTo(savedPos)
					lastSave = os.clock()
				end
			end
		end
	end
end)

LocalPlayer.CharacterAdded:Connect(function(char)
	task.wait(0.8)
	if C.Invis then
		enableInvis()
	else
		local hrp = char:FindFirstChild("HumanoidRootPart")
		if hrp and savedPos then hrp.CFrame = savedPos + Vector3.new(0, 4, 0) end
	end
end)

-- =====================================================================
-- INFINITE STAMINA
-- =====================================================================
local function isStaminaName(n)
	n = string.lower(n or "")
	for _, w in ipairs(STAMINA_WORDS) do
		if string.find(n, w, 1, true) then return true end
	end
	return false
end

local function siblingMax(v)
	local p = v.Parent
	if not p then return 0 end
	local best = 0
	for _, sib in ipairs(p:GetChildren()) do
		if (sib:IsA("NumberValue") or sib:IsA("IntValue"))
			and string.lower(sib.Name):find("max", 1, true)
			and sib.Value > best then
			best = sib.Value
		end
	end
	return best
end

local function collectStamina()
	staminaValues = {}
	local roots = { LocalPlayer }
	local ch = getChar()
	if ch then table.insert(roots, ch) end
	local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if pg then table.insert(roots, pg) end
	for _, root in ipairs(roots) do
		for _, d in ipairs(root:GetDescendants()) do
			if (d:IsA("NumberValue") or d:IsA("IntValue")) and isStaminaName(d.Name) then
				table.insert(staminaValues, d)
			end
		end
	end
end

task.spawn(function()
	local lastScan = 0
	while true do
		task.wait(0.15)
		if C.InfiniteStamina then
			if os.clock() - lastScan > 2 then
				lastScan = os.clock()
				pcall(collectStamina)
			end
			for _, v in ipairs(staminaValues) do
				if v.Parent then
					if v.Value > (staminaMax[v] or 0) then staminaMax[v] = v.Value end
					local target = math.max(staminaMax[v] or 0, siblingMax(v), 1)
					if v.Value < target then pcall(function() v.Value = target end) end
				end
			end
			local hum = getHum()
			if hum then
				if hum.WalkSpeed > C.SpeedFloor then
					C.SpeedFloor = hum.WalkSpeed
				elseif hum.WalkSpeed < C.SpeedFloor - 0.1 then
					hum.WalkSpeed = C.SpeedFloor
				end
			end
		end
	end
end)

-- =====================================================================
-- MISC
-- =====================================================================
RunService.Stepped:Connect(function()
	if not C.Noclip then return end
	local ch = getChar()
	if not ch then return end
	for _, p in ipairs(ch:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
	end
end)

UserInputService.JumpRequest:Connect(function()
	if not (C.Invis or C.Noclip) then return end
	local hum = getHum()
	if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end)

LocalPlayer.Idled:Connect(function()
	if not antiAfk then return end
	pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton2(Vector2.new())
	end)
end)

local fbSaved
local function setFullbright(on)
	if on then
		fbSaved = { Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, Ambient = Lighting.Ambient,
			OutdoorAmbient = Lighting.OutdoorAmbient, FogEnd = Lighting.FogEnd, ExposureCompensation = Lighting.ExposureCompensation }
		Lighting.Brightness = 3
		Lighting.ClockTime = 14
		Lighting.Ambient = Color3.fromRGB(150, 150, 150)
		Lighting.OutdoorAmbient = Color3.fromRGB(150, 150, 150)
		Lighting.FogEnd = 100000
		Lighting.ExposureCompensation = 0.6
	elseif fbSaved then
		for k, v in pairs(fbSaved) do Lighting[k] = v end
		fbSaved = nil
	end
end

-- =====================================================================
-- POPULATE UI
-- =====================================================================
local function T(tab, name, def, flag, cb) tab.Toggle(name, def, flag, function(v) pcall(cb, v) end) end
local function B(tab, name, cb) tab.Button(name, function() task.spawn(function() pcall(cb) end) end) end

local V = Tabs.Visuals
V.Section("Entity")
T(V, "Mouse ESP", false, "m_esp", function(v) C.MonsterEsp = v; syncEsp() end)
T(V, "Tracers", false, "tracers", function(v) C.Tracers = v; clearEsp(); syncEsp() end)
T(V, "Show Distance", true, "dist", function(v) C.ShowDistance = v; clearEsp(); syncEsp() end)
V.Section("Players")
T(V, "Friend ESP", true, "f_esp", function(v) C.FriendEsp = v; syncEsp() end)
T(V, "Other Player ESP", false, "p_esp", function(v) C.PlayerEsp = v; syncEsp() end)
V.Section("Items")
T(V, "Key ESP", false, "k_esp", function(v) C.KeyEsp = v; syncEsp() end)
V.Section("World")
T(V, "Fullbright", false, "fb", function(v) setFullbright(v) end)

local K = Tabs.Keys
K.Section("Keys")
B(K, "Teleport to Nearest Key", function()
	local k = collectPrompts(true)[1]
	if k then tpTo(k.part.CFrame) else notify("Keys", "None found.") end
end)
B(K, "Auto Collect Keys", collectKeys)
K.Section("Win")
B(K, "Fire Every Prompt (1 pass)", function() runObjectives(1) end)
B(K, "INSTA WIN (keys + 3 passes)", function() collectKeys(); runObjectives(3) end)
T(K, "Loop Objectives", false, "loop", function(v)
	C.AutoPrompts = v
	if v then
		task.spawn(function()
			while C.AutoPrompts do
				runObjectives(1)
				task.wait(1)
			end
		end)
	end
end)
B(K, "Teleport to Furthest Prompt (exit)", function()
	local list = collectPrompts(false)
	local last = list[#list]
	if last then tpTo(last.part.CFrame) else notify("Exit", "None found.") end
end)

local P = Tabs.Protect
P.Section("Invisibility")
T(P, "Invisibility + No Collision", false, "invis", function(v)
	C.Invis = v
	if v then
		enableInvis()
		notify("Invisibility", "Body parked 5000 studs up, no collision. Health pinned.")
	else
		disableInvis()
		notify("Invisibility", "Restored, collision back.")
	end
end)
T(P, "Friend Health Pin", false, "pin_f", function(v)
	C.FriendPin = v
	if v then
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer and plr.Character then
				local fr = false
				pcall(function() fr = LocalPlayer:IsFriendsWith(plr.UserId) end)
				if fr then pinHealth(plr.Character) end
			end
		end
	end
end)
P.Slider("Dodge Distance", 20, 200, 5, 65, " studs", "safe", function(v) C.SafeDistance = v end)
T(P, "Noclip (redundant while invisible)", false, "noclip", function(v) C.Noclip = v end)
P.Section("Recovery")
B(P, "Save Safe Spot Now", function()
	local hrp = getHRP()
	if hrp then savedPos, lastSave = hrp.CFrame, os.clock(); notify("Spot", "Saved.") end
end)
B(P, "Teleport to Saved Spot", function()
	if savedPos then tpTo(savedPos) else notify("Spot", "None saved.") end
end)
B(P, "Full Heal Now", function()
	local hum = getHum()
	if hum then
		hum.MaxHealth = 1e7
		hum.Health = 1e7
	end
end)

local PL = Tabs.Player
PL.Section("Stamina")
T(PL, "Infinite Stamina", false, "stam", function(v)
	C.InfiniteStamina = v
	if v then
		C.SpeedFloor = 16
		collectStamina()
		notify("Stamina", string.format("Pinning %d stamina value(s) + speed lock.", #staminaValues))
	else
		C.SpeedFloor = 16
	end
end)
PL.Section("Movement")
PL.Slider("WalkSpeed", 16, 250, 1, 16, " ws", "ws", function(v)
	C.WalkSpeed = v
	C.SpeedFloor = v
	local h = getHum()
	if h then h.WalkSpeed = v end
end)
PL.Slider("JumpPower", 50, 500, 5, 50, " jp", "jp", function(v)
	local h = getHum()
	if h then h.UseJumpPower = true; h.JumpPower = v end
end)
T(PL, "Anti-AFK", false, "afk", function(v) antiAfk = v end)
B(PL, "Rejoin Server", function()
	game:GetService("TeleportService"):Teleport(game.PlaceId, LocalPlayer)
end)

local D = Tabs.Debug
D.Input("Extra monster keywords (comma separated)", "mouse", "mouse, mickey, entity", "kw", function(t) C.ExtraKeywords = t end)
B(D, "Dump Monsters + Prompts to Console", function()
	log("=== MODELS (possible monsters) ===")
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Model") and not isPlayerChar(d) and d:FindFirstChildWhichIsA("BasePart", true) then
			if matches(d.Name, keywords()) or d:FindFirstChildOfClass("Humanoid") then
				log("MODEL:", d:GetFullName())
			end
		end
	end
	log("=== PROMPTS ===")
	for _, o in ipairs(collectPrompts(false)) do
		log(string.format("%s | key=%s | %dm", o.prompt:GetFullName(), tostring(o.isKey), o.dist))
	end
	notify("Debug", "Printed to console (F9).")
end)
B(D, "Dump Stamina Values", function()
	collectStamina()
	log("stamina candidates:", #staminaValues)
	for _, v in ipairs(staminaValues) do
		log(v:GetFullName(), v.Value, "max:", siblingMax(v))
	end
	notify("Debug", string.format("%d stamina value(s) found — check F9.", #staminaValues))
end)
B(D, "Rescan ESP", function() clearEsp(); syncEsp() end)
B(D, "Unload Script", function()
	if Invis.on then disableInvis() end
	clearEsp()
	for ch in pairs(connected) do unpinHealth(ch) end
	setFullbright(false)
	if builtGui then builtGui:Destroy() end
	if Rayfield then pcall(function() Rayfield:Destroy() end) end
end)

local cap = string.format("engine: %s | loadstring:%s getobjects:%s gethui:%s writefile:%s drawing:%s",
	engineName,
	tostring(type(loadstring) == "function"),
	tostring(pcall(function() return game:GetObjects("rbxassetid://1") end)),
	tostring(type(gethui) == "function"),
	tostring(type(writefile) == "function"),
	tostring(type(Drawing) == "table"))
log(cap)
if #loadErrors > 0 then
	D.Input("Last loader error", tostring(loadErrors[1]):sub(1, 300), "", "err", function() end)
end

if Rayfield then
	pcall(function()
		Rayfield:Notify({ Title = "Venice", Content = "Loaded. Invisibility is in Protection, stamina in Player.", Duration = 6, Image = 4483362458 })
	end)
else
	notify("Venice", "Rayfield failed, using built-in UI. See Debug for the error.")
end

log("ready")
