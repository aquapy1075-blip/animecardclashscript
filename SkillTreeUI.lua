-- Run on the client (LocalScript). Uses the game's existing SkillTreeData/Remote.
-- Build stays in this UI during the current session, including character respawns.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local player = Players.LocalPlayer
assert(player, "Run SkillTreeUI on the client.")
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("SkillTreeBuildUI")
if old then
    old.Enabled = true
    local window = old:FindFirstChild("Window")
    local restore = old:FindFirstChild("Restore")
    if window then window.Visible = true end
    if restore then restore.Visible = false end
    return
end

local dataModule = RS:WaitForChild("SkillTreeData", 10)
local remote = RS:WaitForChild("SkillTreeRemote", 10)
assert(dataModule and remote and remote:IsA("RemoteFunction"), "Missing SkillTreeData / SkillTreeRemote.")
local data = require(dataModule)
assert(type(data) == "table" and type(data.CORES) == "table", "SkillTreeData.CORES unavailable.")

local C = {
    bg = Color3.fromRGB(17, 21, 31), panel = Color3.fromRGB(26, 32, 46),
    field = Color3.fromRGB(38, 46, 64), text = Color3.fromRGB(237, 241, 250),
    muted = Color3.fromRGB(163, 178, 202), accent = Color3.fromRGB(67, 111, 224),
    green = Color3.fromRGB(48, 137, 105), red = Color3.fromRGB(170, 68, 78),
}
local function make(className, parent, properties)
    local obj = Instance.new(className)
    for key, value in pairs(properties or {}) do obj[key] = value end
    obj.Parent = parent
    return obj
end
local function round(obj, radius)
    make("UICorner", obj, {CornerRadius = UDim.new(0, radius or 8)})
end
local function text(parent, value, pos, size, fontSize)
    return make("TextLabel", parent, {
        BackgroundTransparency = 1, Text = value, Position = pos, Size = size,
        Font = Enum.Font.Gotham, TextSize = fontSize or 14, TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
    })
end
local function button(parent, value, pos, size, color)
    local b = make("TextButton", parent, {
        Text = value, Position = pos, Size = size, BackgroundColor3 = color or C.field,
        TextColor3 = C.text, Font = Enum.Font.GothamBold, TextSize = 13,
        BorderSizePixel = 0, AutoButtonColor = true,
    })
    round(b)
    return b
end

