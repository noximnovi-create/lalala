-- ═══════════════════════════════════════════════
--  DESYNC HUD  ·  com diagnóstico na tela (PC)
-- ═══════════════════════════════════════════════
local function boot()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local plr = Players.LocalPlayer
local cam = workspace.CurrentCamera

-- Detecta se é PC (teclado e mouse disponíveis)
local isPC = UserInputService.KeyboardEnabled and UserInputService.MouseEnabled

local config = {
	desync        = false,
	groundMove    = true,
	airMove       = true,
	airWindow     = 0.08,
	shiftlockJump = false,
}

local hrp, hum
local speed = 16
local wasOnGround, canControl, jumpStartTime = true, true, 0
local shiftlockActive = false
local prevMouseBehavior = nil
local slYaw, slPitch, slDist = 0, 0, 10

local function updateAutoRotate()
	if hum then hum.AutoRotate = not (config.desync and config.groundMove) end
end

local function bindCharacter()
	local char = plr.Character or plr.CharacterAdded:Wait()
	hrp = char:WaitForChild("HumanoidRootPart")
	hum = char:WaitForChild("Humanoid")
	updateAutoRotate()
	wasOnGround, canControl = true, true
	shiftlockActive = false
end
bindCharacter()
plr.CharacterAdded:Connect(bindCharacter)

-- Input handling otimizado para PC
local keys, keyOrder = {}, {}
local keyVectors = {
	[Enum.KeyCode.W] = Vector3.new(0,0,-1), [Enum.KeyCode.S] = Vector3.new(0,0,1),
	[Enum.KeyCode.A] = Vector3.new(-1,0,0), [Enum.KeyCode.D] = Vector3.new(1,0,0),
}

if isPC then
	UserInputService.InputBegan:Connect(function(i, gpe)
		if gpe then return end
		if keyVectors[i.KeyCode] and not keys[i.KeyCode] then
			keys[i.KeyCode] = true; table.insert(keyOrder, i.KeyCode)
		end
	end)
	UserInputService.InputEnded:Connect(function(i, gpe)
		if keyVectors[i.KeyCode] then
			keys[i.KeyCode] = false
			for idx, kc in ipairs(keyOrder) do
				if kc == i.KeyCode then table.remove(keyOrder, idx) break end
			end
		end
	end)
else
	-- Fallback para mobile/console usando MoveDirection
	keyOrder = {Enum.KeyCode.W} -- Dummy para manter lógica
end

local function getCamDirs()
	local cf = cam.CFrame
	local fwd = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	fwd = fwd.Magnitude > 0 and fwd.Unit or Vector3.new(0,0,-1)
	local right = Vector3.new(cf.RightVector.X, 0, cf.RightVector.Z)
	right = right.Magnitude > 0 and right.Unit or Vector3.new(1,0,0)
	return fwd, right
end

-- shiftlock ativo? (o nosso OU o do jogo)
local function isShiftLocked()
	return shiftlockActive or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
end

local function faceCamera()
	if not hrp then return end
	local look = cam.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 0 then
		hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat.Unit)
	end
end

local function faceInput(inputDir, isPCMode)
	if not hrp then return end
	local faceDir
	if isPCMode and #keyOrder > 0 then
		local v = keyVectors[keyOrder[#keyOrder]]
		local fwd, right = getCamDirs()
		faceDir = fwd * (-v.Z) + right * v.X
	else
		faceDir = inputDir
	end
	if faceDir and faceDir.Magnitude > 0 then
		hrp.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + faceDir.Unit)
	end
end

local function activateShiftLock()
	if not hrp then return end
	local focus = hrp.Position + Vector3.new(0, 2, 0)
	local offset = cam.CFrame.Position - focus
	slDist = math.max(offset.Magnitude, 1)
	slYaw = math.atan2(offset.X, offset.Z)
	slPitch = math.asin(math.clamp(offset.Y / slDist, -1, 1))
	pcall(function() plr.DevEnableMouseLock = true end)
	prevMouseBehavior = UserInputService.MouseBehavior
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	shiftlockActive = true
end

local function deactivateShiftLock()
	shiftlockActive = false
	-- restaura o estado anterior (preserva o shiftlock do jogo, se houver)
	UserInputService.MouseBehavior = prevMouseBehavior or Enum.MouseBehavior.Default
end

if isPC then
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseMovement and shiftlockActive then
			slYaw = slYaw - input.Delta.X * 0.003
			slPitch = math.clamp(slPitch - input.Delta.Y * 0.003, -1.3, 1.3)
		end
	end)
