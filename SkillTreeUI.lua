-- Run on the client (LocalScript). Uses the game's existing SkillTreeData/Remote.
-- Named loadouts and profiles; optional executor-local JSON storage.
-- Native presentation adapted from anime_duel_script.lua: horizontal tabs,
-- BuilderSans typography, theme palettes, outlined controls and appearance settings.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")
local env = getgenv and getgenv() or _G
local session = type(env.SkillTreeBuildSession)=="table" and env.SkillTreeBuildSession or {}
session.profiles = type(session.profiles)=="table" and session.profiles or {}
env.SkillTreeBuildSession = session
local manager = {ui={}}
local geometry = {width=805,height=565,zoom=0,x=.5,y=.5}
local render, resize
local refreshManagers = function() end
local remember = function() end
local player = Players.LocalPlayer
assert(player, "Run SkillTreeUI on the client.")
local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("SkillTreeBuildUI")
if old and old:GetAttribute("BuildVersion") == 3 then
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
gui:SetAttribute("BuildVersion", 3)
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
local badge = text(window, "READY", UDim2.new(1, -240, 0, 13), UDim2.fromOffset(96, 22), 11)
badge.TextXAlignment = Enum.TextXAlignment.Center
badge.TextColor3 = C.green
local minimize = button(window, "-", UDim2.new(1, -88, 0, 10), UDim2.fromOffset(32, 28))
button(window,"Size",UDim2.new(1,-136,0,10),UDim2.fromOffset(40,28)).Activated:Connect(function() selected=0 render() end)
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
text(pane, "Use this tree", UDim2.new(1, -178, 0, 10), UDim2.fromOffset(108, 28), 13).TextColor3 = C.muted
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
local status = text(window, "Ready. Choose paths, then apply.",
    UDim2.fromOffset(18, 452), UDim2.new(1, -36, 0, 42), 13)
status.TextColor3 = C.muted
local apply = button(window, "APPLY BUILD", UDim2.fromOffset(18, geometry.height-59), UDim2.fromOffset(180, 36), C.green)
local resetApply = button(window, "RESET + APPLY", UDim2.fromOffset(210, geometry.height-59), UDim2.fromOffset(210, 36), C.accent)
local stop = button(window, "STOP", UDim2.fromOffset(432, geometry.height-59), UDim2.fromOffset(100, 36), C.red)
local clear = button(window, "CLEAR BUILD", UDim2.fromOffset(544, geometry.height-59), UDim2.fromOffset(160, 36))
local footer = text(window, "Luck  /  Select paths to build", UDim2.new(0, 18, 1, -20), UDim2.new(1, -36, 0, 16), 10)
footer.TextColor3 = C.muted
local function scrollPage(name)
    local page = make("ScrollingFrame", window, {
        Name=name, Position=UDim2.fromOffset(10, 100), Size=UDim2.new(1, -20, 0, 290),
        BackgroundColor3=C.panel, BorderSizePixel=0, Visible=false,
        CanvasSize=UDim2.new(), AutomaticCanvasSize=Enum.AutomaticSize.Y, ScrollBarThickness=4,
    })
    round(page)
    make("UIPadding", page, {PaddingTop=UDim.new(0, 10), PaddingBottom=UDim.new(0, 12), PaddingLeft=UDim.new(0, 12), PaddingRight=UDim.new(0, 12)})
    make("UIListLayout", page, {Padding=UDim.new(0, 8), SortOrder=Enum.SortOrder.LayoutOrder})
    return page
end
local function panelRow(page, height)
    local row = make("Frame", page, {Size=UDim2.new(1, -4, 0, height or 44), BackgroundColor3=C.field, BorderSizePixel=0})
    row.LayoutOrder = #page:GetChildren()
    round(row)
    return row
end
local function panelLabel(page, caption)
    local row = panelRow(page, 28)
    text(row, caption, UDim2.fromOffset(10, 0), UDim2.new(1, -20, 1, 0), 14).Font = Enum.Font.BuilderSansBold
