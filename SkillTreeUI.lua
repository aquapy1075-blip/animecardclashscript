-- Run on the client (LocalScript). Uses the game's existing SkillTreeData/Remote.
-- Build stays in this UI during the current session, including character respawns.
-- Native presentation adapted from anime_duel_script.lua: horizontal tabs,
-- BuilderSans typography, theme palettes, outlined controls and appearance settings.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local player = Players.LocalPlayer
assert(player, "Run SkillTreeUI on the client.")
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("SkillTreeBuildUI")
if old and old:GetAttribute("BuildVersion") == 2 then
    old.Enabled = true
    local window = old:FindFirstChild("Window")
    local restore = old:FindFirstChild("Restore")
    if window then window.Visible = true end
    if restore then restore.Visible = false end
    return
end
if old then old:Destroy() end

local dataModule = RS:WaitForChild("SkillTreeData", 10)
local remote = RS:WaitForChild("SkillTreeRemote", 10)
assert(dataModule and remote and remote:IsA("RemoteFunction"), "Missing SkillTreeData / SkillTreeRemote.")
local data = require(dataModule)
assert(type(data) == "table" and type(data.CORES) == "table", "SkillTreeData.CORES unavailable.")

local themes={
    Midnight={bg='071522',side='091D2B',panel='0C2634',row='102F3E',text='EAFBFF',muted='88A8B8',accent='42DDEB',line='2D6274',selected='104B59',selectedText='D8FFFF',mint='53E1B0',gold='FFD47A',rose='FFA4BE',violet='C1AAFF'},
    Ocean={bg='08182B',side='0B2036',panel='0E2B42',row='12364D',text='EAF8FF',muted='8DADC6',accent='65C9FF',line='315A7A',selected='17465F',selectedText='DEF6FF',mint='53E1B0',gold='FFD47A',rose='FFA4BE',violet='C1AAFF'},
    Emerald={bg='071C23',side='09252D',panel='0B3036',row='103B3F',text='EAFFF8',muted='8AB7AE',accent='35DCB2',line='2C6663',selected='104F4A',selectedText='D5FFF1',mint='68E9B6',gold='FFD47A',rose='FFA4BE',violet='C1AAFF'},
    Violet={bg='151224',side='1D1931',panel='26203D',row='30294A',text='F5EFFF',muted='AAA0C4',accent='B49CFF',line='574B7C',selected='443364',selectedText='F4EAFF',mint='68E9B6',gold='FFD47A',rose='FFA4BE',violet='CBB5FF'},
    Rose={bg='211421',side='2B1C2B',panel='352236',row='402B42',text='FFF0F7',muted='BEA0B4',accent='F19EC3',line='735068',selected='58364F',selectedText='FFF0F8',mint='68E9B6',gold='FFD47A',rose='FFB3CC',violet='CBB5FF'},
    Light={bg='EDF5F7',side='E4EFF2',panel='F9FDFF',row='DDECF0',text='17333E',muted='526F7A',accent='0B7B8D',line='A3C4CE',selected='C9E8EA',selectedText='14566A',mint='197C61',gold='8D650B',rose='A74570',violet='7753A7'},
}
local function rgb(hex)
    return Color3.fromRGB(tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
end
local C, themeName, opacity = {}, "Midnight", 15
local roles = {bg="bg", side="side", panel="panel", field="row", text="text", muted="muted", accent="accent", selected="selected", green="mint", red="rose", gold="gold"}
for key, role in pairs(roles) do C[key] = rgb(themes.Midnight[role]) end
local styled, surfaces = setmetatable({}, {__mode="k"}), setmetatable({}, {__mode="k"})
local refreshAppearance = function() end
local function make(className, parent, properties)
    local obj = Instance.new(className)
    for key, value in pairs(properties or {}) do
        obj[key] = value
        if key == "BackgroundColor3" or key == "TextColor3" or key == "Color" or key == "ScrollBarImageColor3" then
            for role, color in pairs(C) do
                if value == color then
                    styled[obj] = styled[obj] or {}
                    styled[obj][key] = role
                    break
                end
            end
        end
    end
    obj.Parent = parent
    if obj:IsA("GuiObject") then
        obj.Selectable = false
        local base = obj.BackgroundTransparency
        if base < 1 then
            surfaces[obj] = base
            obj.BackgroundTransparency = base + (1 - base) * opacity / 100 * 0.3
        end
    end
    return obj
end
local function applyAppearance()
    for key, role in pairs(roles) do C[key] = rgb(themes[themeName][role]) end
    for obj, properties in pairs(styled) do
        if obj.Parent then for key, role in pairs(properties) do obj[key] = C[role] end end
    end
    for obj, base in pairs(surfaces) do
        if obj.Parent then obj.BackgroundTransparency = base + (1 - base) * opacity / 100 * 0.3 end
    end
    refreshAppearance()
end
local function round(obj, radius)
    make("UICorner", obj, {CornerRadius = UDim.new(0, radius or 8)})
end
local function text(parent, value, pos, size, fontSize)
    return make("TextLabel", parent, {
        BackgroundTransparency = 1, Text = value, Position = pos, Size = size,
        Font = Enum.Font.BuilderSans, TextSize = fontSize or 14, TextColor3 = C.text,
        TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true,
    })
end
local function button(parent, value, pos, size, color)
    local b = make("TextButton", parent, {
        Text = value, Position = pos, Size = size, BackgroundColor3 = color or C.field,
        TextColor3 = (color == C.accent or color == C.green or color == C.red) and C.bg or C.text,
        Font = Enum.Font.BuilderSansMedium, TextSize = 13,
        BorderSizePixel = 0, AutoButtonColor = true,
    })
    round(b)
    make("UIStroke", b, {Name="ButtonOutline", Thickness=1, Transparency=0.74, Color=C.accent})
    return b
end

local gui = make("ScreenGui", playerGui, {
    Name = "SkillTreeBuildUI", ResetOnSpawn = false, DisplayOrder = 9900, IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local window = make("Frame", gui, {
    Name = "Window", Size = UDim2.fromOffset(805, 565),
    Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5),
    BackgroundColor3 = C.bg, BorderSizePixel = 0,
})
gui:SetAttribute("BuildVersion", 2)
round(window, 18)
make("UIStroke", window, {Thickness=1, Transparency=0.38, Color=C.accent})
make("Frame", window, {Name="AccentLine", Position=UDim2.fromOffset(18, 0), Size=UDim2.new(1, -36, 0, 2), BackgroundColor3=C.accent, BorderSizePixel=0})
local scale = make("UIScale", window, {Scale = 1})
local restore = button(gui, "Skill Tree", UDim2.fromOffset(12, 80), UDim2.fromOffset(112, 38), C.accent)
restore.Name = "Restore"
restore.Visible = false
local header = make("Frame", window, {
    BackgroundTransparency = 1, Size = UDim2.new(1, -100, 0, 48), Active = true,
})
local iconTile = make("Frame", header, {Position=UDim2.fromOffset(12, 8), Size=UDim2.fromOffset(32, 32), BackgroundColor3=C.selected, BorderSizePixel=0})
round(iconTile, 10)
local icon = make("ImageLabel", iconTile, {BackgroundTransparency=1, Size=UDim2.fromScale(1, 1), Image="rbxthumb://type=GameIcon&id=" .. tostring(game.GameId or game.PlaceId) .. "&w=150&h=150", ScaleType=Enum.ScaleType.Crop})
round(icon, 10)
text(header, "SKILL TREE", UDim2.fromOffset(54, 4), UDim2.new(1, -62, 0, 22), 17).Font = Enum.Font.BuilderSansBold
text(header, "BUILD MANAGER  /  DUEL STYLE", UDim2.fromOffset(54, 25), UDim2.new(1, -62, 0, 16), 10).TextColor3 = C.muted
local badge = text(window, "READY", UDim2.new(1, -195, 0, 13), UDim2.fromOffset(96, 22), 11)
badge.TextXAlignment = Enum.TextXAlignment.Center
badge.TextColor3 = C.green
local minimize = button(window, "-", UDim2.new(1, -88, 0, 10), UDim2.fromOffset(32, 28))
local close = button(window, "X", UDim2.new(1, -48, 0, 10), UDim2.fromOffset(32, 28), C.red)
local tabs = make("ScrollingFrame", window, {
    Name="Sidebar", Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 0, 40),
    BackgroundColor3 = C.side, BorderSizePixel = 0, ScrollBarThickness = 0,
    CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.X,
    ScrollingDirection = Enum.ScrollingDirection.X,
})
make("UIPadding", tabs, {PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 4)})
make("UIListLayout", tabs, {Padding = UDim.new(0, 4), FillDirection=Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder})
make("Frame", window, {Position=UDim2.fromOffset(12, 88), Size=UDim2.new(1, -24, 0, 1), BackgroundColor3=C.accent, BackgroundTransparency=0.55, BorderSizePixel=0})
local pane = make("Frame", window, {
    Position = UDim2.fromOffset(10, 100), Size = UDim2.new(1, -20, 0, 290),
    BackgroundColor3 = C.panel, BorderSizePixel = 0,
})
round(pane)
local title = text(pane, "", UDim2.fromOffset(12, 8), UDim2.new(1, -190, 0, 28), 17)
text(pane, "Dung cay nay", UDim2.new(1, -178, 0, 10), UDim2.fromOffset(108, 28), 13).TextColor3 = C.muted
local enabledButton = button(pane, "", UDim2.new(1, -60, 0, 10), UDim2.fromOffset(48, 28))
round(enabledButton, 14)
local enabledKnob = make("Frame", enabledButton, {Size=UDim2.fromOffset(20, 20), Position=UDim2.fromOffset(4, 4), BackgroundColor3=C.muted, BorderSizePixel=0})
round(enabledKnob, 10)
local description = text(pane, "", UDim2.fromOffset(12, 42), UDim2.new(1, -24, 0, 42), 12)
description.TextColor3 = C.muted
local paths = make("ScrollingFrame", pane, {
    Position = UDim2.fromOffset(12, 92), Size = UDim2.new(1, -24, 1, -104),
    BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4,
    CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
})
make("UIListLayout", paths, {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder})
make("UIPadding", paths, {PaddingBottom = UDim.new(0, 6), PaddingRight = UDim.new(0, 6)})
local summary = text(window, "", UDim2.fromOffset(18, 400), UDim2.new(1, -36, 0, 48), 13)
local status = text(window, "San sang. Build chi duoc giu trong phien choi nay.",
    UDim2.fromOffset(18, 452), UDim2.new(1, -36, 0, 42), 13)