end

pcall(function() RunService:UnbindFromRenderStep("DesyncShiftlockCam") end)
RunService:BindToRenderStep("DesyncShiftlockCam", Enum.RenderPriority.Camera.Value + 1, function()
	if shiftlockActive and config.desync and config.shiftlockJump and hrp then
		local focus = hrp.Position + Vector3.new(0, 2, 0)
		local offset = Vector3.new(
			math.sin(slYaw) * math.cos(slPitch),
			math.sin(slPitch),
			math.cos(slYaw) * math.cos(slPitch)
		) * slDist
		cam.CFrame = CFrame.lookAt(focus + offset, focus)
	end
end)

RunService.Stepped:Connect(function()
	if not hrp or not hrp.Parent or not config.desync then return end

	local vel = hrp.AssemblyLinearVelocity
	local onGround = hum.FloorMaterial ~= Enum.Material.Air
	local shiftLocked = isShiftLocked()

	local isPCMode = isPC and #keyOrder > 0
	local inputDir = Vector3.zero
	
	if isPCMode then
		local moveSum = Vector3.zero
		for _, kc in ipairs(keyOrder) do moveSum = moveSum + keyVectors[kc] end
		if moveSum.Magnitude == 0 and #keyOrder > 0 then moveSum = keyVectors[keyOrder[#keyOrder]] end
		if moveSum.Magnitude > 0 then
			local fwd, right = getCamDirs()
			inputDir = fwd * (-moveSum.Z) + right * moveSum.X
		end
	else
		-- Mobile/Controller fallback
		local md = hum.MoveDirection
		inputDir = Vector3.new(md.X, 0, md.Z)
	end

	if onGround then
		wasOnGround, canControl = true, true
		if shiftlockActive then deactivateShiftLock() end
	else
		if wasOnGround and vel.Y > 0 then
			jumpStartTime = tick()
			wasOnGround = false
			if config.shiftlockJump then activateShiftLock() end
		end
		if tick() - jumpStartTime > config.airWindow then canControl = false end
		-- desliga o shiftlock automático no topo do pulo (ainda no ar)
		if shiftlockActive and vel.Y <= 0 then deactivateShiftLock() end
	end

	local horiz = nil
	local applyInputMove = (onGround and config.groundMove) or (not onGround and config.airMove and canControl)
	if applyInputMove then
		horiz = inputDir.Magnitude > 0 and (inputDir.Unit * speed) or Vector3.zero
	end

	-- facing: respeita o shiftlock (do jogo ou nosso) pra não ficar solto
	if shiftLocked and not onGround then
		faceCamera()
	elseif applyInputMove and not shiftLocked then
		faceInput(inputDir, isPCMode)
	end

	if horiz and (isPCMode or not onGround) then
		hrp.AssemblyLinearVelocity = Vector3.new(horiz.X, vel.Y, horiz.Z)
	end
end)

-- ═══ HUD ═══
local C = {
	bg      = Color3.fromRGB(15, 17, 25),
	panel   = Color3.fromRGB(24, 27, 39),
	border  = Color3.fromRGB(48, 54, 74),
	accent  = Color3.fromRGB(255, 94, 58),
	accent2 = Color3.fromRGB(64, 199, 255),
	text    = Color3.fromRGB(236, 239, 246),
	dim     = Color3.fromRGB(128, 137, 158),
	off     = Color3.fromRGB(58, 64, 86),
}

local gui = Instance.new("ScreenGui")
gui.Name = "DesyncHUD"; gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = plr:WaitForChild("PlayerGui")

local MAIN_H = 300
local main = Instance.new("Frame")
main.Size = UDim2.new(0, 280, 0, MAIN_H); main.Position = UDim2.new(0, 28, 0.5, -MAIN_H/2)
main.BackgroundColor3 = C.bg; main.BorderSizePixel = 0; main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)
local mStroke = Instance.new("UIStroke", main); mStroke.Color = C.border; mStroke.Thickness = 1

local top = Instance.new("Frame", main)
top.Size = UDim2.new(1, 0, 0, 3); top.BorderSizePixel = 0; top.BackgroundColor3 = C.accent
Instance.new("UICorner", top).CornerRadius = UDim.new(0, 10)