end
local function field(parent, name, value, position, size)
    local box = make("TextBox", parent, {Name=name, Text=value, ClearTextOnFocus=false,
        Position=position, Size=size, Font=Enum.Font.BuilderSans, TextSize=13,
        TextColor3=C.text, BackgroundColor3=C.bg, BorderSizePixel=0})
    round(box, 6)
    return box
end
local function actions(page, definitions)
    local row = panelRow(page, 44)
    for i, def in ipairs(definitions) do
        local callback = def[2]
        local b = button(row, def[1], UDim2.new((i-1)/#definitions, 6, 0, 6), UDim2.new(1/#definitions, -12, 0, 32))
        b.Activated:Connect(callback)
    end
    return row
end
local function listHost(page)
    local host = make("Frame", page, {Size=UDim2.new(1, -4, 0, 0), AutomaticSize=Enum.AutomaticSize.Y, BackgroundTransparency=1})
    host.LayoutOrder = #page:GetChildren()
    make("UIListLayout", host, {Padding=UDim.new(0, 5), SortOrder=Enum.SortOrder.LayoutOrder})
    return host
end
local appearancePane = scrollPage("Appearance")
panelLabel(appearancePane, "THEME")
local themeButtons = {}
do
    local row = panelRow(appearancePane, 88)
    for index, name in ipairs({"Midnight", "Ocean", "Emerald", "Violet", "Rose", "Light"}) do
        local choice = name
        local b = button(row, name, UDim2.new((index-1)%3/3, 6, 0, 6+math.floor((index-1)/3)*40), UDim2.new(1/3, -12, 0, 32))
        themeButtons[name] = b
        b.Activated:Connect(function() themeName=choice applyAppearance() end)
    end
end
local opacityRow = panelRow(appearancePane)
text(opacityRow, "Transparency", UDim2.fromOffset(10, 0), UDim2.new(1, -200, 1, 0), 13)
local opacityValue = text(opacityRow, "15%", UDim2.new(1, -122, 0, 6), UDim2.fromOffset(60, 32), 13)
opacityValue.TextXAlignment = Enum.TextXAlignment.Center
button(opacityRow, "-5", UDim2.new(1, -174, 0, 6), UDim2.fromOffset(44, 32)).Activated:Connect(function() opacity=math.max(0, opacity-5) applyAppearance() end)
button(opacityRow, "+5", UDim2.new(1, -54, 0, 6), UDim2.fromOffset(44, 32)).Activated:Connect(function() opacity=math.min(65, opacity+5) applyAppearance() end)
panelLabel(appearancePane, "WINDOW SIZE")
do
    local row = panelRow(appearancePane, 88)
    local presets = {{"Auto",0},{"Small",65},{"Medium",80},{"Large",100},{"Extra large",115}}
    manager.ui.presets = {}
    for i, preset in ipairs(presets) do
        local value = preset[2]
        local b = button(row, preset[1], UDim2.new((i-1)%3/3, 6, 0, 6+math.floor((i-1)/3)*40), UDim2.new(1/3, -12, 0, 32))
        manager.ui.presets[value] = b
        b.Activated:Connect(function() geometry.zoom=value resize() end)
    end
    row = panelRow(appearancePane)
    text(row, "Size adjustment", UDim2.fromOffset(10,0), UDim2.new(1,-190,1,0),13)
    manager.ui.zoom = text(row, "Auto", UDim2.new(1,-126,0,6), UDim2.fromOffset(70,32),13)
    manager.ui.zoom.TextXAlignment = Enum.TextXAlignment.Center
    local function step(amount)
        local value=geometry.zoom==0 and (UIS.TouchEnabled and 80 or 100) or geometry.zoom
        geometry.zoom=math.clamp(value+amount,55,125)
        resize()
    end
    button(row, "Size -", UDim2.new(1,-186,0,6), UDim2.fromOffset(54,32)).Activated:Connect(function() step(-5) end)
    button(row, "Size +", UDim2.new(1,-54,0,6), UDim2.fromOffset(48,32)).Activated:Connect(function() step(5) end)
    row = panelRow(appearancePane)
    text(row, "Width / Height", UDim2.fromOffset(10,0), UDim2.new(1,-180,1,0),13)
    manager.ui.width = field(row,"WindowWidth","805",UDim2.new(1,-164,0,6),UDim2.fromOffset(72,32))
    manager.ui.height = field(row,"WindowHeight","565",UDim2.new(1,-82,0,6),UDim2.fromOffset(72,32))
    manager.ui.width.FocusLost:Connect(function() manager.setDimension("width",manager.ui.width.Text) end)
    manager.ui.height.FocusLost:Connect(function() manager.setDimension("height",manager.ui.height.Text) end)
    actions(appearancePane, {{"CENTER",function() geometry.x=.5 geometry.y=.5 resize() end},
        {"RESET SIZE",function() geometry.width=805 geometry.height=565 geometry.zoom=0 geometry.x=.5 geometry.y=.5 resize() end}})
end
panelLabel(appearancePane, "Right Shift: show/hide. Drag the corner to resize.")
actions(appearancePane, {{"UNLOAD UI",function() gui:Destroy() end}})

local loadoutPane = scrollPage("Loadouts")
panelLabel(loadoutPane, "LOADOUTS")
do
    local row=panelRow(loadoutPane)
    text(row,"Name",UDim2.fromOffset(10,0),UDim2.fromOffset(70,44),13)
    manager.ui.loadoutName=field(row,"LoadoutName","Loadout 1",UDim2.fromOffset(80,6),UDim2.new(1,-90,0,32))
end
actions(loadoutPane, {{"NEW / COPY",function() manager.createLoadout() end},
    {"RENAME",function() manager.renameLoadout() end}, {"DELETE LOADOUT",function() manager.deleteLoadout() end}})
panelLabel(loadoutPane, "Select to switch. Edits are kept automatically.")
manager.ui.loadoutList=listHost(loadoutPane)
panelLabel(loadoutPane, "Config > SAVE keeps all loadouts for next time.")

local configPane = scrollPage("Config")
panelLabel(configPane, "PROFILES")
do
    local row=panelRow(configPane)
    text(row,"Profile name",UDim2.fromOffset(10,0),UDim2.fromOffset(100,44),13)
    manager.ui.profileName=field(row,"ProfileName","Default",UDim2.fromOffset(114,6),UDim2.new(1,-124,0,32))
end
actions(configPane, {{"SAVE",function() manager.saveProfile() end}, {"LOAD",function() manager.loadProfile() end}, {"DELETE PROFILE",function() manager.deleteProfile() end}})
panelLabel(configPane, "SAVED PROFILES")
manager.ui.profileList=listHost(configPane)
manager.ui.autoStatus=text(panelRow(configPane,36),"Auto Load: Off",UDim2.fromOffset(10,0),UDim2.new(1,-20,1,0),13)
actions(configPane, {{"SET AUTO LOAD",function() manager.setAutoProfile() end}, {"CLEAR AUTO LOAD",function() manager.clearAutoProfile() end}})
manager.ui.storage=text(panelRow(configPane,56),"",UDim2.fromOffset(10,0),UDim2.new(1,-20,1,0),13)
panelLabel(configPane, "Profiles include loadouts, theme and window size.")

local state, tabButtons = {}, {}
local settingsTab, loadoutsTab, configTab
local selected = 1
local compact = false
local busy, cancelled, alive = false, false, true
for index, core in ipairs(data.CORES) do
    state[index] = {enabled = false, paths = {}}
    for p, branch in ipairs(core.Paths) do
        state[index].paths[p] = {enabled = false, level = math.min(1, #branch.Values)}
    end
end

-- Loadouts keep independent builds. Profiles also include appearance/geometry.
do
    local function finite(value, fallback, low, high)
        local n=tonumber(value)
        if not n or n~=n or n==math.huge or n==-math.huge then return fallback end
        return math.clamp(n,low,high)
    end
    local function nameOf(value, profile)
        if type(value)~="string" then return nil end
        local name=value:match("^%s*(.-)%s*$")
        if #name<1 or #name>40 or name:find("[%c]") then return nil end
        if profile and not name:match("^[%w_-]+$") then return nil end
        return name
    end
    local function pack(build)
        local out={}
        for i,core in ipairs(data.CORES) do
            local item={enabled=build[i].enabled,paths={}}
            for p,path in ipairs(build[i].paths) do item.paths[tostring(p)]={enabled=path.enabled,level=path.level} end
            out[core.Name]=item
        end
        return out
    end
    local function unpackBuild(raw)
        local out={}
        for i,core in ipairs(data.CORES) do
            local item=type(raw)=="table" and raw[core.Name]
            item=type(item)=="table" and item or {}
            out[i]={enabled=item.enabled==true,paths={}}
            for p,path in ipairs(core.Paths) do
                local incoming=type(item.paths)=="table" and (item.paths[tostring(p)] or item.paths[p])
                incoming=type(incoming)=="table" and incoming or {}
                local level=math.floor(finite(incoming.level,1,0,#path.Values))
                out[i].paths[p]={enabled=incoming.enabled==true and level>0,level=level}
            end
        end
        return out
    end
    local function sorted(map)
        local names={}
        for name in pairs(map) do names[#names+1]=name end
        table.sort(names)
        return names
    end
    local function copyGeometry(raw)
        raw=type(raw)=="table" and raw or {}
        local zoom=finite(raw.zoom,0,0,125)
        return {width=finite(raw.width,805,600,1200),height=finite(raw.height,565,420,1000),
            zoom=zoom==0 and 0 or math.max(55,zoom),x=finite(raw.x,.5,0,1),y=finite(raw.y,.5,0,1)}
    end
    local folder="SkillTreeBuildUI/"..tostring(player.UserId or "Local")
    local disk=type(readfile)=="function" and type(writefile)=="function" and type(makefolder)=="function"
    local function readJson(path)
        if not disk then return nil end
        local ok,value=pcall(function() return HttpService:JSONDecode(readfile(path)) end)
        return ok and type(value)=="table" and value or nil
    end
    local function writeJson(path,value)
        if not disk then return false end
        return pcall(function()
            for _,dir in ipairs({"SkillTreeBuildUI",folder,folder.."/profiles"}) do
                if type(isfolder)~="function" or not isfolder(dir) then pcall(makefolder,dir) end
            end
            writefile(path,HttpService:JSONEncode(value))
        end)
    end
    manager.loadouts={["Loadout 1"]=pack(state),["Loadout 2"]=pack(state)}
    manager.active="Loadout 1"
    manager.names={}
    manager.auto=session.auto
    manager.profile="Default"
    manager.storage=disk and "Local storage ready." or "Session only. File APIs unavailable."
    local function stash() manager.loadouts[manager.active]=pack(state) end
    local function snapshot()
        stash()
        local builds={}
        for name,build in pairs(manager.loadouts) do builds[name]=pack(unpackBuild(build)) end
        return {version=1,loadouts=builds,active=manager.active,theme=themeName,opacity=opacity,geometry=copyGeometry(geometry)}
    end
    remember=function() session.current=snapshot() end
    local function message(value)
        manager.storage=value
        status.Text=value
        refreshManagers()
    end
    local function idle()
        if busy then message("Stop the current run first.") return false end
        return true
    end
    local function restore(raw)
        if type(raw)~="table" or raw.version~=1 or type(raw.loadouts)~="table" then return false end
        local builds,count={},0
        for name,build in pairs(raw.loadouts) do
            if nameOf(name) and type(build)=="table" then
                builds[name]=pack(unpackBuild(build)) count=count+1
                if count>=64 then break end
            end
        end
        if count==0 then return false end
        manager.loadouts=builds
        manager.active=builds[raw.active] and raw.active or sorted(builds)[1]
        state=unpackBuild(builds[manager.active])
        manager.ui.loadoutName.Text=manager.active
        themeName=themes[raw.theme] and raw.theme or "Midnight"
        opacity=finite(raw.opacity,15,0,65)
        geometry=copyGeometry(raw.geometry)
        if render and resize then resize() applyAppearance() end
        return true
    end
    function manager.selectLoadout(name)
        if not idle() or not manager.loadouts[name] then return end
        stash()
        manager.active=name state=unpackBuild(manager.loadouts[name])
        manager.ui.loadoutName.Text=name
        render()
        status.Text="Selected "..name..". Apply when ready."
    end
    function manager.createLoadout()
        if not idle() then return end
        local name=nameOf(manager.ui.loadoutName.Text)
        if not name then message("Use a loadout name (1-40 characters).") return end
        if manager.loadouts[name] then message("Name already exists. Select or rename it.") return end
        if #sorted(manager.loadouts)>=64 then message("Maximum 64 loadouts.") return end
        stash() manager.loadouts[name]=pack(state) manager.active=name
        render() message("Created "..name.." from the current build.")
    end
    function manager.renameLoadout()
        if not idle() then return end
        local name=nameOf(manager.ui.loadoutName.Text)
        if not name then message("Enter a valid loadout name.") return end
        if manager.loadouts[name] and name~=manager.active then message("Name already exists.") return end
        stash()
        local build=manager.loadouts[manager.active]
        manager.loadouts[manager.active]=nil manager.loadouts[name]=build manager.active=name
        render() message("Renamed to "..name..".")
    end
    function manager.deleteLoadout()
        if not idle() then return end
        if #sorted(manager.loadouts)<2 then message("Keep at least one loadout.") return end
        manager.loadouts[manager.active]=nil
        manager.active=sorted(manager.loadouts)[1] state=unpackBuild(manager.loadouts[manager.active])
        manager.ui.loadoutName.Text=manager.active
        render() message("Loadout deleted.")
    end
    local function profileName()
        return nameOf(manager.ui.profileName.Text,true)
    end
    local function addName(name) manager.names[name]=true end
    function manager.saveProfile()
        if not idle() then return false end
        local name=profileName()
        if not name then message("Profile name: letters, numbers, _ or -.") return false end
        local value=snapshot()
        if disk and not writeJson(folder.."/profiles/"..name..".json",value) then message("Save failed. Check local storage.") return false end
        session.profiles[name]=value addName(name) manager.profile=name
        local indexed=not disk or writeJson(folder.."/index.json",sorted(manager.names))
        local automatic=not disk or writeJson(folder.."/autoload.json",{profile=name})
        if automatic then manager.auto=name session.auto=name end
        if not indexed or not automatic then message("Saved "..name..". Index or Auto Load write failed.")
        else message((disk and "Saved: " or "Saved for this session: ")..name..". Auto Load set.") end
        remember()
        return true
    end
    function manager.loadProfile()
        if not idle() then return false end
        local name=profileName()
        if not name then message("Enter a valid profile name.") return false end
        local value
        if disk then value=readJson(folder.."/profiles/"..name..".json") else value=session.profiles[name] end
        if not restore(value) then message("Profile missing or invalid.") return false end
        addName(name) manager.profile=name
        message("Loaded "..name..". No points spent.") remember()
        return true
    end
    function manager.deleteProfile()
        if not idle() then return end
        local name=profileName()
        if not name or not manager.names[name] then message("Select a saved profile.") return end
        if manager.auto==name then message("Clear Auto Load before deleting this profile.") return end
        if disk and (type(delfile)~="function" or not pcall(delfile,folder.."/profiles/"..name..".json")) then message("Delete failed or unavailable.") return end
        session.profiles[name]=nil manager.names[name]=nil
        local indexed=not disk or writeJson(folder.."/index.json",sorted(manager.names))
        message(indexed and "Profile deleted." or "Deleted. Profile index write failed.")
    end
    function manager.setAutoProfile()
        if not idle() then return end
        local name=profileName()
        if not name or not manager.names[name] then message("Save the profile first.") return end
        if disk and not writeJson(folder.."/autoload.json",{profile=name}) then message("Auto Load write failed.") return end
        manager.auto=name session.auto=name message("Auto Load: "..name)
    end
    function manager.clearAutoProfile()
        if not idle() then return end
        if disk and not writeJson(folder.."/autoload.json",{}) then message("Auto Load write failed.") return end
        manager.auto=nil session.auto=nil message("Auto Load off.")
    end
    function manager.setDimension(key,value)
        geometry[key]=math.floor(finite(value,geometry[key],key=="width" and 600 or 420,key=="width" and 1200 or 1000))
        resize()
    end
    function manager.refreshGeometry()
        manager.ui.width.Text=tostring(math.floor(geometry.width))
        manager.ui.height.Text=tostring(math.floor(geometry.height))
        manager.ui.zoom.Text=geometry.zoom==0 and "Auto" or tostring(geometry.zoom).."%"
        for value,b in pairs(manager.ui.presets) do
            b.BackgroundColor3=value==geometry.zoom and C.selected or C.field
            b.TextColor3=value==geometry.zoom and C.accent or C.text
        end
    end
    local function rebuildList(host,names,active,callback)
        for _,child in ipairs(host:GetChildren()) do if child:IsA("TextButton") then child:Destroy() end end
        for i,name in ipairs(names) do
            local choice=name
            local b=button(host,name,UDim2.new(),UDim2.new(1,0,0,34),name==active and C.selected or C.field)
            b.LayoutOrder=i
            b.TextColor3=name==active and C.accent or C.text
            b.Activated:Connect(function() callback(choice) end)
        end
    end
    refreshManagers=function()
        manager.ui.storage.Text=manager.storage
        manager.ui.autoStatus.Text="Auto Load: "..(manager.auto or "Off")
        rebuildList(manager.ui.loadoutList,sorted(manager.loadouts),manager.active,manager.selectLoadout)
        rebuildList(manager.ui.profileList,sorted(manager.names),manager.profile,function(name)
            manager.ui.profileName.Text=name manager.profile=name refreshManagers()
        end)
        manager.refreshGeometry()
    end
    function manager.initialize()
        local index=readJson(folder.."/index.json")
        if index then for _,name in ipairs(index) do if nameOf(name,true) then addName(name) end end end
        for name in pairs(session.profiles) do if nameOf(name,true) then addName(name) end end
        if session.current then restore(session.current) end
        local auto=readJson(folder.."/autoload.json")
        if auto then manager.auto=nameOf(auto.profile,true) session.auto=manager.auto end
        if manager.auto then
            manager.ui.profileName.Text=manager.auto
            manager.loadProfile()
        end
        manager.ui.loadoutName.Text=manager.active
        refreshManagers()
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
                        return nil, 0, ("%s: level %d needs %d paths at level %d (%d/%d).")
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
    summary.Text = ("%s | %d trees | %d nodes | %d points from empty.\n%s")
        :format(manager.active, active, nodes, nodes * (tonumber(data.COST) or 2), err or "Chi gui yeu cau khi bam APPLY BUILD / RESET + APPLY.")
    summary.TextColor3 = err and C.gold or C.text
    for key, b in pairs({[-1]=loadoutsTab,[-2]=configTab}) do
        b.BackgroundColor3=selected==key and C.selected or C.side
        b.TextColor3=selected==key and C.accent or C.muted
    end
    if settingsTab then
        settingsTab.BackgroundColor3 = selected == 0 and C.selected or C.side
        settingsTab.TextColor3 = selected == 0 and C.accent or C.muted
    end
end

render = function()
    pane.Visible = selected > 0
    loadoutPane.Visible = selected == -1
    configPane.Visible = selected == -2
    appearancePane.Visible = selected == 0
    updateSummary()
    remember()
    refreshManagers()
    if selected <= 0 then
        footer.Text = (selected==0 and "Settings" or selected==-1 and "Loadouts" or "Config") .. "  /  Right Shift: show/hide"
        return
    end
    for _, child in ipairs(paths:GetChildren()) do
        if child:IsA("Frame") then child:Destroy() end
    end
    local core, config = data.CORES[selected], state[selected]
    title.Text = core.Name
    footer.Text = core.Name .. "  /  Right Shift: show/hide"
    enabledButton.Text = ""
    enabledButton.BackgroundColor3 = config.enabled and C.selected or C.field
    enabledKnob.Position = UDim2.fromOffset(config.enabled and 24 or 4, 4)
    enabledKnob.BackgroundColor3 = config.enabled and C.accent or C.muted
    description.Text = "Enable paths and set target levels. Root first."
    if core.Gates then
        description.Text = "Level 6: 4 paths at 5. Level 10: 3 paths at 9."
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
loadoutsTab = button(tabs, "Loadouts", UDim2.new(), UDim2.fromOffset(104, 32))
loadoutsTab.LayoutOrder = #data.CORES + 1
loadoutsTab.Activated:Connect(function() selected=-1 render() end)
configTab = button(tabs, "Config", UDim2.new(), UDim2.fromOffset(90, 32))
configTab.LayoutOrder = #data.CORES + 2
configTab.Activated:Connect(function() selected=-2 render() end)
settingsTab.LayoutOrder = #data.CORES + 3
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
    if busy or selected <= 0 then return end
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
    if #plan == 0 then status.Text = "Select a tree or path first." return end
    busy, cancelled = true, false
    badge.Text = "RUNNING"
    badge.TextColor3 = C.gold
    apply.Text, resetApply.Text = "RUNNING...", "RUNNING..."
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
                status.Text = "Request failed: " .. tostring(result)
                return false
            end
            -- The server contract is unavailable: report replies without assuming purchases.
            local refused = result == false or (type(result) == "table" and (result.success == false or result.ok == false))
            if refused then rejected = rejected + 1 end
            if action == "reset" and refused then
                status.Text = "Reset rejected: " .. tostring(detail or result)
                return false
            end
            task.wait(0.3)
            return true
        end
        local function execute()
            if withReset then
                status.Text = "Resetting..."
                if not invoke("reset") then return end
                task.wait(0.5)
            end
            for index, node in ipairs(plan) do
                if cancelled or not alive then break end
                status.Text = ("Sending %d/%d: %s"):format(index, #plan, node)
                if not invoke("buyTo", node) then return end
                sent = sent + 1
            end
            if alive then
                status.Text = ("%s Sent %d/%d requests; %d rejected. Check the tree or console.")
                    :format(cancelled and "Stopped." or "Finished.", sent, #plan, rejected)
            end
        end
        local ok, problem = pcall(execute)
        busy = false
        if alive then
            badge.Text = "READY"
            badge.TextColor3 = C.green
            apply.Text, resetApply.Text = "APPLY BUILD", "RESET + APPLY"
            if not ok then status.Text = "Error: " .. tostring(problem) end
        end
    end)
end
apply.Activated:Connect(function() run(false) end)
resetApply.Activated:Connect(function() run(true) end)
stop.Activated:Connect(function()
    if busy then
        cancelled = true
        status.Text = "Stopping after the pending request."
    end
end)
minimize.Activated:Connect(function() window.Visible = false restore.Visible = true end)
restore.Activated:Connect(function() window.Visible = true restore.Visible = false end)
close.Activated:Connect(function() window.Visible = false restore.Visible = true end)
gui.Destroying:Connect(function() remember() alive = false cancelled = true end)

local resizeHandle=button(window,"/",UDim2.new(1,-28,1,-25),UDim2.fromOffset(20,20))
resizeHandle.Name="ResizeHandle"
-- Drag the title bar or resize handle with mouse or touch.
local dragging, dragStart, startPosition, dragInput
local resizing, resizeStart, resizeWidth, resizeHeight, resizeInput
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
resizeHandle.InputBegan:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then
        resizing=true resizeStart=input.Position resizeWidth=geometry.width resizeHeight=geometry.height
        if input.UserInputType==Enum.UserInputType.Touch then resizeInput=input end
    end
end)
table.insert(connections, UIS.InputChanged:Connect(function(input)
    if resizing and (input.UserInputType==Enum.UserInputType.MouseMovement or input==resizeInput) then
        local delta=input.Position-resizeStart
        geometry.width=math.clamp(math.floor(resizeWidth+delta.X/scale.Scale),600,1200)
        geometry.height=math.clamp(math.floor(resizeHeight+delta.Y/scale.Scale),420,1000)
        resize()
        return
    end
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input == dragInput) then
        local delta = input.Position - dragStart
        local camera = workspace.CurrentCamera
        if not camera then return end
        local view = camera.ViewportSize
        local halfW, halfH = window.Size.X.Offset * scale.Scale / 2, window.Size.Y.Offset * scale.Scale / 2
        window.Position = UDim2.fromOffset(
            math.clamp(startPosition.X.Scale * view.X + startPosition.X.Offset + delta.X, halfW, view.X - halfW),
            math.clamp(startPosition.Y.Scale * view.Y + startPosition.Y.Offset + delta.Y, halfH, view.Y - halfH))
        geometry.x=math.clamp((window.Position.X.Offset-halfW)/math.max(1,view.X-2*halfW),0,1)
        geometry.y=math.clamp((window.Position.Y.Offset-halfH)/math.max(1,view.Y-2*halfH),0,1)
    end
end))
table.insert(connections, UIS.InputEnded:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input==resizeInput then
        resizing,resizeInput=false,nil
        remember()
    end
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input == dragInput then
        dragging, dragInput = false, nil
        remember()
    end
end))
resize = function()
    local camera = workspace.CurrentCamera
    if camera then
        local size = camera.ViewportSize
        local wasCompact = compact
        compact = size.X < 680
        local width = compact and math.min(geometry.width,math.max(260,size.X-16)) or geometry.width
        local height = compact and math.max(650,geometry.height) or geometry.height
        window.Size = UDim2.fromOffset(width, height)
        local fit=math.min((size.X-16)/width,(size.Y-16)/height)
        local zoom=geometry.zoom==0 and (UIS.TouchEnabled and .8 or 1) or geometry.zoom/100
        scale.Scale=math.max(.01,math.min(fit,math.min(1,fit)*zoom))
        local actualW,actualH=width*scale.Scale,height*scale.Scale
        window.Position=UDim2.fromOffset(actualW/2+(size.X-actualW)*geometry.x,actualH/2+(size.Y-actualH)*geometry.y)
        badge.Visible = not compact
        pane.Size = UDim2.new(1, -20, 0, height-(compact and 370 or 275))
        appearancePane.Size = pane.Size
        loadoutPane.Size=pane.Size configPane.Size=pane.Size
        resizeHandle.Visible=not compact
        summary.Position = UDim2.fromOffset(18, height-(compact and 260 or 165))
        summary.Size = UDim2.new(1, -36, 0, compact and 64 or 48)
        status.Position = UDim2.fromOffset(18, height-(compact and 190 or 113))
        status.Size = UDim2.new(1, -36, 0, compact and 64 or 42)
        if compact then
            apply.Position = UDim2.fromOffset(18, height-114)
            resetApply.Position = UDim2.new(0.5, 6, 0, height-114)
            stop.Position = UDim2.fromOffset(18, height-68)
            clear.Position = UDim2.new(0.5, 6, 0, height-68)
            for _, b in ipairs({apply, resetApply, stop, clear}) do b.Size = UDim2.new(0.5, -24, 0, 36) end
        else
            for index,b in ipairs({apply,resetApply,stop,clear}) do
                b.Position=UDim2.new((index-1)/4,18-(index-1)*6,0,height-59)
                b.Size=UDim2.new(.25,-18,0,36)
            end
        end
        manager.refreshGeometry()
        remember()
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
manager.initialize()
watchCamera()
applyAppearance()