status.TextColor3 = C.muted
local apply = button(window, "CONG BUILD", UDim2.fromOffset(18, 506), UDim2.fromOffset(180, 36), C.green)
local resetApply = button(window, "RESET + CONG BUILD", UDim2.fromOffset(210, 506), UDim2.fromOffset(210, 36), C.accent)
local stop = button(window, "DUNG", UDim2.fromOffset(432, 506), UDim2.fromOffset(100, 36), C.red)
local clear = button(window, "XOA LUA CHON", UDim2.fromOffset(544, 506), UDim2.fromOffset(160, 36))
local footer = text(window, "Luck  /  Chon huong de tao build", UDim2.new(0, 18, 1, -20), UDim2.new(1, -36, 0, 16), 10)
footer.TextColor3 = C.muted
local appearancePane = make("Frame", window, {
    Name="Appearance", Position=UDim2.fromOffset(10, 100), Size=UDim2.new(1, -20, 0, 290),
    BackgroundColor3=C.panel, BorderSizePixel=0, Visible=false,
})
round(appearancePane)
text(appearancePane, "APPEARANCE", UDim2.fromOffset(14, 10), UDim2.new(1, -28, 0, 28), 17).Font = Enum.Font.BuilderSansBold
text(appearancePane, "Cung bang mau va kieu giao dien Anime Duel. Doi theme khong thay doi build.",
    UDim2.fromOffset(14, 43), UDim2.new(1, -28, 0, 32), 13).TextColor3 = C.muted