local titleBar = Instance.new("Frame", main)
titleBar.Size = UDim2.new(1, 0, 0, 40); titleBar.BackgroundTransparency = 1

local dot = Instance.new("Frame", titleBar)
dot.Size = UDim2.new(0, 8, 0, 8); dot.Position = UDim2.new(0, 14, 0, 16)
dot.BackgroundColor3 = C.off; dot.BorderSizePixel = 0
Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

local title = Instance.new("TextLabel", titleBar)
title.Size = UDim2.new(0, 120, 1, 0); title.Position = UDim2.new(0, 30, 0, 0)
title.BackgroundTransparency = 1; title.Text = "DESYNC"
title.TextColor3 = C.text; title.TextSize = 16; title.Font = Enum.Font.Code
title.TextXAlignment = Enum.TextXAlignment.Left

local minBtn = Instance.new("TextButton", titleBar)
minBtn.Size = UDim2.new(0, 26, 0, 26); minBtn.Position = UDim2.new(1, -34, 0, 7)
minBtn.BackgroundColor3 = C.panel; minBtn.Text = "–"; minBtn.TextColor3 = C.dim
minBtn.TextSize = 16; minBtn.Font = Enum.Font.GothamBold; minBtn.BorderSizePixel = 0
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local dragging, dragStart, startPos
titleBar.InputBegan:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
		dragging = true; dragStart = i.Position; startPos = main.Position
	end
end)
UserInputService.InputChanged:Connect(function(i)
	if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
		local d = i.Position - dragStart
		main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)
UserInputService.InputEnded:Connect(function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
end)

local master = Instance.new("TextButton", main)
master.Size = UDim2.new(1, -24, 0, 40); master.Position = UDim2.new(0, 12, 0, 48)
master.BackgroundColor3 = C.panel; master.BorderSizePixel = 0; master.Text = ""; master.AutoButtonColor = false
Instance.new("UICorner", master).CornerRadius = UDim.new(0, 8)
local masterStroke = Instance.new("UIStroke", master); masterStroke.Color = C.border; masterStroke.Thickness = 1

local masterLbl = Instance.new("TextLabel", master)
masterLbl.Size = UDim2.new(1, -70, 1, 0); masterLbl.Position = UDim2.new(0, 14, 0, 0)
masterLbl.BackgroundTransparency = 1; masterLbl.Text = "DESYNC"
masterLbl.TextColor3 = C.text; masterLbl.TextSize = 14; masterLbl.Font = Enum.Font.GothamBold
masterLbl.TextXAlignment = Enum.TextXAlignment.Left

local masterState = Instance.new("TextLabel", master)
masterState.Size = UDim2.new(0, 50, 1, 0); masterState.Position = UDim2.new(1, -58, 0, 0)
masterState.BackgroundTransparency = 1; masterState.Text = "OFF"
masterState.TextColor3 = C.dim; masterState.TextSize = 12; masterState.Font = Enum.Font.Code
masterState.TextXAlignment = Enum.TextXAlignment.Right

local div = Instance.new("Frame", main)
div.Size = UDim2.new(1, -24, 0, 1); div.Position = UDim2.new(0, 12, 0, 96)
div.BackgroundColor3 = C.border; div.BorderSizePixel = 0

local options = Instance.new("Frame", main)
options.Size = UDim2.new(1, 0, 0, 170); options.Position = UDim2.new(0, 0, 0, 102)
options.BackgroundTransparency = 1

local cover = Instance.new("Frame", options)
cover.Size = UDim2.new(1, 0, 1, 4); cover.Position = UDim2.new(0, 0, 0, -4)
cover.BackgroundColor3 = C.bg; cover.BackgroundTransparency = 0.45
cover.BorderSizePixel = 0; cover.ZIndex = 5; cover.Visible = true