local gui = make("ScreenGui", playerGui, {
    Name = "SkillTreeBuildUI", ResetOnSpawn = false, DisplayOrder = 100,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local window = make("Frame", gui, {
    Name = "Window", Size = UDim2.fromOffset(860, 590),
    Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
    BackgroundColor3 = C.bg, BorderSizePixel = 0,
})
round(window, 12)
local scale = make("UIScale", window, {Scale = 1})
local restore = button(gui, "Skill Tree", UDim2.fromOffset(12, 80), UDim2.fromOffset(112, 38), C.accent)
restore.Name = "Restore"
restore.Visible = false
local header = make("Frame", window, {
    BackgroundTransparency = 1, Size = UDim2.new(1, -100, 0, 48), Active = true,
})
text(header, "SKILL TREE  /  BUILD", UDim2.fromOffset(18, 0), UDim2.new(1, -20, 1, 0), 17)
local minimize = button(window, "-", UDim2.new(1, -88, 0, 10), UDim2.fromOffset(32, 28))
local close = button(window, "X", UDim2.new(1, -48, 0, 10), UDim2.fromOffset(32, 28), C.red)
text(window, "Chon cay > bat cay > chon huong va muc muon nang.",
    UDim2.fromOffset(18, 47), UDim2.new(1, -36, 0, 26), 13).TextColor3 = C.muted

local tabs = make("ScrollingFrame", window, {
    Position = UDim2.fromOffset(18, 84), Size = UDim2.fromOffset(180, 330),
    BackgroundColor3 = C.panel, BorderSizePixel = 0, ScrollBarThickness = 4,
    CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
})
round(tabs)
make("UIPadding", tabs, {PaddingTop = UDim.new(0, 10), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10)})
make("UIListLayout", tabs, {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder})
local pane = make("Frame", window, {
    Position = UDim2.fromOffset(210, 84), Size = UDim2.new(1, -228, 0, 330),
    BackgroundColor3 = C.panel, BorderSizePixel = 0,
})
round(pane)
local title = text(pane, "", UDim2.fromOffset(12, 8), UDim2.new(1, -190, 0, 28), 17)
local enabledButton = button(pane, "", UDim2.new(1, -170, 0, 10), UDim2.fromOffset(158, 28))
local description = text(pane, "", UDim2.fromOffset(12, 42), UDim2.new(1, -24, 0, 42), 12)
description.TextColor3 = C.muted
local paths = make("ScrollingFrame", pane, {
    Position = UDim2.fromOffset(12, 92), Size = UDim2.new(1, -24, 1, -104),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
    CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
})
make("UIListLayout", paths, {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder})
make("UIPadding", paths, {PaddingBottom = UDim.new(0, 6), PaddingRight = UDim.new(0, 6)})
local summary = text(window, "", UDim2.fromOffset(18, 425), UDim2.new(1, -36, 0, 42), 13)
local status = text(window, "San sang. Build chi duoc giu trong phien choi nay.",
    UDim2.fromOffset(18, 471), UDim2.new(1, -36, 0, 46), 13)
status.TextColor3 = C.muted
local apply = button(window, "CONG BUILD", UDim2.fromOffset(18, 532), UDim2.fromOffset(190, 40), C.green)
local resetApply = button(window, "RESET + CONG BUILD", UDim2.fromOffset(220, 532), UDim2.fromOffset(220, 40), C.accent)
local stop = button(window, "DUNG", UDim2.fromOffset(452, 532), UDim2.fromOffset(100, 40), C.red)
local clear = button(window, "XOA LUA CHON", UDim2.fromOffset(564, 532), UDim2.fromOffset(160, 40))

local state, tabButtons = {}, {}
local selected = 1
local busy, cancelled, alive = false, false, true
for index, core in ipairs(data.CORES) do
    state[index] = {enabled = false, paths = {}}
    for p, branch in ipairs(core.Paths) do
        state[index].paths[p] = {enabled = false, level = math.min(1, #branch.Values)}
    end
end

local function getPlan()
    local plan, nodes = {}, 0
    for index, core in ipairs(data.CORES) do
        local config = state[index]
        if config.enabled then
            local targets, highest = {}, 0
            for p in ipairs(core.Paths) do
                local branch = config.paths[p]
                targets[p] = branch.enabled and branch.level or 0
                highest = math.max(highest, targets[p])
            end
            -- Validate from zero, so the same build works after reset.
            for _, gate in ipairs(core.Gates or {}) do
                if highest >= gate.At then
                    local count = 0
                    for _, level in ipairs(targets) do
                        if level >= gate.NeedIndex then count = count + 1 end
                    end
                    if count < gate.Count then
                        return nil, 0, ("%s: de len muc %d, chon it nhat %d huong dat muc %d (%d/%d).")
                            :format(core.Name, gate.At, gate.Count, gate.NeedIndex, count, gate.Count)
                    end
                end
            end
            table.insert(plan, core.Name)
            nodes = nodes + 1
            for level = 1, highest do
                for p, target in ipairs(targets) do
                    if level <= target then
                        table.insert(plan, ("%s.%d.%d"):format(core.Name, p, level))
                        nodes = nodes + 1
                    end
                end
            end
        end
    end
    return plan, nodes
end

local function updateSummary()
    local active, nodes = 0, 0
    for index, config in ipairs(state) do
        if config.enabled then
            active = active + 1
            nodes = nodes + 1
            for _, path in ipairs(config.paths) do
                if path.enabled then nodes = nodes + path.level end
            end
        end
        local b = tabButtons[index]
        if b then
            b.Text = (config.enabled and "[ON]  " or "[OFF]  ") .. data.CORES[index].Name
            b.BackgroundColor3 = selected == index and C.accent or C.field
        end
    end
    local _, _, err = getPlan()
    summary.Text = ("%d cay | %d node | Du kien %d diem tu cay trong.\n%s")
        :format(active, nodes, nodes * (tonumber(data.COST) or 2), err or "Chi gui yeu cau khi bam CONG BUILD / RESET + CONG BUILD.")
    summary.TextColor3 = err and Color3.fromRGB(255, 188, 116) or C.text
end

local render
render = function()
    for _, child in ipairs(paths:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    local core, config = data.CORES[selected], state[selected]
    title.Text = core.Name
    enabledButton.Text = config.enabled and "[ON] Dung cay nay" or "[OFF] Bo qua cay nay"
    enabledButton.BackgroundColor3 = config.enabled and C.green or C.field
    description.Text = "Bat tung huong, nhap muc hoac bam - / + / MAX. Node goc duoc cong truoc."
    if core.Gates then
        description.Text = "Luck: muc 6 can 4 huong dat 5; muc 10 can 3 huong dat 9."
    end
    for p, branch in ipairs(core.Paths) do
        local branchIndex = p
        local chosen = config.paths[p]
        local maximum = #branch.Values
        local row = make("Frame", paths, {
            Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = C.field,
            BorderSizePixel = 0, LayoutOrder = p,
        })
        round(row)
        local toggle = button(row, chosen.enabled and "ON" or "OFF", UDim2.fromOffset(6, 10), UDim2.fromOffset(44, 32), chosen.enabled and C.green or C.panel)
        local label = text(row, tostring(p) .. ". " .. branch.Name,
            UDim2.fromOffset(60, 4), UDim2.new(1, -290, 1, -8), 12)
        label.TextColor3 = chosen.enabled and C.text or C.muted
        local minus = button(row, "-", UDim2.new(1, -220, 0, 10), UDim2.fromOffset(28, 32), C.panel)
        local input = make("TextBox", row, {
            Text = tostring(chosen.level), ClearTextOnFocus = false,
            Position = UDim2.new(1, -186, 0, 10), Size = UDim2.fromOffset(38, 32),
            BackgroundColor3 = C.bg, BorderSizePixel = 0, TextColor3 = C.text,
            Font = Enum.Font.GothamBold, TextSize = 14,
        })
        round(input, 5)
        text(row, "/ " .. maximum, UDim2.new(1, -142, 0, 10), UDim2.fromOffset(35, 32), 12)
        local plus = button(row, "+", UDim2.new(1, -102, 0, 10), UDim2.fromOffset(28, 32), C.panel)
        local maxButton = button(row, "MAX", UDim2.new(1, -68, 0, 10), UDim2.fromOffset(60, 32), C.panel)
        local function setLevel(value)
            if busy then input.Text = tostring(chosen.level) return end
            chosen.level = math.clamp(math.floor(value), 0, maximum)
            chosen.enabled = chosen.level > 0
            if chosen.enabled then config.enabled = true end
            render()
        end
        toggle.Activated:Connect(function()
            if busy then return end
            local item = state[selected].paths[branchIndex]
            item.enabled = not item.enabled
            if item.enabled then
                item.level = math.max(1, item.level)
                config.enabled = true
            end
            render()
        end)
        minus.Activated:Connect(function() setLevel(chosen.level - 1) end)
        plus.Activated:Connect(function() setLevel(chosen.level + 1) end)
        maxButton.Activated:Connect(function() setLevel(maximum) end)
        input.FocusLost:Connect(function()
            setLevel(tonumber(input.Text) or chosen.level)
        end)
    end
    updateSummary()
end

for index, core in ipairs(data.CORES) do
    local coreIndex = index
    local b = button(tabs, core.Name, UDim2.new(), UDim2.new(1, 0, 0, 40))
    b.LayoutOrder = index
    tabButtons[index] = b
    b.Activated:Connect(function()
        if busy then return end
        selected = coreIndex
        render()
    end)
end
enabledButton.Activated:Connect(function()
    if busy then return end
    state[selected].enabled = not state[selected].enabled
    render()
end)
clear.Activated:Connect(function()
    if busy then return end
    for _, config in ipairs(state) do
        config.enabled = false
        for _, branch in ipairs(config.paths) do branch.enabled = false end
    end
    render()
end)

local function run(withReset)
    if busy then return end
    local plan, _, err = getPlan()
    if not plan then status.Text = err return end
    if #plan == 0 then status.Text = "Chon it nhat mot cay / huong truoc." return end
    busy, cancelled = true, false
    apply.Text, resetApply.Text = "DANG CHAY...", "DANG CHAY..."
    task.spawn(function()
        local sent, rejected = 0, 0
        local function invoke(action, node)
            if cancelled or not alive then return false end
            local ok, result, detail = pcall(function()
                if node then return remote:InvokeServer(action, node) end
                return remote:InvokeServer(action)
            end)
            print("[SkillTreeUI]", action, node or "", "pcall:", ok, "response:", result, detail)
            if not alive then return false end
            if not ok then
                status.Text = "Loi goi server: " .. tostring(result)
                return false
            end
            -- The server contract is unavailable: report replies without assuming purchases.
            local refused = result == false or (type(result) == "table" and (result.success == false or result.ok == false))
            if refused then rejected = rejected + 1 end
            if action == "reset" and refused then
                status.Text = "Server tu choi reset: " .. tostring(detail or result)
                return false
            end
            task.wait(0.3)
            return true
        end
        local function execute()
            if withReset then
                status.Text = "Dang gui reset..."
                if not invoke("reset") then return end
                task.wait(0.5)
            end
            for index, node in ipairs(plan) do
                if cancelled or not alive then break end
                status.Text = ("Dang gui %d/%d: %s"):format(index, #plan, node)
                if not invoke("buyTo", node) then return end
                sent = sent + 1
            end
            if alive then
                status.Text = ("%s Da gui %d/%d yeu cau; %d phan hoi tu choi. Kiem tra cay / log de xac nhan.")
                    :format(cancelled and "Da dung." or "Xong luot gui.", sent, #plan, rejected)
            end
        end
        local ok, problem = pcall(execute)
        busy = false
        if alive then
            apply.Text, resetApply.Text = "CONG BUILD", "RESET + CONG BUILD"
            if not ok then status.Text = "Loi: " .. tostring(problem) end
        end
    end)
end
apply.Activated:Connect(function() run(false) end)
resetApply.Activated:Connect(function() run(true) end)
stop.Activated:Connect(function()
    if busy then
        cancelled = true
        status.Text = "Dung sau yeu cau dang cho. Yeu cau da gui khong the huy."
    end
end)
minimize.Activated:Connect(function() window.Visible = false restore.Visible = true end)
restore.Activated:Connect(function() window.Visible = true restore.Visible = false end)
close.Activated:Connect(function() gui:Destroy() end)
gui.Destroying:Connect(function() alive = false cancelled = true end)

-- Drag the title bar with mouse or touch.
local dragging, dragStart, startPosition, dragInput
local connections = {}
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging, dragStart, startPosition = true, input.Position, window.Position
        if input.UserInputType == Enum.UserInputType.Touch then dragInput = input end
    end
end)
table.insert(connections, UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input == dragInput) then
        local delta = input.Position - dragStart
        window.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X,
            startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
    end
end))
table.insert(connections, UIS.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input == dragInput then
        dragging, dragInput = false, nil
    end
end))
local function resize()
    local camera = workspace.CurrentCamera
    if camera then
        local size = camera.ViewportSize
        scale.Scale = math.min(1, math.max(0.1, math.min((size.X - 24) / 860, (size.Y - 80) / 590)))
    end
end
local cameraConnection
local function watchCamera()
    if cameraConnection then cameraConnection:Disconnect() end
    if workspace.CurrentCamera then
        cameraConnection = workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(resize)
    end
    resize()
end
table.insert(connections, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera))
gui.Destroying:Connect(function()
    for _, connection in ipairs(connections) do connection:Disconnect() end
    if cameraConnection then cameraConnection:Disconnect() end
end)
watchCamera()
render()