local themeButtons = {}
for index, name in ipairs({"Midnight", "Ocean", "Emerald", "Violet", "Rose", "Light"}) do
    local choice = name
    local b = button(appearancePane, name,
        UDim2.new((index - 1) % 3 / 3, 14, 0, 88 + math.floor((index - 1) / 3) * 46),
        UDim2.new(1 / 3, -22, 0, 36))
    themeButtons[name] = b
    b.Activated:Connect(function() themeName = choice applyAppearance() end)
end
local opacityRow = make("Frame", appearancePane, {Position=UDim2.fromOffset(14, 193), Size=UDim2.new(1, -28, 0, 46), BackgroundColor3=C.field, BorderSizePixel=0})
round(opacityRow)
text(opacityRow, "Transparency", UDim2.fromOffset(10, 0), UDim2.new(1, -200, 1, 0), 13)
local opacityMinus = button(opacityRow, "-5", UDim2.new(1, -174, 0, 7), UDim2.fromOffset(44, 32))
local opacityValue = text(opacityRow, "15%", UDim2.new(1, -122, 0, 7), UDim2.fromOffset(60, 32), 13)
opacityValue.TextXAlignment = Enum.TextXAlignment.Center
local opacityPlus = button(opacityRow, "+5", UDim2.new(1, -54, 0, 7), UDim2.fromOffset(44, 32))
opacityMinus.Activated:Connect(function() opacity = math.max(0, opacity - 5) applyAppearance() end)
opacityPlus.Activated:Connect(function() opacity = math.min(65, opacity + 5) applyAppearance() end)
text(appearancePane, "Right Shift: an / hien UI. Build va theme duoc giu trong phien choi hien tai.",
    UDim2.fromOffset(14, 244), UDim2.new(1, -168, 0, 36), 12).TextColor3 = C.muted