local function makeToggle(parent, y, label, default, cb)
	local row = Instance.new("Frame", parent)
	row.Size = UDim2.new(1, -24, 0, 32); row.Position = UDim2.new(0, 12, 0, y)
	row.BackgroundTransparency = 1
	local lbl = Instance.new("TextLabel", row)
	lbl.Size = UDim2.new(1, -50, 1, 0); lbl.BackgroundTransparency = 1
	lbl.Text = label; lbl.TextColor3 = C.text; lbl.TextSize = 13
	lbl.Font = Enum.Font.Gotham; lbl.TextXAlignment = Enum.TextXAlignment.Left
	local sw = Instance.new("TextButton", row)
	sw.Size = UDim2.new(0, 42, 0, 22); sw.Position = UDim2.new(1, -42, 0.5, -11)
	sw.BackgroundColor3 = C.off; sw.BorderSizePixel = 0; sw.Text = ""; sw.AutoButtonColor = false
	Instance.new("UICorner", sw).CornerRadius = UDim.new(1, 0)
	local knob = Instance.new("Frame", sw)
	knob.Size = UDim2.new(0, 16, 0, 16); knob.Position = UDim2.new(0, 3, 0.5, -8)
	knob.BackgroundColor3 = Color3.fromRGB(255,255,255); knob.BorderSizePixel = 0
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)
	local state = default
	local function paint(anim)
		local col = state and C.accent2 or C.off
		local pos = state and UDim2.new(0, 23, 0.5, -8) or UDim2.new(0, 3, 0.5, -8)
		if anim then
			TweenService:Create(sw, TweenInfo.new(0.18), {BackgroundColor3 = col}):Play()
			TweenService:Create(knob, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = pos}):Play()
		else sw.BackgroundColor3 = col; knob.Position = pos end
	end
	sw.MouseButton1Click:Connect(function()
		if not config.desync then return end
		state = not state; paint(true); cb(state)
	end)
	paint(false)
	return row
end