local unload = button(appearancePane, "UNLOAD UI", UDim2.new(1, -136, 0, 248), UDim2.fromOffset(122, 30), C.red)
unload.Activated:Connect(function() gui:Destroy() end)

local state, tabButtons = {}, {}
local settingsTab
local selected = 1
local compact = false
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
            b.BackgroundColor3 = selected == index and C.selected or C.side
            b.TextColor3 = selected == index and C.accent or C.muted
        end
    end
    local _, _, err = getPlan()
    summary.Text = ("%d cay | %d node | Du kien %d diem tu cay trong.\n%s")
        :format(active, nodes, nodes * (tonumber(data.COST) or 2), err or "Chi gui yeu cau khi bam CONG BUILD / RESET + CONG BUILD.")
    summary.TextColor3 = err and C.gold or C.text
    if settingsTab then
        settingsTab.BackgroundColor3 = selected == 0 and C.selected or C.side
        settingsTab.TextColor3 = selected == 0 and C.accent or C.muted
    end
end

local render
render = function()
    pane.Visible = selected ~= 0
    appearancePane.Visible = selected == 0
    updateSummary()
    if selected == 0 then footer.Text = "Settings  /  Right Shift: an / hien UI" return end
    for _, child in ipairs(paths:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    local core, config = data.CORES[selected], state[selected]
    title.Text = core.Name
    footer.Text = core.Name .. "  /  Right Shift: an / hien UI"
    enabledButton.Text = ""
    enabledButton.BackgroundColor3 = config.enabled and C.selected or C.field
    enabledKnob.Position = UDim2.fromOffset(config.enabled and 24 or 4, 4)
    enabledKnob.BackgroundColor3 = config.enabled and C.accent or C.muted
    description.Text = "Bat tung huong, nhap muc hoac bam - / + / MAX. Node goc duoc cong truoc."
    if core.Gates then
        description.Text = "Luck: muc 6 can 4 huong dat 5; muc 10 can 3 huong dat 9."
    end
    for p, branch in ipairs(core.Paths) do
        local branchIndex = p
        local chosen = config.paths[p]
        local maximum = #branch.Values
        local row = make("Frame", paths, {
            Size = UDim2.new(1, 0, 0, compact and 88 or 52), BackgroundColor3 = C.field,
            BorderSizePixel = 0, LayoutOrder = p,
        })
        round(row)
        local toggle = button(row, "", UDim2.fromOffset(6, 12), UDim2.fromOffset(44, 28), chosen.enabled and C.selected or C.panel)
        toggle.Name = "PathToggle"
        round(toggle, 14)
        local knob = make("Frame", toggle, {Position=UDim2.fromOffset(chosen.enabled and 20 or 4, 4), Size=UDim2.fromOffset(20, 20), BackgroundColor3=chosen.enabled and C.accent or C.muted, BorderSizePixel=0})
        round(knob, 10)
        local label = text(row, tostring(p) .. ". " .. branch.Name,
            UDim2.fromOffset(60, 4), compact and UDim2.new(1, -70, 0, 36) or UDim2.new(1, -290, 1, -8), 12)
        label.TextColor3 = chosen.enabled and C.text or C.muted
        local controlY = compact and 46 or 10
        local minus = button(row, "-", UDim2.new(1, -220, 0, controlY), UDim2.fromOffset(28, 32), C.panel)
        local input = make("TextBox", row, {
            Text = tostring(chosen.level), ClearTextOnFocus = false,
            Position = UDim2.new(1, -186, 0, controlY), Size = UDim2.fromOffset(38, 32),
            BackgroundColor3 = C.bg, BorderSizePixel = 0, TextColor3 = C.text,
            Font = Enum.Font.BuilderSansBold, TextSize = 14,
        })
        round(input, 5)
        text(row, "/ " .. maximum, UDim2.new(1, -142, 0, controlY), UDim2.fromOffset(35, 32), 12)
        local plus = button(row, "+", UDim2.new(1, -102, 0, controlY), UDim2.fromOffset(28, 32), C.panel)
        local maxButton = button(row, "MAX", UDim2.new(1, -68, 0, controlY), UDim2.fromOffset(60, 32), C.panel)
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
    local b = button(tabs, core.Name, UDim2.new(), UDim2.fromOffset(#core.Name * 6 + 72, 32))
    b.LayoutOrder = index
    tabButtons[index] = b
    b.Activated:Connect(function()
        if busy then return end
        selected = coreIndex
        render()
    end)
end
settingsTab = button(tabs, "Settings", UDim2.new(), UDim2.fromOffset(104, 32))
settingsTab.LayoutOrder = #data.CORES + 1
settingsTab.Activated:Connect(function() selected = 0 render() end)
refreshAppearance = function()
    for name, b in pairs(themeButtons) do
        b.BackgroundColor3 = name == themeName and C.selected or C.field
        b.TextColor3 = name == themeName and C.accent or C.text
    end
    opacityValue.Text = tostring(opacity) .. "%"
    badge.TextColor3 = busy and C.gold or C.green
    render()
end
enabledButton.Activated:Connect(function()
    if busy or selected == 0 then return end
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
    badge.Text = "RUNNING"
    badge.TextColor3 = C.gold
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
            badge.Text = "READY"
            badge.TextColor3 = C.green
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
close.Activated:Connect(function() window.Visible = false restore.Visible = true end)
gui.Destroying:Connect(function() alive = false cancelled = true end)

-- Drag the title bar with mouse or touch.
local dragging, dragStart, startPosition, dragInput
local connections = {}
table.insert(connections, UIS.InputBegan:Connect(function(input, used)
    if not used and input.KeyCode == Enum.KeyCode.RightShift and not UIS:GetFocusedTextBox() then
        window.Visible = not window.Visible
        restore.Visible = not window.Visible
    end
end))
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging, dragStart, startPosition = true, input.Position, window.Position
        if input.UserInputType == Enum.UserInputType.Touch then dragInput = input end
    end
end)
table.insert(connections, UIS.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input == dragInput) then
        local delta = input.Position - dragStart
        local camera = workspace.CurrentCamera
        if not camera then return end
        local view = camera.ViewportSize
        local halfW, halfH = window.Size.X.Offset * scale.Scale / 2, window.Size.Y.Offset * scale.Scale / 2
        window.Position = UDim2.fromOffset(
            math.clamp(startPosition.X.Scale * view.X + startPosition.X.Offset + delta.X, halfW, view.X - halfW),
            math.clamp(startPosition.Y.Scale * view.Y + startPosition.Y.Offset + delta.Y, halfH, view.Y - halfH))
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
        local wasCompact = compact
        compact = size.X < 680
        local width = compact and math.max(260, size.X - 16) or 805
        local height = compact and 650 or 565
        window.Size = UDim2.fromOffset(width, height)
        window.Position = UDim2.fromScale(0.5, 0.5)
        scale.Scale = math.min(1, math.max(0.1, math.min((size.X - 16) / width, (size.Y - 16) / height)))
        badge.Visible = not compact
        pane.Size = UDim2.new(1, -20, 0, compact and 280 or 290)
        appearancePane.Size = pane.Size
        summary.Position = UDim2.fromOffset(18, compact and 390 or 400)
        summary.Size = UDim2.new(1, -36, 0, compact and 64 or 48)
        status.Position = UDim2.fromOffset(18, compact and 460 or 452)
        status.Size = UDim2.new(1, -36, 0, compact and 64 or 42)
        if compact then
            apply.Position = UDim2.fromOffset(18, 536)
            resetApply.Position = UDim2.new(0.5, 6, 0, 536)
            stop.Position = UDim2.fromOffset(18, 582)
            clear.Position = UDim2.new(0.5, 6, 0, 582)
            for _, b in ipairs({apply, resetApply, stop, clear}) do b.Size = UDim2.new(0.5, -24, 0, 36) end
        else
            apply.Position, apply.Size = UDim2.fromOffset(18, 506), UDim2.fromOffset(180, 36)
            resetApply.Position, resetApply.Size = UDim2.fromOffset(210, 506), UDim2.fromOffset(210, 36)
            stop.Position, stop.Size = UDim2.fromOffset(432, 506), UDim2.fromOffset(100, 36)
            clear.Position, clear.Size = UDim2.fromOffset(544, 506), UDim2.fromOffset(160, 36)
        end
        if compact ~= wasCompact then render() end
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
applyAppearance()