local function makeSlider(parent, y, label, min, max, default, fmt, cb)
	local row = Instance.new("Frame", parent)
	row.Size = UDim2.new(1, -24, 0, 44); row.Position = UDim2.new(0, 12, 0, y)
	row.BackgroundTransparency = 1
	local lbl = Instance.new("TextLabel", row)
	lbl.Size = UDim2.new(1, -60, 0, 16); lbl.BackgroundTransparency = 1
	lbl.Text = label; lbl.TextColor3 = C.text; lbl.TextSize = 13
	lbl.Font = Enum.Font.Gotham; lbl.TextXAlignment = Enum.TextXAlignment.Left
	local sVal = Instance.new("TextLabel", row)
	sVal.Size = UDim2.new(0, 55, 0, 16); sVal.Position = UDim2.new(1, -55, 0, 0)
	sVal.BackgroundTransparency = 1; sVal.Text = fmt(default)
	sVal.TextColor3 = C.accent2; sVal.TextSize = 12; sVal.Font = Enum.Font.Code
	sVal.TextXAlignment = Enum.TextXAlignment.Right
	local track = Instance.new("TextButton", row)
	track.Size = UDim2.new(1, 0, 0, 6); track.Position = UDim2.new(0, 0, 0, 28)
	track.BackgroundColor3 = C.off; track.BorderSizePixel = 0; track.Text = ""; track.AutoButtonColor = false
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
	local fill = Instance.new("Frame", track)
	fill.Size = UDim2.new((default - min) / (max - min), 0, 1, 0)
	fill.BackgroundColor3 = C.accent2; fill.BorderSizePixel = 0
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
	local sDrag = false
	local function setSlider(x)
		if not config.desync then return end
		local ratio = math.clamp((x - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
		local value = min + (max - min) * ratio
		fill.Size = UDim2.new(ratio, 0, 1, 0)
		sVal.Text = fmt(value)
		cb(value)
	end
	track.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			sDrag = true; setSlider(i.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(i)
		if sDrag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
			setSlider(i.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then sDrag = false end
	end)
	return row
end

makeToggle(options, 2, "Movimento sem delay · Chão", config.groundMove, function(v) config.groundMove = v; updateAutoRotate() end)
makeToggle(options, 40, "Movimento no Ar", config.airMove, function(v) config.airMove = v end)
makeSlider(options, 78, "Janela do pulo", 0.01, 0.30, config.airWindow,
	function(v) return string.format("%.2fs", v) end, function(v) config.airWindow = v end)
makeToggle(options, 130, "ShiftLock automático no pulo", config.shiftlockJump, function(v) config.shiftlockJump = v end)

local footer = Instance.new("TextLabel", main)
footer.Size = UDim2.new(1, -24, 0, 18); footer.Position = UDim2.new(0, 12, 1, -24)
footer.BackgroundTransparency = 1; footer.TextColor3 = C.dim
footer.TextSize = 10; footer.Font = Enum.Font.Code
footer.TextXAlignment = Enum.TextXAlignment.Left; footer.Text = "standby"

local function refreshStatus()
	if not config.desync then footer.Text = "standby · F2 esconde"; return end
	local p = {}
	if config.groundMove then table.insert(p, "CHÃO") end
	if config.airMove then table.insert(p, "AR") end
	if config.shiftlockJump then table.insert(p, "SL") end
	footer.Text = "ativo · " .. ((#p > 0 and table.concat(p, " · ")) or "nenhum módulo")
end

local function setDesync(v)
	config.desync = v
	masterState.Text = v and "ON" or "OFF"
	masterState.TextColor3 = v and C.accent or C.dim
	masterStroke.Color = v and C.accent or C.border
	TweenService:Create(master, TweenInfo.new(0.2), {BackgroundColor3 = v and Color3.fromRGB(46, 28, 24) or C.panel}):Play()
	TweenService:Create(dot, TweenInfo.new(0.2), {BackgroundColor3 = v and C.accent or C.off}):Play()
	cover.Visible = not v
	if not v then deactivateShiftLock() end
	updateAutoRotate()
	refreshStatus()
end

master.MouseButton1Click:Connect(function() setDesync(not config.desync) end)
master.MouseEnter:Connect(function() TweenService:Create(masterStroke, TweenInfo.new(0.12), {Thickness = 1.5}):Play() end)
master.MouseLeave:Connect(function() TweenService:Create(masterStroke, TweenInfo.new(0.12), {Thickness = 1}):Play() end)

task.spawn(function()
	while gui.Parent do
		local t = TweenService:Create(dot, TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {BackgroundTransparency = 0.35})
		t:Play(); task.wait(1.4); t:Cancel(); dot.BackgroundTransparency = 0
	end
end)

local minimized = false
minBtn.MouseButton1Click:Connect(function()
	minimized = not minimized
	local show = not minimized
	for _, child in ipairs(main:GetChildren()) do
		if child:IsA("GuiObject") and child ~= titleBar and child ~= top then
			child.Visible = show
		end
	end
	TweenService:Create(main, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{Size = show and UDim2.new(0, 280, 0, MAIN_H) or UDim2.new(0, 280, 0, 40)}):Play()
	minBtn.Text = minimized and "+" or "–"
end)

UserInputService.InputBegan:Connect(function(i, gpe)
	if gpe then return end
	if i.KeyCode == Enum.KeyCode.F2 then gui.Enabled = not gui.Enabled end
end)

refreshStatus()

end -- fim boot

-- ═══ FEEDBACK NA TELA (console tá bugado) ═══
local ok, err = pcall(boot)

local function screenMsg(text, isErr)
	local Players = game:GetService("Players")
	local g = Instance.new("ScreenGui")
	g.Name = "DesyncMsg"; g.ResetOnSpawn = false
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local f = Instance.new("Frame", g)
	f.Size = UDim2.new(0, 460, 0, isErr and 90 or 36)
	f.Position = UDim2.new(0.5, -230, 0, 16)
	f.BackgroundColor3 = isErr and Color3.fromRGB(52, 14, 14) or Color3.fromRGB(14, 42, 26)
	f.BorderSizePixel = 0
	Instance.new("UICorner", f).CornerRadius = UDim.new(0, 8)
	local l = Instance.new("TextLabel", f)
	l.Size = UDim2.new(1, -20, 1, 0); l.Position = UDim2.new(0, 10, 0, 0)
	l.BackgroundTransparency = 1; l.Text = text
	l.TextColor3 = isErr and Color3.fromRGB(255, 110, 110) or Color3.fromRGB(90, 255, 160)
	l.TextSize = 13; l.Font = Enum.Font.Code
	l.TextWrapped = true; l.TextXAlignment = Enum.TextXAlignment.Left
	if not isErr then
		task.delay(2.2, function()
			game:GetService("TweenService"):Create(f, TweenInfo.new(0.4), {BackgroundTransparency = 1}):Play()
			game:GetService("TweenService"):Create(l, TweenInfo.new(0.4), {TextTransparency = 1}):Play()
			task.delay(0.5, function() g:Destroy() end)
		end)
	end
end

if ok then
	screenMsg("✓ DESYNC carregado · F2 esconde o painel", false)
else
	screenMsg("✗ ERRO NO DESYNC:\n" .. tostring(err), true)
end
