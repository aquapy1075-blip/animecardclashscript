if game.PlaceId ~= 114301290313191 then return end
-- anime duel script
-- Native Anime Duel interface with local themes and game-mode bindings.
-- Uses captured DraftAction calls. Auto starts only when enabled in an auto-loaded profile.
if not game:IsLoaded() then game.Loaded:Wait() end
local Players = game:GetService('Players')
local RS = game:GetService('ReplicatedStorage')
local UIS = game:GetService('UserInputService')
local Workspace = game:GetService('Workspace')
local HttpService = game:GetService('HttpService')
local GuiService = game:GetService('GuiService')
local TeleportService = game:GetService('TeleportService')
local player = Players.LocalPlayer
while not player do task.wait(.1);player=Players.LocalPlayer end
local playerGui = player:WaitForChild('PlayerGui')
local env = getgenv and getgenv() or _G
local previous = env.AnimeDuelScript
if type(previous) == 'table' and type(previous.destroy) == 'function' then
    if previous.worker or (previous.climb and previous.climb.worker) or (previous.story and previous.story.worker) or (previous.dungeon and previous.dungeon.worker) or (previous.hardcore and previous.hardcore.worker) or (previous.hunt and previous.hunt.worker) or (previous.rush and previous.rush.worker) or (previous.frenzy and previous.frenzy.worker) or (previous.ex and previous.ex.worker) or (previous.realm and previous.realm.busy) then
        previous.stop()
        local deadline=os.clock()+10
        while previous.worker or (previous.climb and previous.climb.worker) or (previous.story and previous.story.worker) or (previous.dungeon and previous.dungeon.worker) or (previous.hardcore and previous.hardcore.worker) or (previous.hunt and previous.hunt.worker) or (previous.rush and previous.rush.worker) or (previous.frenzy and previous.frenzy.worker) or (previous.ex and previous.ex.worker) or (previous.realm and previous.realm.busy) do
            if os.clock()>=deadline then
                previous.status='Old request is still pending; wait for it to finish before upgrading.'
                return
            end
            task.wait(.1)
        end
    end
    previous.destroy()
end
if type(env.CustomAutoDraft) == 'table' and env.CustomAutoDraft.running then
    env.CustomAutoDraft.stop()
    env.CustomAutoDraft.status='Old auto is stopping; run the UI script again when stopped.'
    return
end
local remotes = RS:WaitForChild('Remotes', 15)
assert(remotes, 'Remotes not found')
local action = remotes:WaitForChild('DraftAction', 15)
local event = remotes:WaitForChild('DraftEvent', 15)
assert(action and event, 'DraftAction/DraftEvent not found')
local exStages={'flame_captain','almighty','pride','dracula','crimson_knight','aizo','sun_user','ghost','bread_lover','lulu','ramen_father'}
local app = {build='studio-v20-guild-hunt',alive=true, enabled=false, worker=false, bosses={}, connections={}, snapshot=nil,
    version=0, resultVersion=0, wins=0, losses=0, clears=0,
    status='Ready — press START', recovery={}, stage=nil, runId=nil,
    config={exEnabled=false,exStage='flame_captain',exAutoEquip=true,exStopAtCap=true,boostFps=false,noRender=false,farm=3, bossFarm=4, delay=.8, timeout=180, theme='Midnight', transparency=15, autoExecuteOnHop=true,antiAfk=true,autoReconnect=true,autoFrenzy=false,frenzyMovement='Walk',frenzyTiming='After xx:10',autoRealm=false,realmPotion='Kimetsu',rushEnabled=false,rushBoons='Safe',huntEnabled=false,huntCashOut=10,hardcoreEnabled=false,hardcore_broly_hc=false,hardcore_beerus_hc=false,hardcore_wheel_hc=true,savedModeSelection=false,draftEnabled=false,climbEnabled=false,storyEnabled=false,dungeonEnabled=false,pauseForRift=true,sequenceBossDungeon=true,mode='draft', dungeonWalk=true,dungeonMovement='Auto',dungeonDifficulty='Normal',dungeonPath='Balanced',dungeonCashOut=20,dungeonTeam='blonde_commander_rainbow,blue_duo_gold,first_emperor_gold,rose_evil_roku_gold',dungeonReserves='barrier_pirate_rainbow,blue_roku_gold', storyDifficulty='Nightmare', storyInterval=1.5, windowScale=0,windowW=805,windowH=565,windowX=.5,windowY=.5, story_purple_forest=false, story_android_games=false, story_hollow_world=false, story_purple_town=false, story_toy_kingdom=true}}
app.climb={enabled=false,worker=false,status='Ready — press START CLIMB'}
app.dungeon={enabled=false,worker=false,status='Ready — press START DUNGEON',version=0,history={},historySeen={},historyOrder={}}
app.ex={enabled=false,worker=false,busy=false,status='Ready',wins=0,losses=0,stages={},firsts={}}
local function cleanExSelection(raw)
    local picked={}
    for id in tostring(raw):gmatch('[%w_]+')do picked[id]=true end
    local out={};for _,id in ipairs(exStages)do if picked[id]then out[#out+1]=id end end
    return table.concat(out,',')
end
function app.selectedExStages()
    local raw=app.config.exSelection
    if raw==nil then return table.find(exStages,app.config.exStage)and {app.config.exStage}or {}end
    local out={};for id in cleanExSelection(raw):gmatch('[%w_]+')do out[#out+1]=id end
    return out
end

app.story={enabled=false,worker=false,status='Ready — press START BOSS',requests=0,cooldowns={},nextAttemptAt=0}
local storyBosses={
    {key='purple_forest',id='purple_forest_boss',name='Water Master',secret=false},
    {key='android_games',id='android_games_boss',name='Perfect Android',secret=false},
    {key='hollow_world',id='hollow_world_boss',name='Moonquoira',secret=false},
    {key='purple_town',id='purple_town_boss',name='Killer Bomb',secret=false},
    {key='toy_kingdom',id='toy_kingdom_boss',name='String Man',secret=false},
    {key='toy_kingdom_secret',id='toy_kingdom_secret',name='Ruffy 4',secret=true},
    {key='clover_capital',id='clover_capital_boss',name='Body Devil',secret=false},
    {key='clover_capital_secret',id='clover_capital_secret',name='Time Sage King',secret=true},
    {key='hero_city',id='hero_city_boss',name='Galaxy Tyrant',secret=false},
    {key='hero_city_secret',id='hero_city_secret',name='One Hit Hero',secret=true},
}
-- Read the current game's boss flags; World 6 has five stages, not four.
local function currentStoryCatalog()
    local ok,catalog=pcall(function()
        local shared=RS:FindFirstChild('Shared')
        local module=shared and shared:FindFirstChild('StoryConfig',true)
        if not module then return nil end
        return require(module)
    end)
    if not ok or type(catalog)~='table' or type(catalog.Maps)~='table' then return end
    local list,seen={},{}
    local function add(stage,map)
        if type(stage)~='table' or (stage.Boss~=true and stage.Secret~=true)
            or type(stage.Id)~='string' or seen[stage.Id] then return end
        seen[stage.Id]=true
        table.insert(list,{key=stage.Id:gsub('_boss$',''),id=stage.Id,
            name=stage.Npc or stage.Id,secret=stage.Secret==true,map=map.Name or map.Id})
    end
    for _,map in ipairs(catalog.Maps) do
        if type(map)=='table' then
            for _,stage in ipairs(map.Stages or {}) do add(stage,map) end
            add(map.Secret,map)
        end
    end
    if #list>0 then storyBosses=list end
end
currentStoryCatalog()
for _,boss in ipairs(storyBosses) do
    if app.config['story_'..boss.key]==nil then app.config['story_'..boss.key]=false end
end
local storyDifficulties={'Easy','Medium','Hard','Nightmare'}
local workerContexts=setmetatable({}, {__mode='k'})
local function controller() return workerContexts[coroutine.running()] or app end
env.AnimeDuelScript = app
local render = function() end
local function redraw()
    local ok,err=pcall(render)
    if not ok then app.uiError=tostring(err) else app.uiError=nil end
end
local function track(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(app.connections, connection)
    return connection
end
app.afk={status='Ready — checks every 60s and on idle',lastInput=-math.huge,sent=0}
local function antiAfkPulse()
    if not app.alive or not app.config.antiAfk or os.clock()-app.afk.lastInput<60 then return end
    app.afk.lastInput=os.clock()
    local camera=Workspace.CurrentCamera
    local cameraFrame=camera and camera.CFrame
    local backend
    local ok=pcall(function()
        local virtual=game:GetService('VirtualUser')
        virtual:CaptureController()
        if type(virtual.Button2Down)=='function' and type(virtual.Button2Up)=='function' and cameraFrame then
            virtual:Button2Down(Vector2.new(0,0),cameraFrame)
            local release=function()virtual:Button2Up(Vector2.new(0,0),cameraFrame)end
            app.afk.release=release
            task.delay(.05,function()
                if app.afk.release==release then pcall(release);app.afk.release=nil end
            end)
            backend='VirtualUser press/release'
        else
            virtual:ClickButton2(Vector2.new(0,0),cameraFrame)
            backend='VirtualUser click'
        end
    end)
    if not ok then
        ok=pcall(function()
            local virtual=game:GetService('VirtualInputManager')
            virtual:SendMouseButtonEvent(0,0,1,true,game,0)
            local release=function()virtual:SendMouseButtonEvent(0,0,1,false,game,0)end
            app.afk.release=release
            task.delay(.05,function()
                if app.afk.release==release then pcall(release);app.afk.release=nil end
            end)
            backend='VirtualInputManager'
        end)
    end
    if ok then
        app.afk.sent=app.afk.sent+1
        app.afk.status='Input sent #'..app.afk.sent..' / '..backend
    else app.afk.status='Input unavailable — executor blocked both Anti-AFK methods' end
    redraw()
end
if player.Idled then track(player.Idled,antiAfkPulse) end
local function antiAfkTick()
    if not app.alive then return end
    antiAfkPulse()
    task.delay(60,antiAfkTick)
end
task.delay(60,antiAfkTick)
app.hop={queued=false,status='Ready'}
if player.OnTeleport then
    track(player.OnTeleport,function(state)
        if not app.alive or not app.config.autoExecuteOnHop then return end
        if state==Enum.TeleportState.Failed then app.hop.queued=false;app.hop.status='Teleport failed';redraw();return end
        if state~=Enum.TeleportState.Started and state~=Enum.TeleportState.InProgress then return end
        if app.hop.queued then return end
        local queue=queue_on_teleport or queueonteleport or (syn and syn.queue_on_teleport)
        if type(queue)~='function' then app.hop.status='Executor has no queue_on_teleport';redraw();return end
        local payload="if not game:IsLoaded() then game.Loaded:Wait() end; loadstring(game:HttpGet('https://raw.githubusercontent.com/aquapy1075-blip/animecardclashscript/main/anime_duel_script.lua?v='..os.time()))()"
        local ok=pcall(queue,payload)
        app.hop.queued=ok;app.hop.status=ok and 'Queued for next server' or 'Executor rejected teleport queue'
        redraw()
    end)
end
local function setStatus(message)
    local ctx=controller()
    message=tostring(message)
    if ctx.status==message then return end
    ctx.status=message
    if ctx==app.climb then app.climbStatus=ctx.status end
    redraw()
end
-- Named profiles use only executor-local JSON files.
local storage='AnimeDuelScript/'..tostring(player.UserId or 'Local')
local profileDir=storage..'/profiles'
local disk=type(readfile)=='function' and type(writefile)=='function'
app.profiles={current='Default',auto=nil,names={},status=disk and 'Storage ready' or 'File API unavailable'}
app.reconnect={attempts=0,lastTry=-math.huge,status='Monitoring',limit=3,interval=9}
local ranges={huntCashOut={5,1000,true},dungeonCashOut={5,20,true},windowScale={0,125,true},windowW={600,1200},windowH={420,1000},windowX={0,1},windowY={0,1},farm={1,20,true},bossFarm={1,20,true},delay={.5,5},timeout={30,600},transparency={0,65}}
local themesAllowed={Midnight=true,Emerald=true,Violet=true,Light=true,Ocean=true,Rose=true}
local function profileId(name)
    if type(name)~='string' then return nil end
    name=name:match('^%s*(.-)%s*$')
    return #name>=1 and #name<=32 and name:match('^[%w_%-]+$') and name or nil
end
local function storageStatus(message)
    app.profiles.status=message;redraw()
end
local function ensureDirs()
    if type(makefolder)~='function' then return end
    for _,path in ipairs({'AnimeDuelScript',storage,profileDir}) do pcall(makefolder,path) end
end
local function readJson(path)
    if not disk then return nil end
    local ok,data=pcall(function() return HttpService:JSONDecode(readfile(path)) end)
    return ok and type(data)=='table' and data or nil
end
local function writeJson(path,data)
    if not disk then return false end
    ensureDirs()
    return pcall(function() writefile(path,HttpService:JSONEncode(data)) end)
end
local function profilePath(name) return profileDir..'/'..name..'.json' end
local function addName(name)
    if not table.find(app.profiles.names,name) then table.insert(app.profiles.names,name);table.sort(app.profiles.names) end
end
local function configSnapshot()
    local out={}
    for key,value in pairs(app.config) do out[key]=value end
    out.savedModeSelection=true;out.autoStart=nil;out.autoReconnect=true
    out.draftEnabled=false;out.climbEnabled=false
    out.storyEnabled=app.story.enabled;out.dungeonEnabled=app.dungeon.enabled
    out.hardcoreEnabled=app.hardcore and app.hardcore.enabled or false
    out.rushEnabled=app.rush and app.rush.enabled or false
    out.exEnabled=app.ex.enabled
    out.huntEnabled=app.hunt and app.hunt.enabled or false
    return out
end
function app.saveProfile(name)
    name=profileId(name)
    if not name then storageStatus('Invalid profile name');return false end
    if not writeJson(profilePath(name),{version=1,config=configSnapshot()}) then
        storageStatus(disk and 'Save failed' or 'File API unavailable');return false
    end
    app.profiles.current=name;addName(name)
    local indexed=writeJson(storage..'/index.json',app.profiles.names)
    local automatic=writeJson(storage..'/autoload.json',{profile=name})
    if automatic then app.profiles.auto=name end
    storageStatus(indexed and automatic and ('Saved: '..name) or ('Saved '..name..'; profile index or Auto Load failed'))
    return true
end
function app.loadProfile(name)
    if app.worker or app.climb.worker or app.story.worker or app.dungeon.worker or (app.hardcore and app.hardcore.worker) or (app.hunt and app.hunt.worker) or (app.rush and app.rush.worker) or app.ex.worker then storageStatus('Stop active modes before loading a profile');return false end
    name=profileId(name)
    local data=name and readJson(profilePath(name))
    if not data or data.version~=1 or type(data.config)~='table' then
        storageStatus('Profile unavailable or invalid');return false
    end
    local incoming=data.config
    local divinityFloor=incoming.DivinityEndFloor
    app.config.DivinityEndFloor=type(divinityFloor)=='number' and divinityFloor%1==0
        and divinityFloor>=1 and divinityFloor<=100000 and divinityFloor or nil
    app.config.DivinityAutoEnd=app.config.DivinityEndFloor~=nil and incoming.DivinityAutoEnd==true
    app.config.DivinityRestartAfterEnd=incoming.DivinityRestartAfterEnd==true
    app.config.DivinityAutoStartIdle=incoming.DivinityAutoStartIdle==true
    app.divinityAutoEndUsed=false
    app.config.exSelection=type(incoming.exSelection)=='string'and cleanExSelection(incoming.exSelection)or nil
    if type(incoming.exStage)=='string'and incoming.exStage:match('^[%w_]+$')then app.config.exStage=incoming.exStage end
    if table.find({'Normal','Hard','Nightmare'},incoming.dungeonDifficulty) then app.config.dungeonDifficulty=incoming.dungeonDifficulty end
    if table.find({'Auto','Teleport','Walk'},incoming.dungeonMovement)then app.config.dungeonMovement=incoming.dungeonMovement
    elseif table.find({'Surface','Underground (11)'},incoming.dungeonMovement)then app.config.dungeonMovement='Auto' end
    if table.find({'Balanced','Loot','Safe'},incoming.dungeonPath) then app.config.dungeonPath=incoming.dungeonPath end
    for _,key in ipairs({'dungeonTeam','dungeonReserves'}) do if type(incoming[key])=='string' then app.config[key]=incoming[key] end end
    if table.find({'Random','Ice','Flame','Hunter','Kimetsu','TYBW','Dragon'},incoming.realmPotion) then app.config.realmPotion=incoming.realmPotion end
    if table.find({'Safe','Balanced','Most Marks'},incoming.rushBoons) then app.config.rushBoons=incoming.rushBoons end
    if table.find({'Each wave','After xx:10'},incoming.frenzyTiming) then app.config.frenzyTiming=incoming.frenzyTiming end
    if table.find({'Walk','Underground (11)'},incoming.frenzyMovement)then app.config.frenzyMovement=incoming.frenzyMovement end
    app.config.storyInterval=1.5 -- Migrate profiles saved with the old 5-second interval.
    for key,range in pairs(ranges) do
        local v=incoming[key]
        if type(v)=='number' and v==v and v>=range[1] and v<=range[2] and(key~='windowScale'or v==0 or v>=55)then
            app.config[key]=range[3] and math.floor(v) or v
        end
    end
    if incoming.mode=='draft' or incoming.mode=='climb' or incoming.mode=='story' or incoming.mode=='dungeon' or incoming.mode=='hardcore' or incoming.mode=='hunt' or incoming.mode=='rush' then app.config.mode=incoming.mode end
    if table.find(storyDifficulties,incoming.storyDifficulty) then app.config.storyDifficulty=incoming.storyDifficulty end
    for _,boss in ipairs(storyBosses) do
        local key='story_'..boss.key
        if type(incoming[key])=='boolean' then app.config[key]=incoming[key] end
    end
    if themesAllowed[incoming.theme] then app.config.theme=incoming.theme end
    for _,key in ipairs({'exAutoEquip','exStopAtCap','boostFps','noRender','autoFrenzy','dungeonWalk','autoRealm','antiAfk','autoExecuteOnHop','pauseForRift','sequenceBossDungeon','hardcore_broly_hc','hardcore_beerus_hc','hardcore_wheel_hc'}) do
        if type(incoming[key])=='boolean' then app.config[key]=incoming[key] end
    end
    local hasModes=false
    for _,mode in ipairs({'draft','climb','story','dungeon','hardcore','hunt','rush','ex'}) do
        local key=mode..'Enabled'
        app.config[key]=incoming[key]==true
        if type(incoming[key])=='boolean' then hasModes=true end
    end
    app.config.draftEnabled=false;app.config.climbEnabled=false;app.config.autoReconnect=true;app.config.autoStart=nil
    app.config.savedModeSelection=hasModes
    app.profiles.current=name;addName(name);storageStatus('Loaded: '..name)
    if app.applyPerformance then app.applyPerformance()end
    if app.restoreSavedModes then app.restoreSavedModes() end
    return true
end
function app.deleteProfile(name)
    name=profileId(name)
    if not name then storageStatus('Invalid profile name');return false end
    if name==app.profiles.auto then storageStatus('Clear Auto Load before deleting this profile');return false end
    if type(delfile)~='function' then storageStatus('Delete API unavailable');return false end
    local ok=pcall(delfile,profilePath(name))
    if not ok then storageStatus('Delete failed');return false end
    local index=table.find(app.profiles.names,name)
    if index then table.remove(app.profiles.names,index) end
    local indexed=writeJson(storage..'/index.json',app.profiles.names)
    if app.profiles.current==name then app.profiles.current='Default' end
    storageStatus(indexed and ('Deleted: '..name) or ('Deleted '..name..'; profile index failed'))
    return true
end
function app.setAutoProfile(name)
    name=profileId(name)
    if not name then storageStatus('Invalid profile name');return false end
    if not app.saveProfile(name) then return false end
    if not writeJson(storage..'/autoload.json',{profile=name}) then storageStatus('Cannot save Auto Load');return false end
    app.profiles.auto=name;storageStatus('Auto Load: '..name);return true
end
function app.clearAutoProfile()
    if not writeJson(storage..'/autoload.json',{}) then storageStatus('Cannot clear Auto Load');return false end
    app.profiles.auto=nil;storageStatus('Auto Load OFF');return true
end
local index=readJson(storage..'/index.json')
if index then for _,name in ipairs(index) do name=profileId(name);if name then addName(name) end end end
local auto=readJson(storage..'/autoload.json')
local autoName=auto and profileId(auto.profile)
local autoLoaded=false
if autoName then app.profiles.auto=autoName;autoLoaded=app.loadProfile(autoName) end

-- Origin-style connection monitoring. Never treats kicks/moderation as network loss.
local function connectionText()
    local message=''
    pcall(function() message=GuiService:GetErrorMessage() or '' end)
    pcall(function()
        local core=game:GetService('CoreGui')
        local prompts=core:FindFirstChild('RobloxPromptGui')
        local overlay=prompts and prompts:FindFirstChild('promptOverlay')
        local prompt=overlay and overlay:FindFirstChild('ErrorPrompt',true)
        if prompt and prompt.Visible then
            for _,obj in ipairs(prompt:GetDescendants()) do
                if (obj:IsA('TextLabel') or obj:IsA('TextButton')) and obj.Visible then message=message..' '..tostring(obj.Text) end
            end
        end
    end)
    return tostring(message):lower()
end
local function lostConnection(message)
    for _,word in ipairs({'banned','kicked','moderation','error code: 267','error code: 268'}) do
        if message:find(word,1,true) then return false end
    end
    for _,word in ipairs({'disconnected','lost connection','connection lost','connection error','timed out','error code: 277','error code: 279','error code: 266'}) do
        if message:find(word,1,true) then return true end
    end
    return false
end
function app.requestReconnect(force)
    if not app.alive or (not force and not app.config.autoReconnect) then return false end
    local st=app.reconnect
    if st.attempts>=st.limit then st.status='Attempt limit reached';redraw();return false end
    if os.clock()-st.lastTry<st.interval then return false end
    st.attempts=st.attempts+1;st.lastTry=os.clock()
    st.status='Rejoining '..st.attempts..'/'..st.limit
    -- Stop scheduling gameplay; a disconnected session cannot confirm new mutations.
    if app.rush then app.rush.enabled=false end
    if app.ex then app.ex.enabled=false end
    app.config.autoRealm=false
    app.enabled=false;app.climb.enabled=false;app.story.enabled=false;app.dungeon.enabled=false
    app.stopReason='Connection lost — auto reconnect requested'
    app.climb.stopReason=app.stopReason;app.story.stopReason=app.stopReason;app.dungeon.stopReason=app.stopReason
    local ok=pcall(function() TeleportService:Teleport(game.PlaceId,player) end)
    if not ok then st.status='Rejoin unavailable; waiting to retry' end
    redraw();return ok
end
function app.reconnectTick()
    if not app.alive then return end
    if app.config.autoReconnect then
        local message=connectionText()
        if lostConnection(message) then app.requestReconnect(false)
        elseif message=='' then
            app.reconnect.attempts=0;app.reconnect.status='Monitoring'
        else app.reconnect.status='No connection retry for this error' end
    end
    redraw()
end
local function monitorConnection()
    if not app.alive then return end
    app.reconnectTick()
    task.delay(2,monitorConnection)
end

local function accept(value)
    if type(value)=='table' and (type(value.run)=='table'
        or (value.stats~=nil and value.currency~=nil)) then
        app.snapshot=value; app.version=app.version+1
        redraw()
        return true
    end
    return false
end
track(event.OnClientEvent, function(kind, data)
    if kind=='State' then accept(data)
    elseif kind=='Result' and type(data)=='table' then
        app.result=data; app.resultVersion=app.resultVersion+1
        app.resultStateVersion=app.version
    end
end)
local function findRemote(name)
    local ok,value=pcall(function()return remotes:FindFirstChild(name)end)
    return ok and value or nil
end
-- Auto Realm never interprets missing data as an empty server.
app.realm={status='Off',pending=previous and previous.realm and previous.realm.pending or false,nextTry=previous and previous.realm and previous.realm.nextTry or 0}
do
    local potions={Random='realm_potion',Ice='realm_potion_ice',Flame='realm_potion_flame',Hunter='realm_potion_hunter',Kimetsu='realm_potion_kimetsu',TYBW='realm_potion_tybw',Dragon='realm_potion_dragon'}
    local function decode(value)
        if value==false or value=='' or value=='None' or value=='Normal' then return 'empty' end
        if type(value)=='string' and potions[value] and value~='Random' then return 'active',value end
        return nil
    end
    function app.realm.read(snapshot)
        local empty=false
        local function consider(value)
            local state,name=decode(value)
            if state=='empty' then empty=true end
            return state=='active' and name or nil
        end
        -- Only explicit empty markers authorize consumption; unknown/new schemas wait.
        for _,obj in ipairs({RS,Workspace}) do
            for _,key in ipairs({'Realm','CurrentRealm','ActiveRealm'}) do
                local ok,value=pcall(function()return obj:GetAttribute(key)end)
                if ok then local name=consider(value);if name then return 'active',name end end
            end
        end
        if type(snapshot)=='table' then
            for _,key in ipairs({'Realm','realm','CurrentRealm','ActiveRealm'}) do
                local name=consider(snapshot[key]);if name then return 'active',name end
            end
        end
        return empty and 'empty' or 'unknown'
    end
    function app.realm.tick()
        local r=app.realm
        if not app.config.autoRealm then r.status='Off';return end
        if not app.alive or r.busy or app.requestBusy or os.clock()<r.nextTry then return end
        local getter=findRemote('GetSnapshot')
        if not getter then r.status='Waiting for GetSnapshot';return end
        r.busy=true;app.requestBusy=true
        local ok,snapshot=pcall(function()return getter:InvokeServer()end)
        app.requestBusy=false
        if not app.alive then r.busy=false;return end
        if not ok then r.busy=false;r.status='Realm state unavailable';r.nextTry=os.clock()+10;return end
        local state,name=r.read(snapshot)
        if state=='active' then
            r.pending=false;r.status='Waiting — '..name..' Realm'
        elseif state=='unknown' then
            r.status='Waiting for explicit Realm state — no potion used'
        elseif r.pending then
            r.status='Waiting for server to confirm potion — no repeat'
        elseif not app.config.autoRealm then
            r.status='Off'
        else
            local id=potions[app.config.realmPotion]
            local remote=findRemote('UseItem')
            if not id or not remote then r.status='Potion / UseItem unavailable';r.busy=false;return end
            -- Check replicated state once more after the snapshot request yields.
            local latest=r.read(snapshot)
            if latest~='empty' or app.requestBusy then r.busy=false;return end
            r.pending=true;app.requestBusy=true
            local result=table.pack(pcall(function()return remote:InvokeServer(id,1)end))
            app.requestBusy=false
            if not result[1] then
                r.status='UseItem response lost — waiting for Realm; no repeat'
            elseif result[2]==false or (type(result[2])=='table' and result[2].ok==false) then
                local reason=type(result[2])=='table' and (result[2].reason or result[2].message) or result[3]
                r.pending=false;r.nextTry=os.clock()+60;r.status='Potion rejected: '..tostring(reason or 'unknown')
            else
                r.status='Potion sent — waiting for Realm'
            end
        end
        r.busy=false
        redraw()
    end
    function app.realm.monitor()
        if not app.alive then return end
        app.realm.tick()
        if app.alive then task.delay(3,app.realm.monitor)end
    end
end
-- Boost hides world rendering locally; interaction and collision data stay intact.
app.graphics={status='Off',generation=0,queue={},kinds={},queued={},original=setmetatable({}, {__mode='k'}),head=1,tail=0,boostApplied=false,noRenderApplied=false}
do
    local g=app.graphics
    local function set(obj,key,value)
        pcall(function()
            local before=obj[key]
            if before==value then return end
            obj[key]=value
            local entry=g.original[obj]
            if not entry then entry={keys={},values={}};g.original[obj]=entry end
            if not entry.keys[key]then entry.keys[key]=true;entry.values[key]=before end
        end)
    end
    local visualKinds={Decal=2,Texture=2,ParticleEmitter=3,Trail=3,Beam=3,Fire=3,Smoke=3,Sparkles=3,
        BloomEffect=3,BlurEffect=3,ColorCorrectionEffect=3,DepthOfFieldEffect=3,SunRaysEffect=3,
        ColorGradingEffect=3,PointLight=3,SpotLight=3,SurfaceLight=3,Highlight=3,BillboardGui=3,SurfaceGui=3,Clouds=3,
        Atmosphere=4,Terrain=5}
    local function classify(obj)
        if obj:IsA('BasePart')then return 1 end
        if type(obj.ClassName)=='string'then return visualKinds[obj.ClassName]end
        if obj:IsA('Decal')or obj:IsA('Texture')then return 2 end
        if obj:IsA('ParticleEmitter')or obj:IsA('Trail')or obj:IsA('Beam')or obj:IsA('Fire')or obj:IsA('Smoke')or obj:IsA('Sparkles')
            or obj:IsA('PostEffect')or obj:IsA('Light')or obj:IsA('Highlight')or obj:IsA('BillboardGui')or obj:IsA('SurfaceGui')then return 3 end
        if obj:IsA('Atmosphere')then return 4 end
        if obj:IsA('Terrain')then return 5 end
    end
    local function characterPart(obj)
        local node=obj
        while node and node~=Workspace do
            if node==player.Character then return true end
            if node:IsA('Model')and node:FindFirstChildOfClass('Humanoid')then return true end
            node=node.Parent
        end
        return false
    end
    local function optimize(obj,kind)
        if not obj.Parent or characterPart(obj)then return end
        if kind==1 then
            set(obj,'LocalTransparencyModifier',1)
            set(obj,'CastShadow',false);set(obj,'Material',Enum.Material.SmoothPlastic);set(obj,'Reflectance',0)
        elseif kind==2 then set(obj,'Transparency',1)
        elseif kind==3 then set(obj,'Enabled',false)
        elseif kind==4 then set(obj,'Density',0);set(obj,'Haze',0)
        elseif kind==5 then
            set(obj,'WaterWaveSize',0);set(obj,'WaterWaveSpeed',0);set(obj,'WaterReflectance',0);set(obj,'WaterTransparency',1)
            set(obj,'Decoration',false)
        end
    end
    local function boostStatus()
        g.status=g.scanning and 'Applying graphics boost'or(g.boostApplied and(g.noRenderApplied and 'Boost FPS + No Render 3D enabled'or'Boost FPS enabled')or(g.noRenderApplied and 'No Render 3D enabled'or'Off'))
    end
    local function enqueue(obj)
        if not app.alive or not app.config.boostFps or g.queued[obj]then return end
        local kind=classify(obj)
        if not kind then return end
        g.tail=g.tail+1;g.queue[g.tail]=obj;g.kinds[g.tail]=kind;g.queued[obj]=g.tail
        if g.worker then return end
        g.worker=true;local token=g.generation
        task.spawn(function()
            task.wait() -- Wait for this frame's streamed additions before editing instances.
            while app.alive and app.config.boostFps and token==g.generation and g.head<=g.tail do
                local deadline=os.clock()+.003
                local count,visited=0,0
                repeat
                    local index=g.head;g.head=index+1
                    local part,kind=g.queue[index],g.kinds[index]
                    g.queue[index]=nil;g.kinds[index]=nil
                    if part then g.queued[part]=nil;pcall(optimize,part,kind);count=count+1 end
                    visited=visited+1
                until g.head>g.tail or count>=64 or visited>=256 or os.clock()>=deadline
                if g.head<=g.tail then task.wait()end
            end
            if token==g.generation then
                g.queue={};g.kinds={};g.queued={};g.head=1;g.tail=0;g.worker=false
                boostStatus();redraw()
            end
        end)
    end
    function app.applyPerformance()
        if not app.alive then return end
        if app.config.boostFps and not g.boostApplied then
            g.boostApplied=true;g.generation=g.generation+1;g.status='Applying graphics boost';g.scanning=true
            local token=g.generation
            task.spawn(function()
                if not app.alive or not app.config.boostFps or token~=g.generation then return end
                local ok,lighting=pcall(function()return game:GetService('Lighting')end)
                if ok then
                    set(lighting,'GlobalShadows',false);set(lighting,'EnvironmentDiffuseScale',0);set(lighting,'EnvironmentSpecularScale',0);set(lighting,'FogEnd',9e9)
                end
                pcall(function()
                    local settings=UserSettings():GetService('UserGameSettings')
                    set(settings,'SavedQualityLevel',Enum.SavedQualitySetting.QualityLevel1)
                end)
                for _,container in ipairs(ok and {lighting,Workspace}or {Workspace})do
                    if not app.alive or not app.config.boostFps or token~=g.generation then return end
                    local valid,list=pcall(function()return container:GetDescendants()end)
                    if valid then
                        for index,obj in ipairs(list)do
                            if not app.alive or not app.config.boostFps or token~=g.generation then return end
                            enqueue(obj);list[index]=nil
                            if index%256==0 then task.wait()end
                        end
                    end
                end
                if token==g.generation then g.scanning=false;boostStatus();redraw()end
            end)
        elseif not app.config.boostFps and g.boostApplied then
            g.generation=g.generation+1;g.queue={};g.kinds={};g.queued={};g.head=1;g.tail=0;g.worker=false;g.scanning=false;g.boostApplied=false
            for obj,entry in pairs(g.original)do for key in pairs(entry.keys)do pcall(function()obj[key]=entry.values[key]end)end end
            g.original=setmetatable({}, {__mode='k'});g.status='Off'
        end
        if app.config.noRender~=g.noRenderApplied then
            local ok=pcall(function()game:GetService('RunService'):Set3dRenderingEnabled(not app.config.noRender)end)
            if ok then g.noRenderApplied=app.config.noRender;boostStatus()
            else app.config.noRender=g.noRenderApplied;g.status='No Render unavailable in this executor'end
        end
        if g.noRenderApplied and g.status=='Off'then g.status='No Render 3D enabled'end
        redraw()
    end
    if Workspace.DescendantAdded then track(Workspace.DescendantAdded,enqueue)end
    local function forget(obj)
        g.original[obj]=nil
        local index=g.queued[obj]
        if index then g.queue[index]=nil;g.kinds[index]=nil;g.queued[obj]=nil end
    end
    if Workspace.DescendantRemoving then track(Workspace.DescendantRemoving,forget)end
    local ok,lighting=pcall(function()return game:GetService('Lighting')end)
    if ok and lighting.DescendantAdded then track(lighting.DescendantAdded,enqueue)end
    if ok and lighting.DescendantRemoving then track(lighting.DescendantRemoving,forget)end
end

app.serverHop={busy=false,status='Ready — low-player servers; check your ping after joining',recent={}}
do
    local h=app.serverHop
    local history=readJson(storage..'/servers.json')
    if type(history)=='table'and history.place==game.PlaceId and type(history.ids)=='table'then
        for _,id in ipairs(history.ids)do
            if type(id)=='string'and #id>0 and #id<=128 and not table.find(h.recent,id)then
                h.recent[#h.recent+1]=id;if #h.recent>=20 then break end
            end
        end
    end
    local function remember(id)
        if type(id)~='string'or id==''then return end
        local index=table.find(h.recent,id);if index then table.remove(h.recent,index)end
        table.insert(h.recent,1,id)
        while #h.recent>20 do table.remove(h.recent)end
    end
    remember(game.JobId)
    local function bodyFor(url)
        local client=request
        if type(client)~='function'then client=http_request end
        if type(client)~='function'and type(syn)=='table'then client=syn.request end
        if type(client)~='function'and type(http)=='table'then client=http.request end
        if type(client)~='function'then return game:HttpGet(url)end
        local response=client({Url=url,Method='GET'})
        if type(response)~='table'or tonumber(response.StatusCode)~=200 then
            error('Server list request failed (HTTP '..tostring(type(response)=='table'and response.StatusCode or '?')..')',0)
        end
        return response.Body
    end
    local function search(preferPing)
        if not app.alive or h.busy then return false end
        h.busy=true;h.requestId=(h.requestId or 0)+1
        local token=h.requestId
        h.status=preferPing and 'Searching low-player servers; server ping is an estimate'or'Searching public servers';redraw()
        task.spawn(function()
            local ok,reason=pcall(function()
                local cursor;local cursors={};local ids={};local pool={};local fresh=0
                for page=1,3 do
                    if not app.alive then return end
                    local url='https://games.roblox.com/v1/games/'..tostring(game.PlaceId)..'/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100'
                    if cursor then url=url..'&cursor='..HttpService:UrlEncode(cursor)end
                    local data=HttpService:JSONDecode(bodyFor(url))
                    if type(data)~='table'or type(data.data)~='table'then error('Invalid server list response',0)end
                    for _,server in ipairs(data.data)do
                        if type(server)=='table'then
                            local id=server.id;local playing=tonumber(server.playing);local capacity=tonumber(server.maxPlayers)
                            if type(id)=='string'and #id>0 and #id<=128 and id~=game.JobId and not ids[id]
                                and playing and playing==playing and playing>=0 and playing%1==0
                                and capacity and capacity<math.huge and capacity%1==0 and playing<capacity then
                                ids[id]=true
                                local ping=tonumber(server.ping)
                                if not ping or ping~=ping or ping<=0 or ping>=60000 then ping=nil end
                                local recent=table.find(h.recent,id)
                                pool[#pool+1]={id=id,playing=playing,ping=ping,recent=recent}
                                if not recent then fresh=fresh+1 end
                            end
                        end
                    end
                    if (not preferPing and #pool>0)or(preferPing and fresh>=20)then break end
                    cursor=data.nextPageCursor
                    if type(cursor)~='string'or cursor==''or cursors[cursor]then break end
                    cursors[cursor]=true
                end
                if #pool==0 then error('No other available public server found',0)end
                local best
                if preferPing then
                    local minimum=math.huge;local oldest=0
                    if fresh==0 then for _,candidate in ipairs(pool)do oldest=math.max(oldest,candidate.recent or 0)end end
                    for _,candidate in ipairs(pool)do
                        if (fresh>0 and not candidate.recent)or(fresh==0 and candidate.recent==oldest)then minimum=math.min(minimum,candidate.playing)end
                    end
                    for _,candidate in ipairs(pool)do
                        if candidate.playing<=minimum+3 and((fresh>0 and not candidate.recent)or(fresh==0 and candidate.recent==oldest))then
                            if not best or(candidate.ping and(not best.ping or candidate.ping<best.ping))
                                or(candidate.ping==best.ping and candidate.playing<best.playing)then best=candidate end
                        end
                    end
                else
                    for _,candidate in ipairs(pool)do if not best or candidate.playing<best.playing then best=candidate end end
                end
                if not best or not app.alive then return end
                h.status='Joining server with '..best.playing..' player(s)'
                if preferPing then h.status=h.status..(best.ping and(' / server ping ~'..math.floor(best.ping)..' ms; compare after joining')or' / ping unavailable; compare after joining')end
                h.pending=best.id;redraw()
                remember(game.JobId);remember(best.id)
                writeJson(storage..'/servers.json',{place=game.PlaceId,ids=h.recent})
                if not app.alive then return end
                TeleportService:TeleportToPlaceInstance(game.PlaceId,best.id,player)
                task.delay(20,function()
                    if app.alive and h.requestId==token and h.pending==best.id then
                        h.busy=false;h.pending=nil;h.status='Teleport requested — retry if still here';redraw()
                    end
                end)
            end)
            if not ok then h.busy=false;h.pending=nil;h.status=tostring(reason);redraw()
            elseif not app.alive then h.busy=false;h.pending=nil end
        end)
        return true
    end
    function app.joinLowPlayerServer()return search(false)end
    function app.hopServer()return search(true)end
    if TeleportService.TeleportInitFailed then track(TeleportService.TeleportInitFailed,function(who,_,message)
        if who==player and h.pending then h.busy=false;h.pending=nil;h.status='Server hop failed: '..tostring(message);redraw()end
    end)end
end

app.runHistoryLimit=5
function app.rememberRunId(seen,order,id)
    if seen[id] then return end
    local previous=table.find(order,id)
    if previous then table.remove(order,previous) end
    seen[id]=true
    order[#order+1]=id
    if #order>app.runHistoryLimit then
        seen[table.remove(order,1)]=nil
    end
end

app.rush={enabled=false,worker=false,status='Ready',version=0,busy=false,ended={},endedOrder={},history={},historySeen={}}
local function acceptRushState(value,explicit)
    if type(value)~='table' then return false end
    local raw=value.BossRush or value.bossRush
    local view
    if type(raw)=='table' then
        if type(raw.marks)=='number' and (type(raw.best)=='number' or type(raw.run)=='table' or type(raw.clears)=='number')then
            view=raw
        else
        local run=raw.Run
        local r
        if type(run)=='table' and type(run.Id)=='number' and type(run.Step)=='number' then
            r={id=run.Id,step=run.Step,phase=run.Phase,boons=run.Boons or {},offer=run.Offer,
                fighting=type(run.Fight)=='table',away=type(run.Away)=='table',earned=run.Earned}
        elseif run~=nil and run~=false then return false end
        view={run=r,marks=value.Currencies and value.Currencies.bounty}
        end
    elseif (explicit and (type(value.marks)=='number'or type(value.run)=='table'or value.run==false or type(value.auto)=='boolean')) or (type(value.marks)=='number' and (type(value.best)=='number' or type(value.runs)=='number' or type(value.clears)=='number' or (type(value.run)=='table' and type(value.run.step)=='number'))) then
        view=value
    else return false end
    local run=view.run
    if run==false then view={marks=view.marks,auto=view.auto,autoRunning=view.autoRunning};run=nil end
    if run and (type(run)~='table' or type(run.id)~='number' or type(run.step)~='number' or type(run.phase)~='string') then return false end
    local h=app.rush
    if h.requireExisting and not explicit then return false end
    if run and h.ended[run.id]and not h.requireExisting then return false end
    if not run and h.requireExisting then return false end
    if not run and not explicit and h.view and h.view.run then return false end
    if run then
        if h.requireExisting then h.ended[run.id]=nil end
        h.requireExisting=false;h.stateSynced=true
    elseif explicit then h.stateSynced=true end
    if not run and h.view and h.view.run then app.rememberRunId(h.ended,h.endedOrder,h.view.run.id) end
    if type(view.auto)=='boolean' then h.nativeAuto=view.auto end
    if type(view.autoRunning)=='boolean' then h.nativeAutoRunning=view.autoRunning end
    h.lastStateAt=os.clock()
    h.view=view;h.version=h.version+1;h.busy=run and (run.fighting==true or run.away==true) or false
    redraw();return true
end
local function acceptRushResult(value)
    if type(value)~='table' then return false end
    local summary=value.summary
    local h=app.rush;local run=h.view and h.view.run
    if type(summary)~='table' or type(summary.id)~='number' or type(summary.cleared)~='boolean' then return false end
    local current=run and summary.id==run.id
    -- State can announce the end before Result arrives. Never erase a newer run.
    if not current and not h.ended[summary.id] then return false end
    local seconds=tonumber(summary.seconds)
    if not seconds or seconds~=seconds or seconds<0 or seconds==math.huge then seconds=nil end
    local prior=h.historySeen[summary.id]
    if not prior then
        prior={id=summary.id,cleared=summary.cleared,seconds=seconds,wave=summary.wave,earned=summary.earned}
        h.historySeen[summary.id]=prior;table.insert(h.history,1,prior)
        if #h.history>app.runHistoryLimit then
            local oldest=table.remove(h.history)
            h.historySeen[oldest.id]=nil
        end
    elseif prior.seconds==nil and seconds then prior.seconds=seconds end
    app.rememberRunId(h.ended,h.endedOrder,summary.id)
    if not h.last or summary.id>=h.last.id then h.last=summary end
    if current then h.view={marks=h.view.marks};h.busy=false;h.version=h.version+1 end
    redraw();return true
end
local rushEvent=findRemote('BossRushEvent')
if rushEvent and rushEvent.OnClientEvent then track(rushEvent.OnClientEvent,function(kind,data)
    if kind=='State' then acceptRushState(data,true)
    elseif kind=='Result' then acceptRushResult(data) end
end)end
app.hunt={enabled=false,worker=false,status='Ready — uses your in-game HUNT TEAM',version=0,busy=false,ended={},endedOrder={}}
local function acceptHuntState(data,explicit)
    if type(data)~='table'then return false end
    local state=data.GuildHunt or (explicit and (data.state or data.view)) or data
    if type(state)~='table'then return false end
    if not explicit and not data.GuildHunt then return false end
    local raw=state.Run or state.run
    if raw==false then raw=nil end
    if raw~=nil and type(raw)~='table'then return false end
    local run
    if raw then
        local id,wave,phase=raw.Id or raw.id,raw.Wave or raw.wave,raw.Phase or raw.phase
        if id==nil or type(wave)~='number' or type(phase)~='string'then return false end
        if app.hunt.ended[id] then return false end
        run={id=id,wave=wave,phase=phase,size=raw.Size or raw.size,
            cleared=raw.Cleared or raw.cleared or (phase=='decide' and math.max(0,wave-1)or 0),team=raw.Team or raw.team or {},hp=raw.Hp or raw.hp or {},
            fighting=type(raw.Fight)=='table' or raw.fighting==true,away=type(raw.Away)=='table' or raw.away==true}
    elseif not data.GuildHunt and explicit~='event' and state.Stats==nil and state.Week==nil and state.stats==nil and state.week==nil then return false end
    if not run then
        local prior=app.hunt.view and app.hunt.view.run
        if prior then app.rememberRunId(app.hunt.ended,app.hunt.endedOrder,prior.id) end
    end
    app.hunt.view={run=run};app.hunt.version=app.hunt.version+1
    app.hunt.busy=run and run.fighting or false
    redraw();return true
end
local function acceptHuntResult(data)
    if type(data)~='table'then return false end
    if type(data.result)=='table'then data=data.result end
    if data.runId==nil or type(data.how)~='string' or type(data.waves)~='number'then return false end
    local h=app.hunt;local current=h.view and h.view.run
    if not current or current.id~=data.runId then return false end
    app.rememberRunId(h.ended,h.endedOrder,data.runId);h.lastRun=data.runId;h.view={run=nil};h.busy=false;h.version=h.version+1
    redraw();return true
end
local huntEvent=findRemote('GuildHuntEvent')
if huntEvent then track(huntEvent.OnClientEvent,function(kind,data)
    if not acceptHuntResult(data) and kind=='State'then acceptHuntState(data,'event')end
end)end

local hardcoreIds={'broly_hc','beerus_hc','wheel_hc'}
app.hardcore={enabled=false,worker=false,status='Ready',hits={},kills={},progress={},completed=readJson(storage..'/hardcore_cycles.json') or {},nextTry={},retrySlots={},waits={},ready=false,busy=false}
local function loadHardcoreConfig()
    local shared=RS:FindFirstChild('Shared')
    local module=shared and shared:FindFirstChild('RaidConfig',true)
    if not module then error('RaidConfig unavailable; Hardcore paused.',0)end
    local cfg=require(module)
    if type(cfg)~='table' or type(cfg.RAIDS)~='table'then error('RaidConfig invalid.',0)end
    return cfg
end
local raidEvent=findRemote('RaidEvent')
if raidEvent then track(raidEvent.OnClientEvent,function(kind,data)
    if type(data)~='table' or not table.find(hardcoreIds,data.raid)then return end
    local h=app.hardcore
    if kind=='Hit' and type(data.dealt)=='number'then
        h.hits[data.raid]=(h.hits[data.raid] or 0)+1
        if h.inFlightRaid==data.raid and h.inFlightSlot then
            local progress=h.progress[data.raid]
            if not progress or progress.slot~=h.inFlightSlot then progress={slot=h.inFlightSlot,dealt=0};h.progress[data.raid]=progress end
            progress.dealt=progress.dealt+math.max(0,data.dealt)
            h.inFlightRaid=nil;h.inFlightSlot=nil
        end
    elseif kind=='Killed' and type(data.slot)=='number'then
        h.kills[data.raid]=data.slot
    end
end)end

app.priority={status='Ready',battles={},closed={},closedOrder={},riftRecord=nil,lease=nil,lastPoll=-math.huge}
local riftConfig
local function loadRiftConfig()
    if riftConfig then return riftConfig end
    local ok,value=pcall(function()
        local shared=RS:FindFirstChild('Shared')
        local module=shared and shared:FindFirstChild('RiftConfig',true)
        return module and require(module)
    end)
    if ok and type(value)=='table' and type(value.Status)=='function' then riftConfig=value end
    return riftConfig
end
local function acceptPrioritySnapshot(snapshot)
    if app.frenzy and app.frenzy.acceptSnapshot then app.frenzy.acceptSnapshot(snapshot,false)end
    if app.ex.acceptState then app.ex.acceptState(snapshot)end
    acceptRushState(snapshot,false)
    acceptHuntState(snapshot,false)
    if type(snapshot)~='table' then return end
    if type(snapshot.Rifts)=='table' then
        local record=snapshot.Rifts.Visit
        local p=app.priority
        p.riftRecord=record
        if type(record)=='table' then
            local beaten={}
            for id,won in pairs(type(record.Beaten)=='table' and record.Beaten or {}) do if won==true then beaten[#beaten+1]=tostring(id) end end
            table.sort(beaten)
            local signature=tostring(record.Cycle)..'/'..tostring(record.Shift or 0)..'/'..tostring(record.Clear)..'/'..table.concat(beaten,',')
            if p.riftSignature~=signature then p.riftSignature=signature;p.riftProgressAt=os.clock() end
        end
    end
end
local function closePriorityBattle(id)
    if not id then return end
    local p=app.priority
    local changed=p.battles[id]~=nil or(p.lease and p.lease.id==id)
    p.battles[id]=nil
    if not p.closed[id] then
        p.closed[id]=true;p.closedOrder[#p.closedOrder+1]=id
        if #p.closedOrder>128 then p.closed[table.remove(p.closedOrder,1)]=nil end
    end
    if p.lease and p.lease.id==id then p.lease=nil end
    return changed==true
end
local battleState=findRemote('BattleState')
local battleEvent=findRemote('BattleEvent')
app.priority.canSequence=battleState~=nil and battleEvent~=nil
if battleState and battleState.OnClientEvent then track(battleState.OnClientEvent,function(data)
    if type(data)~='table' then return end
    local p=app.priority;local lane=tonumber(data.lane) or 1
    local changed=false
    local id=type(data.battleId)=='string' and data.battleId or nil
    if data.active==false then
        if id then changed=closePriorityBattle(id)
        else
            local ids={};for key,b in pairs(p.battles) do if b.lane==lane then ids[#ids+1]=key end end
            for _,key in ipairs(ids) do changed=closePriorityBattle(key)or changed end
        end
    elseif data.active==true and id and not p.closed[id] then
        local ids={};for key,b in pairs(p.battles) do if b.lane==lane and key~=id then ids[#ids+1]=key end end
        for _,key in ipairs(ids) do changed=closePriorityBattle(key)or changed end
        local prior=p.battles[id]
        local isRift=data.mode=='rift' or data.source=='rift' or data.rift==true or type(data.rift)=='table' or (prior and prior.rift)
        p.observedCapacity=math.max(p.observedCapacity or 1,math.min(lane,3))
        local mode=data.mode or data.source or(prior and prior.mode)
        if not prior or prior.lane~=lane or prior.rift~=(isRift==true)or prior.mode~=mode then
            p.battles[id]={lane=lane,rift=isRift==true,mode=mode};changed=true
        end
        if isRift then p.riftProgressAt=os.clock() end
    end
    if changed then redraw()end
end) end
if battleEvent and battleEvent.OnClientEvent then track(battleEvent.OnClientEvent,function(data)
    if type(data)=='table' and data.type=='BattleEnd' then
        local id=type(data.battleId)=='string' and data.battleId or nil
        if id and closePriorityBattle(id)then redraw()end
    end
end) end
local function riftPriority()
    if not app.config.pauseForRift then return nil end
    local p=app.priority
    for _,battle in pairs(p.battles) do
        if battle.rift then return 'Paused — native Rift battle is active' end
    end
    local cfg=loadRiftConfig()
    if not cfg then return nil end
    local ok,status=pcall(function()return cfg.Status(Workspace:GetServerTimeNow())end)
    if not ok or type(status)~='table' then return nil end
    if not status.open then p.riftWindow=nil;p.riftWasOpen=false;return nil end
    local window=tostring(status.cycle)..'/'..tostring(status.startedAt)
    if p.riftWindow~=window then
        -- A schedule is only an opportunity to join, never proof of an active Rift.
        p.riftWindow=window
        p.riftEntryUntil=(status.joinable==true or p.riftWasOpen==false) and (os.clock()+12) or os.clock()
    end
    p.riftWasOpen=true
    if os.clock()-p.lastPoll>=5 and not app.requestBusy and app.refreshDungeonCollection then
        p.lastPoll=os.clock();app.refreshDungeonCollection()
    end
    local record=p.riftRecord
    local joined=false
    if type(record)=='table' then
        local valid,value=pcall(function()return cfg.Joined(record,status.cycle)end)
        joined=valid and value==true
    end
    if joined and record.Clear==true then return nil end
    if joined and p.riftProgressAt and os.clock()-p.riftProgressAt<30 then
        return 'Paused — waiting for native Rift progress (idle limit 30s)'
    end
    if os.clock()<(p.riftEntryUntil or 0) then
        return 'Giving native Auto Rift time to join — '..math.ceil(p.riftEntryUntil-os.clock())..'s'
    end
    -- No join or fresh progress: release the autos even if the scheduled window remains open.
    return nil
end

local function readyStoryBoss()
    if not app.story.enabled or os.clock()<app.story.nextAttemptAt then return false end
    for _,boss in ipairs(storyBosses) do
        local difficulty=boss.secret and 'Secret' or app.config.storyDifficulty
        if app.config['story_'..boss.key] and (app.story.cooldowns[boss.id..':'..difficulty] or 0)<=os.clock() then return true end
    end
    return false
end
app.burrow={enabled=false,status='Off',generation=0}
app.frenzy={active=false,status='Off',count=0,nextTry=0,opened=setmetatable({},{__mode='k'})}
function app.battleSlots()
    local function attr(key)local ok,v=pcall(function()return player:GetAttribute(key)end);return ok and v or nil end
    local passes=tostring(attr('Passes')or'')
    local extra=attr('MultiBattle')==true or (','..passes..','):find(',pass_multi_battle,',1,true)~=nil
    local third=attr('MultiBattle3')==true or attr('BattleSeal')==true
    local p=app.priority
    local capacity=math.min(3,math.max(1+(extra and 1 or 0)+(third and 1 or 0),p.observedCapacity or 1))
    local lanes,modes={},{};local unknown=0
    for _,b in pairs(p.battles)do lanes[b.lane or 1]=true;if b.mode then modes[b.mode]=true else unknown=unknown+1 end end
    local used=0;for _ in pairs(lanes)do used=used+1 end
    local dr=app.dungeon.view and app.dungeon.view.run
    for _,pair in ipairs({{'bossrush',app.rush.busy},{'dungeon',dr and dr.fighting},{'guildhunt',app.hunt.busy},{'ex',app.ex.busy}})do
        if pair[2] and not modes[pair[1]]then
            if unknown>0 then unknown=unknown-1 else used=used+1 end
        end
    end
    if p.lease and not (p.lease.id and p.battles[p.lease.id])then used=used+1 end
    return capacity,math.min(used,3),math.max(0,capacity-used)
end
local function priorityReason()
    local rift=riftPriority()
    if rift then app.priority.status=rift;return rift end
    if app.bosses.world or app.bosses.raid then return 'Paused — waiting for World/Raid boss death' end
    local ctx=controller();local p=app.priority
    local capacity,_,free=app.battleSlots();local spare=free>0
    if ctx==app.ex and not app.ex.busy and not spare then return 'EX waiting for a free battle slot'end
    if ctx~=app.ex and app.ex.busy and not spare then return 'Paused — EX battle uses the current slot'end
    if app.burrow.enabled and ctx==app.dungeon then return 'Paused — underground visibility test' end
    if app.frenzy.active and ctx==app.dungeon then return 'Paused — walking to Treasure Frenzy chests' end
    if not spare and ctx~=app.rush and app.rush.enabled and (app.rush.busy or app.rush.inFlight) then return 'Paused — Boss Rush battle in progress' end
    if ctx==app.rush then
        local dr=app.dungeon.view and app.dungeon.view.run
        if not spare and (p.lease or next(p.battles) or (dr and dr.fighting)) then return 'Boss Rush waiting for the current battle' end
    end
    if not spare and ctx~=app.hunt and app.hunt.enabled and app.hunt.busy then return 'Paused — Guild Hunt battle in progress'end
    if ctx==app.hardcore then
        local dr=app.dungeon.view and app.dungeon.view.run
        if not spare and (next(p.battles) or p.lease or (dr and dr.fighting))then return 'Hardcore waiting for the current battle to finish'end
    elseif (not spare or capacity==1) and app.hardcore.enabled and (app.hardcore.ready or app.hardcore.busy)then
        return 'Paused — hourly Hardcore Raid has priority'
    end
    if not spare and ctx==app.hunt and (p.lease or (not app.hunt.busy and next(p.battles)))then return 'Guild Hunt waiting for the current battle'end
    if app.config.sequenceBossDungeon and p.canSequence then
        local run=app.dungeon.view and app.dungeon.view.run
        local fighting=run and (run.fighting or (app.dungeon.view and app.dungeon.view.battle))
        if not spare and ctx==app.story and (fighting or p.lease or next(p.battles)) then
            p.status='Waiting for the current battle to finish before Story Boss';return p.status
        end
        if ctx==app.dungeon then
            if not spare and (p.lease or (not fighting and next(p.battles))) then
                p.status='Dungeon paused — waiting for Story/other battle to finish';return p.status
            end
            if capacity==1 and not fighting and readyStoryBoss() then p.status='Dungeon yielding to a ready Story Boss';return p.status end
        end
    end
    p.status='Ready — Rift first, then ready Boss, then Dungeon'
    return nil
end

-- Collection data is read from the game's snapshot; Dungeon run cards are never treated as ownership.
app.dungeon.collection={ready=false,status='Loading your collection…',cards={},definitions={},revision=0}
local function loadDungeonDefinitions()
    local c=app.dungeon.collection
    if next(c.definitions) then return true end
    local ok,defs=pcall(function()
        local shared=RS:FindFirstChild('Shared')
        local module=shared and shared:FindFirstChild('CardDefinitions',true)
        return module and require(module)
    end)
    if not ok or type(defs)~='table' then return false end
    c.definitions=defs;return true
end
local function acceptDungeonCollection(snapshot)
    acceptPrioritySnapshot(snapshot)
    if type(snapshot)~='table' then return false end
    local owned=snapshot.Cards or snapshot.cards
    if type(owned)~='table' then return false end
    local c=app.dungeon.collection
    if not loadDungeonDefinitions() then c.status='Card definitions unavailable; refresh when the game has loaded.';redraw();return false end
    local cards={}
    for id,count in pairs(owned) do
        local def=c.definitions[id]
        if type(id)=='string' and type(count)=='number' and count>0 and type(def)=='table' then
            cards[id]={id=id,count=count,name=tostring(def.Name or id),image=tostring(def.Image or ''),
                border=tostring(def.Variant or def.Border or 'Basic'),damage=tonumber(def.Damage) or 0,
                health=tonumber(def.Health) or 0}
        end
    end
    c.cards=cards;c.ready=true;c.revision=c.revision+1
    local count=0;for _ in pairs(cards) do count=count+1 end
    c.status=count..' owned cards · choose 4 team + 2 reserves'
    redraw();return true
end
function app.refreshDungeonCollection()
    local c=app.dungeon.collection
    if c.loading then return end
    local remote=findRemote('GetSnapshot')
    if not remote then c.status='GetSnapshot unavailable; press Refresh once the game loads.';redraw();return end
    c.loading=true;c.status='Loading your collection…';redraw()
    task.spawn(function()
        while app.requestBusy and app.alive do task.wait(.05) end
        if not app.alive then c.loading=false;return end
        app.requestBusy=true
        local ok,snapshot=pcall(function()return remote:InvokeServer()end)
        app.requestBusy=false;c.loading=false
        if not app.alive then return end
        if not ok or not acceptDungeonCollection(snapshot) then
            c.status='Collection not ready; press Refresh to try again.'
        end
        redraw()
    end)
end
local collectionEvent=findRemote('StateChanged')
if collectionEvent and collectionEvent.OnClientEvent then
    track(collectionEvent.OnClientEvent,function(snapshot)acceptDungeonCollection(snapshot)end)
end
function app.getDungeonSlots()
    local slots={}
    for _,key in ipairs({'dungeonTeam','dungeonReserves'}) do
        local count=key=='dungeonTeam' and 4 or 2
        local parts={}
        for part in (tostring(app.config[key])..','):gmatch('(.-),') do parts[#parts+1]=part:match('^%s*(.-)%s*$') end
        for i=1,count do slots[#slots+1]=parts[i] or '' end
    end
    return slots
end
function app.setDungeonSlot(index,id)
    if type(index)~='number' or index%1~=0 or index<1 or index>6 then return false,'Choose a team or reserve slot.' end
    id=id or ''
    local c=app.dungeon.collection
    if id~='' and (not c.ready or not c.cards[id]) then return false,'You do not own this card.' end
    local slots=app.getDungeonSlots()
    for i,selected in ipairs(slots) do if id~='' and selected==id and i~=index then return false,'This card is already in another slot.' end end
    slots[index]=id
    app.config.dungeonTeam=table.concat(slots,',',1,4)
    app.config.dungeonReserves=table.concat(slots,',',5,6)
    redraw();return true
end
function app.listDungeonCards(query,border,sort)
    local list={};query=tostring(query or ''):lower()
    for _,card in pairs(app.dungeon.collection.cards) do
        if (not border or border=='All' or card.border==border)
            and (query=='' or card.name:lower():find(query,1,true) or card.id:lower():find(query,1,true)) then
            list[#list+1]=card
        end
    end
    table.sort(list,function(a,b)
        if sort=='Name' then if a.name~=b.name then return a.name<b.name end
        elseif sort=='Quantity' then if a.count~=b.count then return a.count>b.count end
        else
            local x,y=a.damage+a.health/2,b.damage+b.health/2
            if x~=y then return x>y end
        end
        return a.id<b.id
    end)
    return list
end

local function acceptDungeon(value)
    if type(value)=='table' and type(value.unlocked)=='table' and value.coins~=nil then
        local d=app.dungeon
        local last=value.last
        if type(last)=='table' and last.run~=nil and not d.historySeen[last.run] then
            app.rememberRunId(d.historySeen,d.historyOrder,last.run)
            local timing=d.timing
            if timing and timing.id==last.run then
                local rewards={}
                if last.coins~=nil then rewards[#rewards+1]=tostring(last.coins)..' Shards' end
                for _,field in ipairs({'items','chests'}) do
                    for id,count in pairs(type(last[field])=='table' and last[field] or {}) do
                        if type(count)=='number' and count>0 then rewards[#rewards+1]=tostring(id)..' x'..count end
                    end
                end
                for _,card in ipairs(type(last.cards)=='table' and last.cards or {}) do
                    rewards[#rewards+1]=type(card)=='table' and tostring(card.name or card.card or '?') or tostring(card)
                end
                if last.seal then rewards[#rewards+1]='Third Battle Seal' end
                table.insert(d.history,1,{run=last.run,difficulty=last.diff or timing.difficulty,
                    reason=last.reason or 'ended',cleared=last.cleared or last.room,
                    seconds=math.max(0,os.clock()-timing.at),
                    rewards=#rewards>0 and table.concat(rewards,' · ') or 'No reward data'})
                if #d.history>app.runHistoryLimit then table.remove(d.history) end
                d.timing=nil
            end
        end
        if type(value.run)=='table' and (not d.timing or d.timing.id~=value.run.id) then
            d.timing={id=value.run.id,at=os.clock(),difficulty=value.run.diff}
        end
        d.view=value;d.version=d.version+1;redraw();return true
    end
    return false
end
local dungeonEvent=findRemote('DungeonEvent')
if dungeonEvent then
    track(dungeonEvent.OnClientEvent,function(kind,data)
        if kind=='State' then acceptDungeon(data)
        elseif kind=='Result' then app.dungeon.result=data end
    end)
end
local function activeRun()
    local run=app.snapshot and app.snapshot.run
    return type(run)=='table' and not run.over and run or nil
end
local function check()
    if not app.alive or not controller().enabled then error('__STOP__', 0) end
end
local function pause(seconds)
    local untilAt=os.clock()+seconds
    while os.clock()<untilAt do check(); task.wait(.1) end
    check()
end
local function waitFor(predicate, seconds, interval)
    local untilAt=os.clock()+seconds
    repeat
        check()
        if predicate() then return true end
        task.wait(interval or .1)
    until os.clock()>=untilAt
    return false
end
local function loadingRejection(reason)
    return type(reason)=='string'
        and reason:lower():find('your data is still loading',1,true)~=nil
end
-- Only confirmed boss lifecycle signals should call this API.
function app.setBossActive(kind, active)
    if kind~='world' and kind~='raid' then return end
    app.bosses[kind]=active==true
    redraw()
end
local function awaitPriority(capturePosition)
    local waiting=false
    local position=nil
    while true do
        check()
        local reason=priorityReason()
        if not reason then break end
        if not waiting and capturePosition then
            local character=player.Character
            local root=character and character:FindFirstChild('HumanoidRootPart')
            position=root and root.Position
        end
        if controller()==app.dungeon and app.cancelDungeonWalk then app.cancelDungeonWalk()end
        waiting=true;setStatus(reason);task.wait(.1)
    end
    if waiting then setStatus('Priority activity ended — resuming') end
    return waiting,position
end

local function call(name,a,b,remote)
    check()
    if name~='State' then awaitPriority() end
    -- Only one request in flight, while each controller keeps its own lifecycle.
    while true do
        check()
        if name~='State' then awaitPriority() end
        if not app.requestBusy then break end
        task.wait(.05)
    end
    app.requestBusy=true
    local storyRequest=remote and remote==findRemote('StoryFight') and app.config.sequenceBossDungeon and app.priority.canSequence
    if storyRequest then app.priority.lease={requestedAt=os.clock()} end
    local version=app.version
    local values=table.pack(pcall(function()
        if remote then return remote:InvokeServer(name,a) end
        return action:InvokeServer(name,a,b)
    end))
    app.requestBusy=false
    if not values[1] then
        if storyRequest then app.priority.lease=nil end
        check()
        return {ok=false,uncertain=true,reason=tostring(values[2])}
    end
    local rejected=values[2]==false
    local reason=values[3]
    if type(values[2])=='table' and values[2].ok==false then
        rejected=true;reason=values[2].reason or values[2].message
    end
    if rejected then
        if storyRequest then app.priority.lease=nil end
        check()
        return {ok=false,reason=tostring(reason),loading=loadingRejection(reason)}
    end
    if storyRequest then
        for i=2,values.n do
            local data=values[i]
            if type(data)=='table' and data.active==true and type(data.battleId)=='string' then
                if app.priority.closed[data.battleId] then app.priority.lease=nil
                else
                    app.priority.lease={id=data.battleId,requestedAt=os.clock()}
                    app.priority.battles[data.battleId]={lane=tonumber(data.lane) or 1}
                end
                break
            end
        end
    end
    if remote and remote==findRemote('BossRushAction') then
        for i=2,values.n do
            local v=values[i]
            if acceptRushResult(v) or acceptRushState(v,false) or (type(v)=='table' and (acceptRushState(v.state,true) or acceptRushState(v.view,true))) then break end
        end
    end
    if remote and remote==findRemote('GuildHuntAction')then
        for i=2,values.n do
            local value=values[i]
            if acceptHuntResult(value)or acceptHuntState(value,true)or(type(value)=='table' and (acceptHuntState(value.state,true)or acceptHuntState(value.view,true)))then break end
        end
    end
    if remote and remote==findRemote('DungeonAction') then
        for i=2,values.n do
            local value=values[i]
            if acceptDungeon(value) or (type(value)=='table' and (acceptDungeon(value.state) or acceptDungeon(value.view))) then break end
        end
    end
    if not remote and app.version==version then
        for i=2,values.n do
            local v=values[i]
            if accept(v) or (type(v)=='table' and accept(v.state)) then break end
        end
    end
    check()
    return {ok=true}
end
local function refresh()
    local last
    for attempt=1,3 do
        last=call('State',nil,nil)
        if last.ok then pause(app.config.delay);return end
        if attempt<3 then
            setStatus('State unavailable — resyncing in '..(attempt*2)..'s')
            pause(attempt*2)
        end
    end
    error('Cannot resync State: '..tostring(last.reason),0)
end
local function packCount(run)
    if not run or type(run.packs)~='table' then return nil end
    local count=0
    for _,n in pairs(run.packs) do count=count+math.max(tonumber(n) or 0,0) end
    return count
end
local function validTeam(run)
    if not run or type(run.team)~='table' or #run.team~=4 then return false end
    local seen={}
    local owned=nil
    if type(run.cards)=='table' then
        owned={}
        for key,card in pairs(run.cards) do
            if type(card)=='string' then owned[card]=true
            elseif type(card)=='table' and type(card.id)=='string' then owned[card.id]=true
            elseif type(key)=='string' and type(card)=='number' and card>0 then owned[key]=true end
        end
    end
    for _,id in ipairs(run.team) do
        if type(id)~='string' or id=='' or seen[id] or (owned and not owned[id]) then return false end
        seen[id]=true
    end
    return true
end
local function prepare()
    local run=activeRun()
    if not run then return end
    local runId=run.id
    if packCount(run)==nil then refresh();run=activeRun() end
    if not run or run.id~=runId then return end
    local count=packCount(run)
    if count and count>0 then
        for attempt=1,3 do
            setStatus('Opening packs ('..tostring(count)..' available), attempt '..attempt..'/3')
            local result=call('Open','all',1)
            if result.ok then pause(app.config.delay);break end
            setStatus('Open skipped/rejected: '..tostring(result.reason))
            -- Read-only resync; do not replay uncertain mutations.
            refresh();run=activeRun()
            if not run or run.id~=runId then return end
            count=packCount(run)
            if not count or count<=0 or result.uncertain or not result.loading or attempt==3 then
                setStatus('Continuing to AutoTeam; Open will be checked after the next fight')
                break
            end
            pause(attempt*2)
        end
    elseif count==0 then
        setStatus('No packs available — skipping Open')
    else
        setStatus('Pack balance unknown — skipping Open until next State')
    end
    for attempt=1,3 do
        setStatus('Selecting Auto Team, attempt '..attempt..'/3')
        local result=call('AutoTeam',nil,nil)
        if result.ok then
            pause(app.config.delay);refresh()
            run=activeRun()
            if not run or run.id~=runId then return end
            if not validTeam(run) then error('AutoTeam did not confirm a valid four-card team.',0) end
            return
        end
        setStatus('AutoTeam rejected: '..tostring(result.reason))
        refresh();run=activeRun()
        if not run or run.id~=runId then return end
        if result.uncertain or not result.loading or attempt==3 then
            if validTeam(run) then
                setStatus('Using the current four-card team confirmed by State')
                return
            end
            error('AutoTeam unavailable and State has no valid four-card team; paused.',0)
        end
        pause(attempt*2)
    end
end
local function nextStage(run)
    local wins=type(run.wins)=='table' and run.wins or {}
    for _,key in ipairs({'easy','medium','hard'}) do
        if (tonumber(wins[key]) or 0)<1 then return key end
    end
    return 'boss'
end
local lower={medium='easy',hard='medium',boss='hard'}
local function fight(target)
    if app.snapshot and app.snapshot.fighting then
        setStatus('Waiting for current fight')
        if not waitFor(function() return app.snapshot and not app.snapshot.fighting end,app.config.timeout) then
            error('Current fight timed out; no additional Fight was sent.',0)
        end
    end
    local version=app.resultVersion
    local beforeFightState=app.version
    setStatus('Fighting '..(target=='boss' and ('boss '..tostring(activeRun() and activeRun().boss)) or target))
    local sent=call('Fight',target,nil)
    if not sent.ok then
        setStatus('Fight response not accepted — checking State before any further action')
        refresh()
        local fighting=app.snapshot and app.snapshot.fighting
        local confirmed=fighting==target or (target=='boss' and type(fighting)=='string' and fighting:match('^boss%d+$'))
        if not confirmed and app.resultVersion<=version then
            error('Fight not confirmed; paused without replaying: '..tostring(sent.reason),0)
        end
    end
    if not waitFor(function() return app.resultVersion>version end,app.config.timeout) then
        error('No Result received; stopped to avoid duplicate Fight.',0)
    end
    local result=app.result
    local key=result.key
    if not (key==target or (target=='boss' and type(key)=='string' and key:match('^boss%d+$'))) then
        error('Unexpected Result: '..tostring(key),0)
    end
    if result.result~='Victory' and result.result~='Defeat' then
        error('Unknown result: '..tostring(result.result),0)
    end
    if result.result=='Victory' then app.wins=app.wins+1 else app.losses=app.losses+1 end
    if result.summary and result.summary.How=='cleared' then app.clears=app.clears+1 end
    setStatus(tostring(result.name or key)..' — '..result.result)
    if not waitFor(function()
        return app.version>beforeFightState and app.snapshot and not app.snapshot.fighting
    end,8) then
        refresh()
        if app.version<=beforeFightState or (app.snapshot and app.snapshot.fighting) then
            error('Post-fight State not confirmed. Press START to resync.',0)
        end
    end
    return result
end
local function runLoop()
    awaitPriority()
    setStatus('Syncing Draft state')
    local initialVersion=app.version
    refresh()
    if not waitFor(function() return app.version>initialVersion end,8) then
        error('State not received. Capture the State RETURN if this repeats.',0)
    end
    if app.snapshot.fighting then
        setStatus('Waiting for existing fight')
        if not waitFor(function() return not app.snapshot.fighting end,app.config.timeout) then
            error('Existing fight timed out.',0)
        end
    end
    local prepared=false
    while controller().enabled do
        check()
        if awaitPriority() then refresh() end
        local run=activeRun()
        if not run then
            app.recovery={}; app.stage=nil; app.runId=nil
            prepared=false
            setStatus('Starting a new run')
            local started=call('Start',{},nil)
            if not started.ok then setStatus('Start response not accepted — resyncing without replay') end
            pause(app.config.delay)
            refresh()
            run=activeRun()
            if not run then error('Start did not confirm an active run.',0) end
        end
        if app.runId~=run.id then
            app.runId=run.id; app.recovery={}; app.stage=nextStage(run)
        end
        if not prepared then prepare();prepared=true end
        if activeRun() then
            local job=app.recovery[#app.recovery]
            local target=job and job.target or app.stage
            local result=fight(target)
            if activeRun() then
                if result.result=='Victory' then
                    if job then
                        job.remaining=job.remaining-1
                        if job.remaining<=0 then table.remove(app.recovery) end
                    elseif app.stage=='easy' then app.stage='medium'
                    elseif app.stage=='medium' then app.stage='hard'
                    elseif app.stage=='hard' then app.stage='boss' end
                else
                    local fallback=lower[target]
                    if fallback then
                        local n=target=='boss' and app.config.bossFarm or app.config.farm
                        table.insert(app.recovery,{target=fallback,remaining=n})
                        setStatus('Recovery: win '..n..' '..fallback..' fights, then retry '..target)
                    else setStatus('Easy lost; retrying with refreshed team') end
                end
                -- Save fight progression before pack/team requests can fail.
                prepare()
            else
                app.recovery={}; app.runId=nil; app.stage=nil
                setStatus('Run ended; restarting')
            end
        end
        pause(app.config.delay)
    end
end
-- Native Auto Climb owns combat. This worker only starts runs and resolves card picks.
local climbConfig=nil
local function loadClimbConfig()
    if climbConfig then return climbConfig end
    local shared=RS:FindFirstChild('Shared')
    local module=shared and shared:FindFirstChild('DraftConfig',true)
    if not module then error('DraftConfig not found; cannot compare climb cards.',0) end
    local ok,config=pcall(require,module)
    if not ok or type(config)~='table' or type(config.ClimbStats)~='function' then
        error('Cannot read DraftConfig.ClimbStats; no card picks were guessed.',0)
    end
    climbConfig=config
    return config
end
local function climbRun()
    local climb=app.snapshot and app.snapshot.climb
    local run=type(climb)=='table' and climb.run
    return type(run)=='table' and not run.over and not run.Over and run or nil
end
local function climbId(run) return run and (run.id or run.Id) end
local function climbTeam(run) return run and (run.team or run.Team) end
local bannedClimbCards={}
for _,base in ipairs({'saiyan_prince','atomic','samurai_lost_man'}) do
    for _,suffix in ipairs({'','_gold','_rainbow','_secret'}) do
        bannedClimbCards[base..suffix]=true
    end
end
local preferredClimbCards={}
for _,base in ipairs({'limitless_sorcerer','curse_king','elf_mage','gone','slime','brother','red_hair'}) do
    for _,suffix in ipairs({'','_gold','_rainbow','_secret'}) do
        preferredClimbCards[base..suffix]=1.25
    end
end
for _,suffix in ipairs({'','_gold','_rainbow','_secret'}) do
    preferredClimbCards['teen_saski'..suffix]=1.5
end
local function rankClimbCards(ids,existingTeam)
    if type(ids)~='table' then error('Climb card list is missing.',0) end
    local ranked,seen={},{}
    local config=loadClimbConfig()
    for _,id in ipairs(ids) do
        if type(id)~='string' or id=='' then error('Unknown climb card format; paused.',0) end
        if not seen[id] and (existingTeam or not bannedClimbCards[id]) then
            if bannedClimbCards[id] then
                -- An old/manual banned card is replaced first when a valid offer arrives.
                seen[id]=true
                table.insert(ranked,{id=id,damage=0,hp=0,score=-math.huge})
                continue
            end
            local ok,damage,hp=pcall(config.ClimbStats,id)
            if not ok or type(damage)~='number' or type(hp)~='number'
                or damage~=damage or hp~=hp or damage<=0 or hp<=0
                or damage==math.huge or hp==math.huge then
                error('Cannot score climb card: '..id,0)
            end
            seen[id]=true
            table.insert(ranked,{id=id,damage=damage,hp=hp,score=(damage+hp/2)*(preferredClimbCards[id] or 1)})
        end
    end
    table.sort(ranked,function(a,b)
        if a.score~=b.score then return a.score>b.score end
        if a.damage~=b.damage then return a.damage>b.damage end
        return a.id<b.id
    end)
    return ranked
end
local function pendingStart(run) return run and (run.start or run.Start) end
local function pendingOffer(run)
    local offer=run and (run.offer or run.Offer)
    if type(offer)~='table' then return nil end
    local cards=offer.cards or offer.Cards
    if type(cards)=='table' then return cards end
    if type(offer[1])=='string' then return offer end
    error('Unknown climb offer format; paused without choosing.',0)
end
local function sameTeam(team,picks)
    if type(team)~='table' or #team~=4 then return false end
    for i,id in ipairs(picks) do if team[i]~=id then return false end end
    return true
end
local function confirmClimb(predicate)
    local deadline=os.clock()+8
    repeat
        check()
        if predicate() then return true end
        refresh()
        if predicate() then return true end
        pause(.4)
    until os.clock()>=deadline
    return false
end
local function climbMutation(name,a,b,confirmed)
    local result=call(name,a,b)
    -- Do not replay: even a lost response may have applied the pick on the server.
    if not confirmClimb(confirmed) then
        error(name..' not confirmed; paused without resending'
            ..(result.ok and '.' or (': '..tostring(result.reason))),0)
    end
end
local function runClimbLoop()
    awaitPriority()
    loadClimbConfig()
    app.climbStatus='Syncing climb state';refresh()
    if type(app.snapshot and app.snapshot.climb)~='table' then
        error('Climb State missing; paused before starting a run.',0)
    end
    while controller().enabled do
        check()
        if awaitPriority() then refresh() end
        local run=climbRun()
        local climb=app.snapshot.climb
        if not run then
            if climb.bossLive then
                app.climbStatus='Waiting for current climb fight to end'
                pause(1);refresh()
            else
                local old=climbId(type(climb.run)=='table' and climb.run or nil)
                app.climbStatus='Starting a new climb';setStatus(app.climbStatus)
                climbMutation('ClimbStart',nil,nil,function()
                    local current=climbRun()
                    return current~=nil and (old==nil or climbId(current)~=old)
                end)
            end
        elseif type(pendingStart(run))=='table' then
            local ranked=rankClimbCards(pendingStart(run))
            if #ranked<4 then error('Fewer than four allowed starting cards; banned cards will not be picked.',0) end
            local picks={ranked[1].id,ranked[2].id,ranked[3].id,ranked[4].id}
            local id=climbId(run)
            app.climbStatus='Choosing the four strongest starting cards';setStatus(app.climbStatus)
            climbMutation('ClimbPickStart',picks,nil,function()
                local current=climbRun()
                return climbId(current)==id and pendingStart(current)==nil and sameTeam(climbTeam(current),picks)
            end)
        elseif pendingOffer(run) then
            local offers=pendingOffer(run)
            local team=climbTeam(run)
            if type(team)~='table' or #team~=4 then error('Climb team must contain four cards.',0) end
            local rankedTeam=rankClimbCards(team,true)
            if #rankedTeam~=4 then error('Climb team has duplicate cards; paused.',0) end
            local rankedOffer=rankClimbCards(offers)
            local weakest=rankedTeam[#rankedTeam]
            local best
            for _,card in ipairs(rankedOffer) do
                if not table.find(team,card.id) then best=card;break end
            end
            local offerIndex,slot=0,nil
            local expected=table.clone(team)
            if best and best.score>weakest.score then
                offerIndex=table.find(offers,best.id);slot=table.find(team,weakest.id)
                expected[slot]=best.id
                app.climbStatus='Replacing '..weakest.id..' with '..best.id
            else app.climbStatus='Keeping team — offer is not stronger' end
            setStatus(app.climbStatus)
            local id=climbId(run)
            climbMutation('ClimbPick',offerIndex,slot,function()
                local current=climbRun()
                return climbId(current)==id and pendingOffer(current)==nil and sameTeam(climbTeam(current),expected)
            end)
        else
            app.climbStatus=climb.auto==false and 'Turn ON Auto Climb in the game to advance floors'
                or (run.paused and 'Climb is paused in the game — resume it to continue'
                or 'Waiting for native Auto Climb / next card offer')
            setStatus(app.climbStatus)
            pause(1);refresh()
        end
        pause(app.config.delay)
    end
end

-- Cooldowns come only from the server's explicit Ready in response.
local function storyCooldownKey(id,difficulty) return id..':'..difficulty end
local function parseStoryCooldown(reason)
    if type(reason)~='string' then return nil end
    local duration=reason:lower():match('^%s*ready in%s+(.+)%s*$')
    if not duration then return nil end
    local seconds,count=0,0
    local seen={}
    for number,unit in duration:gmatch('(%d+)%s*([hms])') do
        if seen[unit] then return nil end
        seen[unit]=true;count=count+1
        seconds=seconds+tonumber(number)*({h=3600,m=60,s=1})[unit]
    end
    local remainder=duration:gsub('%d+%s*[hms]',''):gsub('%s',''):gsub('%.$','')
    if count==0 or remainder~='' or seconds~=seconds or seconds==math.huge then return nil end
    return seconds
end
local function cooldownText(seconds)
    seconds=math.max(0,math.ceil(seconds))
    return string.format('%02d:%02d',math.floor(seconds/60),seconds%60)
end
local function runStoryLoop()
    local remote=remotes:FindFirstChild('StoryFight')
    if not remote then error('StoryFight remote not found.',0) end
    local cursor=0
    while controller().enabled do
        check()
        awaitPriority()
        local selected={}
        for _,boss in ipairs(storyBosses) do
            if app.config['story_'..boss.key] then table.insert(selected,boss) end
        end
        if #selected==0 then
            setStatus('Select at least one Story boss')
        else
            local now=os.clock()
            local difficulty=app.config.storyDifficulty
            local chosen,position,earliest=nil,nil,math.huge
            for offset=1,#selected do
                local index=(cursor+offset-1)%#selected+1
                local boss=selected[index]
                local deadline=app.story.cooldowns[storyCooldownKey(boss.id,boss.secret and 'Secret' or difficulty)] or 0
                earliest=math.min(earliest,deadline)
                if not chosen and deadline<=now then chosen=boss;position=index end
            end
            if not chosen then
                setStatus('All selected bosses on cooldown — next in '..cooldownText(earliest-now))
            elseif now<app.story.nextAttemptAt then
                setStatus('Next Start attempt in '..cooldownText(app.story.nextAttemptAt-now))
            else
                cursor=position
                difficulty=chosen.secret and 'Secret' or difficulty
                setStatus('Requesting '..chosen.name..' / '..difficulty)
                local result=call(chosen.id,difficulty,nil,remote)
                -- Pace from response receipt; includes time waiting for other requests.
                app.story.nextAttemptAt=os.clock()+1.5
                app.story.requests=app.story.requests+1
                if result.uncertain then
                    error('StoryFight response lost; paused without replaying: '..tostring(result.reason),0)
                end
                local key=storyCooldownKey(chosen.id,difficulty)
                if result.ok then
                    app.story.cooldowns[key]=nil
                    setStatus('Start request sent: '..chosen.name..' / '..difficulty)
                else
                    local seconds=parseStoryCooldown(result.reason)
                    if seconds then
                        app.story.cooldowns[key]=os.clock()+seconds
                        setStatus(chosen.name..' cooldown: '..cooldownText(seconds))
                    else
                        if tostring(result.reason):lower():find('slow down',1,true) then app.story.nextAttemptAt=os.clock()+5 end
                        setStatus(chosen.name..': '..tostring(result.reason))
                    end
                end
            end
        end
        pause(.25)
    end
end

local function dungeonVitals(run)
    local sum,alive,lowest=0,0,1
    for _,id in ipairs(run.cards or run.team or {}) do
        local hp=type(run.hp)=='table' and tonumber(run.hp[id])
        if hp and hp>0 then alive=alive+1;sum=sum+hp;lowest=math.min(lowest,hp) end
    end
    return alive,alive>0 and sum/alive or 0,lowest
end
local function dungeonDoor(run,path)
    local alive,average,lowest=dungeonVitals(run)
    local trouble=run.trouble==true or alive<=1 or average<.35
    local recovering=average<.6 or lowest<.35
    local order
    if trouble or (path~='Loot' and (recovering or (path=='Safe' and average<1))) then
        order={'VAULT','RECOVERY','TREASURE','CURSE','ELITE','FORTUNE','EXIT'}
        if trouble then
            local recovery=false
            for _,door in ipairs(run.doors or {}) do if door.kind=='RECOVERY' then recovery=true end end
            if not recovery then for i,door in ipairs(run.doors or {}) do if door.kind=='EXIT' then return i end end end
        end
    elseif path=='Loot' then order={'VAULT','FORTUNE','TREASURE','CURSE','ELITE','RECOVERY','EXIT'}
    elseif path=='Safe' or average<.7 then order={'VAULT','TREASURE','CURSE','ELITE','FORTUNE','RECOVERY','EXIT'}
    else order={'VAULT','TREASURE','FORTUNE','CURSE','ELITE','RECOVERY','EXIT'} end
    for _,kind in ipairs(order) do for i,door in ipairs(run.doors or {}) do if door.kind==kind then return i end end end
    return nil
end
local function dungeonCards(text,count)
    local out,seen={},{}
    for id in tostring(text):gmatch('[%w_]+') do
        if seen[id] then error('Duplicate Dungeon card: '..id,0) end
        seen[id]=true;out[#out+1]=id
    end
    if #out~=count then error('Dungeon requires '..count..' card IDs in this field.',0) end
    return out,seen
end
-- Dungeon movement: explicit Walk/Teleport, or Auto based on occupants of this mode's areas.
app.dungeon.presence={nextPoll=0,walk=false,count=0,detail='Not checked'}
do
    local d=app.dungeon
    local function body()
        local c=player.Character
        return c,c and c:FindFirstChild('HumanoidRootPart'),c and c:FindFirstChildOfClass('Humanoid')
    end
    local function position(obj)
        local ok,pos=pcall(function()
            if obj:IsA('BasePart')then return obj.Position end
            return obj:GetPivot().Position
        end)
        return ok and pos or nil
    end
    local function box(obj)
        local ok,frame,size=pcall(function()
            if type(obj.IsA)=='function'and obj:IsA('BasePart')then return obj.CFrame,obj.Size end
            return obj:GetBoundingBox()
        end)
        if ok and frame and size then return {frame=frame,size=size}end
        -- Streamed area containers can be Folders rather than Models.
        local found,parts=pcall(function()return obj:GetDescendants()end)
        if not found then return nil end
        local low,high
        for _,part in ipairs(parts)do
            if part:IsA('BasePart')then
                local pos,sz=part.Position,part.Size
                if not low then low={pos.X-sz.X/2,pos.Y-sz.Y/2,pos.Z-sz.Z/2};high={pos.X+sz.X/2,pos.Y+sz.Y/2,pos.Z+sz.Z/2}
                else
                    low[1]=math.min(low[1],pos.X-sz.X/2);low[2]=math.min(low[2],pos.Y-sz.Y/2);low[3]=math.min(low[3],pos.Z-sz.Z/2)
                    high[1]=math.max(high[1],pos.X+sz.X/2);high[2]=math.max(high[2],pos.Y+sz.Y/2);high[3]=math.max(high[3],pos.Z+sz.Z/2)
                end
            end
        end
        if low then return {frame=CFrame.new((low[1]+high[1])/2,(low[2]+high[2])/2,(low[3]+high[3])/2),
            size=Vector3.new(high[1]-low[1],high[2]-low[2],high[3]-low[3])}end
    end
    local function inside(region,pos)
        local ok,result=pcall(function()
            local p=region.frame:PointToObjectSpace(pos)
            return math.abs(p.X)<=region.size.X*.5+12 and math.abs(p.Z)<=region.size.Z*.5+12
                and math.abs(p.Y)<=region.size.Y*.5+24
        end)
        return ok and result
    end
    local function inRegions(regions,pos)
        for _,region in ipairs(regions)do if inside(region,pos)then return true end end
        return false
    end
    local function scope()
        local map=Workspace:FindFirstChild('Dungeon Run')
        if not map then return nil end
        local mode=app.config.dungeonDifficulty
        local candidate=map:FindFirstChild(mode)
        if candidate then return candidate end
        return map
    end
    local function isAreaMarker(obj)
        return obj.Name:lower():gsub('[%s_%-]',''):match('^area[12]$')~=nil
    end
    local function invalidateAreas(obj)
        local cached=d.areaCache
        if not cached or not obj:IsDescendantOf(cached.map)then return end
        local node=obj
        while node and node~=cached.map do
            if isAreaMarker(node)then
                d.areaCache=nil
                return
            end
            node=node.Parent
        end
    end
    track(Workspace.DescendantAdded,invalidateAreas)
    track(Workspace.DescendantRemoving,invalidateAreas)
    local function areas()
        local map=scope();local regions={}
        if not map then return nil,regions end
        local cached=d.areaCache
        if cached and cached.map==map and cached.mode==app.config.dungeonDifficulty and os.clock()<cached.untilAt then return map,cached.regions end
        local ok,objects=pcall(function()return map:GetDescendants()end)
        if ok then
            for _,obj in ipairs(objects)do
                if isAreaMarker(obj)then
                    local node=obj.Parent;local allowed=true
                    while node and node~=map do
                        if table.find({'Normal','Hard','Nightmare'},node.Name)and node.Name~=app.config.dungeonDifficulty then allowed=false;break end
                        node=node.Parent
                    end
                    if allowed then local region=box(obj);if region then regions[#regions+1]=region end end
                end
            end
        end
        -- Never span the empty space between two remote areas with one giant box.
        d.areaCache={map=map,mode=app.config.dungeonDifficulty,regions=regions,untilAt=os.clock()+(#regions>0 and 15 or 3)}
        return map,regions
    end
    function app.dungeonGuardInScope(pos)
        local _,regions=areas()
        return #regions==0 or inRegions(regions,pos)
    end
    function app.dungeonInsideArea(pos)
        local _,regions=areas()
        if #regions==0 then return nil end
        return inRegions(regions,pos)
    end
    function app.dungeonShouldWalk(force)
        local mode=app.config.dungeonMovement
        if mode=='Walk'then d.travelStatus='Walk — manual selection';return true end
        if mode=='Teleport'then d.travelStatus='Teleport — manual selection';return false end
        local p=d.presence
        if not force and os.clock()<p.nextPoll then return p.walk end
        p.nextPoll=os.clock()+.25
        local ok,list=pcall(function()return Players:GetPlayers()end)
        local others={};local unknown=not ok or type(list)~='table'
        if not unknown then for _,other in ipairs(list)do if other~=player then others[#others+1]=other end end end
        local count,unstreamed=0,0
        p.lastInside=p.lastInside or setmetatable({},{__mode='k'})
        local _,regions=areas();local _,root=body()
        local regionReady=root and #regions>0 and inRegions(regions,root.Position)
        p.geometry=regionReady and 'area bounds' or 'nearby-player scan'
        if #others>0 then
            if not root then unknown=true
            else
                for _,other in ipairs(others)do
                    local c=other.Character;local r=c and c:FindFirstChild('HumanoidRootPart')
                    if not r then
                        -- Players elsewhere often have no streamed root. That alone
                        -- must not permanently switch every public server to Walk.
                        unstreamed=unstreamed+1
                        if p.lastInside[other]and os.clock()-p.lastInside[other]<5 then count=count+1 end
                    else
                        local pos=r.Position
                        local near=math.abs(pos.Y-root.Position.Y)<=32 and((pos.X-root.Position.X)^2+(pos.Z-root.Position.Z)^2<=180^2)
                        if (regionReady and inRegions(regions,pos))or(not regionReady and near)then
                            count=count+1;p.lastInside[other]=os.clock()
                        else p.lastInside[other]=nil end
                    end
                end
            end
        end
        p.unstreamed=unstreamed
        p.count=count
        if count>0 or unknown then
            p.walk=true;p.clearSince=nil;p.wasOccupied=true
            p.detail=count>0 and (count..' other player(s) detected / '..p.geometry)or'Waiting for local character'
        else
            if p.wasOccupied then p.clearSince=p.clearSince or os.clock()end
            p.walk=p.wasOccupied and os.clock()-(p.clearSince or os.clock())<2 or false
            p.detail=p.walk and 'Waiting for area to stay clear (2s)'or(regionReady and 'Area clear' or 'No nearby players detected / area bounds unavailable')
            if not p.walk then p.wasOccupied=false end
        end
        d.travelStatus='Auto: '..(p.walk and 'Walk' or'Teleport')..' — '..p.detail
        return p.walk
    end
    function app.cancelDungeonWalk()
        local w=d.walking;d.walking=nil
        if not w then return end
        if w.blocked then w.blocked:Disconnect()end
        if w.service then pcall(function()w.service:UnbindFromRenderStep(w.binding)end)end
        pcall(function()w.humanoid:Move(Vector3.new(0,0,0),false)end)
        pcall(function()w.humanoid:MoveTo(w.root.Position)end)
        if w.controls and w.restoreControls then pcall(function()w.controls:Enable()end)end
    end
    local function jump(humanoid)
        humanoid.Jump=true
        pcall(function()humanoid:ChangeState(Enum.HumanoidStateType.Jumping)end)
    end
    local function fresh(run,character,renderOnly)
        local r=d.view and d.view.run
        return app.alive and d.enabled and app.config.dungeonWalk and player.Character==character
            and r and r.id==run.id and r.room==run.room and (run.walkAhead or r.phase==run.phase)
            and not app.frenzy.active and not app.burrow.enabled and (renderOnly or not priorityReason())
    end
    local function walkRoute(destination,range,run,targetObject,transfer)
        local character,root,humanoid=body()
        if not root or not humanoid or humanoid.Health<=0 then return false end
        local origin=root.Position
        local function arrived()
            if transfer and(root.Position-origin).Magnitude>80 and(root.Position-destination).Magnitude>40 then return true end
            if(root.Position-destination).Magnitude>range then return false end
            local ok,hit=pcall(function()
                local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Exclude;params.FilterDescendantsInstances={character}
                return Workspace:Raycast(root.Position,destination-root.Position,params)
            end)
            if not ok then return(root.Position-destination).Magnitude<=3 end
            if not hit then return true end
            local matched=false
            pcall(function()matched=targetObject and(hit.Instance==targetObject or hit.Instance:IsDescendantOf(targetObject))end)
            return matched
        end
        if arrived()and not transfer then return true end
        local w={character=character,root=root,humanoid=humanoid,binding='AquaDungeonWalk_'..tostring(player.UserId)}
        d.walking=w
        local ok,controls=pcall(function()
            local scripts=player:FindFirstChild('PlayerScripts');local module=scripts and scripts:FindFirstChild('PlayerModule')
            return module and require(module):GetControls()
        end)
        if ok and controls and type(controls.Disable)=='function'then
            local enabled=controls.controlsEnabled~=false
            if pcall(function()controls:Disable()end)then w.controls=controls;w.restoreControls=enabled end
        end
        local valid,service=pcall(function()return game:GetService('RunService')end)
        if valid and service and service.BindToRenderStep then
            local bound=pcall(function()
                service:BindToRenderStep(w.binding,201,function()
                    if d.walking~=w or not w.destination or not fresh(run,character,true)or humanoid.Health<=0 then return end
                    local dx,dz=w.destination.X-root.Position.X,w.destination.Z-root.Position.Z
                    local length=math.sqrt(dx*dx+dz*dz)
                    humanoid:Move(length>.7 and Vector3.new(dx/length,0,dz/length)or Vector3.new(0,0,0),false)
                end)
            end)
            if bound then w.service=service end
        end
        local deadline=os.clock()+60
        for attempt=1,3 do
            if not fresh(run,character)or not app.dungeonShouldWalk()then return false end
            local start=root.Position
            local computed,path=pcall(function()
                local p=game:GetService('PathfindingService'):CreatePath({AgentRadius=1.75,AgentHeight=5,AgentCanJump=true,WaypointSpacing=3})
                p:ComputeAsync(start,destination);return p
            end)
            if not fresh(run,character)or d.walking~=w then return false end
            if computed and path.Status==Enum.PathStatus.Success and(root.Position-start).Magnitude<=6 then
                local blockedAt
                if path.Blocked then w.blocked=path.Blocked:Connect(function(index)blockedAt=index end)end
                for index,point in ipairs(path:GetWaypoints())do
                    if not fresh(run,character)or not app.dungeonShouldWalk()or humanoid.Health<=0 then return false end
                    if arrived()and not transfer then return true end
                    local segmentStart=root.Position
                    local function nearPoint()
                        local dx,dz=point.Position.X-root.Position.X,point.Position.Z-root.Position.Z
                        if math.abs(point.Position.Y-root.Position.Y)>5 then return false end
                        if dx*dx+dz*dz<=4 then return true end
                        local sx,sz=point.Position.X-segmentStart.X,point.Position.Z-segmentStart.Z
                        local length2=sx*sx+sz*sz
                        if length2<.01 then return false end
                        local px,pz=root.Position.X-segmentStart.X,root.Position.Z-segmentStart.Z
                        return px*sx+pz*sz>=length2 and math.abs(px*sz-pz*sx)/math.sqrt(length2)<=2
                    end
                    if point.Action==Enum.PathWaypointAction.Jump then jump(humanoid)end
                    if nearPoint()then continue end
                    w.destination=point.Position
                    if not w.service then humanoid:MoveTo(point.Position)end
                    local previous=root.Position;local progressAt=os.clock();local jumped=false;local segmentAt=os.clock()
                    while not nearPoint()do
                        task.wait(.05);check()
                        if not fresh(run,character)or d.walking~=w or not app.dungeonShouldWalk()or humanoid.Health<=0 then return false end
                        if arrived()then return true end
                        if(root.Position-previous).Magnitude>=1 then previous=root.Position;progressAt=os.clock()end
                        if os.clock()-progressAt>1 and not jumped then jump(humanoid);jumped=true end
                        if(blockedAt and blockedAt>=index)or os.clock()-progressAt>2 or os.clock()-segmentAt>8 or os.clock()>deadline then break end
                    end
                    if not nearPoint()then break end
                end
                if w.blocked then w.blocked:Disconnect();w.blocked=nil end
                if arrived()then
                    if not transfer then return true end
                    local untilAt=os.clock()+5
                    repeat
                        if not fresh(run,character)or not app.dungeonShouldWalk()then return false end
                        if(root.Position-destination).Magnitude>80 then return true end
                        humanoid:MoveTo(destination);task.wait(.1);check()
                    until os.clock()>untilAt
                    return false
                end
            end
            if os.clock()>deadline then return false end
            setStatus('Walking route blocked — retrying path ('..attempt..'/3)');pause(.2)
        end
        return false
    end
    function app.walkDungeonTo(destination,range,run,targetObject,transfer)
        local result=table.pack(pcall(walkRoute,destination,range,run,targetObject,transfer))
        app.cancelDungeonWalk()
        if not result[1]then error(result[2],0)end
        return result[2]
    end
    function app.walkDungeonPortal(run,target)
        if run.room<=10 then return true end
        local map=scope();local area=map and map:FindFirstChild('Area 1',true)
        local portal=area and area:FindFirstChild('NextAreaPortal',true)
        local pos=portal and position(portal)
        if not pos then return true end
        local _,root=body();if not root then return false end
        local nearestRoom,nearestDistance=nil,math.huge
        local folder=Workspace:FindFirstChild('Dungeon Guards')
        for _,obj in ipairs(folder and folder:GetDescendants()or {})do
            if obj:IsA('Model')then
                local room=obj:GetAttribute('DungeonRoom');local p=room and position(obj)
                if p and app.dungeonGuardInScope(p)and(root.Position-p).Magnitude<nearestDistance then nearestRoom=room;nearestDistance=(root.Position-p).Magnitude end
            end
        end
        if nearestRoom and nearestRoom<=10 and(root.Position-target).Magnitude>80 then
            setStatus('Walking to the Area 2 portal')
            return app.walkDungeonTo(pos,2.5,run,portal,true)
        end
        return true
    end
end
-- Range checks remain server-authoritative. Walk failures never fall back to teleport.
local function approachDungeonGuard(run,walkAhead)
    if app.frenzy.active then return false end
    if not app.config.dungeonWalk then return true end
    check()
    local character=player.Character
    local root=character and character:FindFirstChild('HumanoidRootPart')
    local humanoid=character and character:FindFirstChildOfClass('Humanoid')
    if not root or not humanoid or humanoid.Health<=0 then setStatus('Waiting for character');pause(.3);return false end
    local folder=Workspace:FindFirstChild('Dungeon Guards')
    local guard,target,distance=nil,nil,math.huge
    for _,obj in ipairs(folder and folder:GetDescendants()or {})do
        if obj:IsA('Model')and obj:GetAttribute('DungeonRoom')==(walkAhead and run.room+1 or run.room) then
            local r=obj:FindFirstChild('HumanoidRootPart');local pos=r and r.Position or obj:GetPivot().Position
            local candidate=(root.Position-pos).Magnitude
            if candidate<distance and app.dungeonGuardInScope(pos)then guard=obj;target=pos;distance=candidate end
        end
    end
    if not guard then setStatus('Waiting for Room '..run.room..' NPC to stream in');pause(.3);return false end
    local travel=walkAhead and {id=run.id,room=run.room,phase=run.phase,walkAhead=true}or run
    if app.dungeonShouldWalk(true)then
        if not walkAhead and not app.walkDungeonPortal(run,target)then pause(.2);return false end
        setStatus(walkAhead and ('Combat — walking ahead to NPC '..(run.room+1))or('Walking to Room '..run.room..' NPC'))
        if not app.walkDungeonTo(target,14,travel,guard)then
            setStatus('Walk interrupted or no safe route — waiting');pause(.3);return false
        end
    elseif walkAhead then return false
    elseif distance>12 then
        -- Recheck immediately before moving, including players arriving during a path calculation.
        if app.dungeonShouldWalk(true)then return false end
        setStatus('Teleporting to Room '..run.room..' NPC')
        local ok=pcall(function()root.CFrame=CFrame.new(target.X,target.Y+3,target.Z+5)end)
        if not ok then setStatus('NPC teleport unavailable');pause(.5);return false end
        task.wait(.05);check()
    end
    local current=app.dungeon.view and app.dungeon.view.run
    if not current or current.id~=run.id or current.room~=run.room or (not walkAhead and current.phase~=run.phase)
        or player.Character~=character or humanoid.Health<=0 or not guard.Parent then return false end
    if(root.Position-target).Magnitude>18 then setStatus('Waiting to reach Room '..run.room..' NPC');pause(.3);return false end
    return true
end
local function runDungeonLoop()
    local remote=remotes:FindFirstChild('DungeonAction')
    if not remote then error('DungeonAction not found.',0) end
    local waitingSince=nil
    local enteredRun=nil
    local enteredCharacter=nil
    local aheadKey=nil
    local decisionRange=nil
    local function waitDungeonPriority()
        -- Capture position only when priority actually blocks; the usual loop adds no root polling.
        local waited,position=awaitPriority(true)
        if waited then
            waitingSince=nil
            local current=player.Character
            local nowRoot=current and current:FindFirstChild('HumanoidRootPart')
            if enteredRun then
                local lost=current~=enteredCharacter or not nowRoot
                if not lost then
                    local inside=app.dungeonInsideArea(nowRoot.Position)
                    lost=inside==false or(inside==nil and position and(nowRoot.Position-position).Magnitude>80)
                end
                if lost then enteredRun=nil end
            end
        end
        return waited
    end
    local function enterDungeon()
        app.cancelDungeonWalk()
        local started=os.clock()
        while true do
            setStatus('Entering Dungeon')
            local result=call('Enter',nil,nil,remote)
            if result.uncertain then error('Enter response lost; paused without replaying: '..tostring(result.reason),0) end
            if result.ok then
                app.dungeon.entryRevision=(app.dungeon.entryRevision or 0)+1
                enteredCharacter=player.Character
                task.wait(.05);check();return
            end
            if not tostring(result.reason):lower():find('already teleporting',1,true) then
                error('Enter rejected: '..tostring(result.reason),0)
            end
            if os.clock()-started>30 then error('Dungeon teleport has not completed after 30s; paused.',0) end
            setStatus('Server is already teleporting you — waiting to enter Dungeon')
            pause(1.5)
        end
    end
    local function mutate(name,payload,confirmed)
        local before=app.dungeon.version
        local result=call(name,payload,nil,remote)
        if not result.ok and not result.uncertain then
            if name=='Start' and tostring(result.reason):lower():find('already have a run',1,true) then
                setStatus('Existing Dungeon run found — returning and syncing State')
                enterDungeon()
                if not waitFor(function()
                    return app.dungeon.view and type(app.dungeon.view.run)=='table'
                end,12) then
                    error('Entered existing Dungeon but no active run State arrived; paused without sending another Start.',0)
                end
                enteredRun=app.dungeon.view.run.id
                return true
            end
            if name=='Start' and not app.dungeon.view then
                if not waitFor(function()return app.dungeon.view~=nil end,3) then
                    error('Start rejected: '..tostring(result.reason)..'; server did not provide Dungeon State.',0)
                end
            end
            setStatus(name..' rejected: '..tostring(result.reason)..' — move near the guard/door if requested')
            local rangeError=tostring(result.reason):lower():find('walk up',1,true)
            if rangeError and (name=='Door' or name=='Continue' or name=='CashOut')then decisionRange=true end
            pause(rangeError and .3 or 3);return false
        end
        if not waitFor(function()return app.dungeon.version>before and confirmed()end,12,.03) then
            error(name..' not confirmed by Dungeon State; stopped without resending.',0)
        end
        return true
    end
    while controller().enabled do
        check()
        waitDungeonPriority()
        if enteredRun and player.Character~=enteredCharacter then enteredRun=nil end
        if app.dungeon.needsReenter then enteredRun=nil;app.dungeon.needsReenter=nil end
        local view=app.dungeon.view
        local run=view and view.run
        if not view or type(run)~='table' then
            view=view or {}
            local unlocked=view.unlocked and view.unlocked[app.config.dungeonDifficulty]
            if unlocked and unlocked.ok==false then error(unlocked.why or 'Dungeon difficulty locked.',0) end
            local team,seen=dungeonCards(app.config.dungeonTeam,4)
            local reserves=dungeonCards(app.config.dungeonReserves,2)
            for _,id in ipairs(reserves) do if seen[id] then error('Dungeon team/reserves must be six different cards.',0) end end
            if app.dungeon.collection.ready then
                for _,group in ipairs({team,reserves}) do for _,id in ipairs(group) do
                    if not app.dungeon.collection.cards[id] then error('Dungeon card is no longer owned; update the team in the card picker.',0) end
                end end
            end
            if view.last then setStatus('Dungeon ended — preparing the next run') end
            local old=view.last and view.last.run
            setStatus('Starting Dungeon / '..app.config.dungeonDifficulty)
            mutate('Start',{team=team,reserves=reserves,difficulty=app.config.dungeonDifficulty},function()
                local current=app.dungeon.view and app.dungeon.view.run
                return type(current)=='table' and current.id~=old
            end)
            waitingSince=nil
        elseif enteredRun~=run.id and not run.fighting and not view.battle then
            enterDungeon()
            enteredRun=run.id
        elseif run.fighting or view.battle or run.away then
            waitingSince=waitingSince or os.clock()
            setStatus(run.away and 'Waiting for server to recover the previous fight' or ('Fighting room '..tostring(run.room)))
            if os.clock()-waitingSince>app.config.timeout then error('Dungeon fight State timed out; no duplicate Fight was sent.',0) end
            local key=tostring(run.id)..':'..tostring(run.room)
            if enteredRun==run.id and not run.away and run.fighting and type(run.room)=='number'and run.room<20 and run.room~=10
                and aheadKey~=key and app.config.dungeonWalk and app.dungeonShouldWalk()then
                local alive,average=dungeonVitals(run)
                local cash=run.room%5==0 and(run.room>=app.config.dungeonCashOut or run.trouble==true or alive<=1 or average<.35
                    or(app.config.dungeonPath=='Safe'and(alive<3 or average<.6)))
                aheadKey=key
                if not cash then
                    setStatus('Fighting room '..run.room..' — walking ahead to NPC '..(run.room+1))
                    approachDungeonGuard(run,true)
                end
            end
            task.wait(.03);check()
        else
            waitingSince=nil
            local id,room=run.id,run.room
            if type(room)~='number' then error('Dungeon State is missing its room number.',0) end
            local function current()return app.dungeon.view and app.dungeon.view.run end
            if waitDungeonPriority()then continue end
            if (run.phase=='fight' or decisionRange)and not approachDungeonGuard(run)then continue end
            decisionRange=nil
            if run.phase=='fight' then
                setStatus('Starting room '..room)
                mutate('Fight',room,function()
                    local r=current()
                    return not r or r.id~=id or r.fighting==true or r.phase~='fight' or r.room~=room
                end)
            elseif run.phase=='doors' then
                local index=dungeonDoor(run,app.config.dungeonPath)
                if not index then error('Dungeon State has no supported door to choose.',0) end
                setStatus('Choosing '..run.doors[index].kind..' / door '..index)
                mutate('Door',index,function()
                    local r=current();return not r or r.id~=id or r.room~=room or r.phase~='doors'
                end)
            elseif run.phase=='checkpoint' then
                local alive,average=dungeonVitals(run)
                local withdraw=room>=app.config.dungeonCashOut or run.trouble==true or alive<=1 or average<.35
                    or (app.config.dungeonPath=='Safe' and (alive<3 or average<.6))
                local actionName=withdraw and 'CashOut' or 'Continue'
                setStatus(actionName..' at room '..room)
                mutate(actionName,nil,function()
                    local r=current();return not r or r.id~=id or r.phase~='checkpoint'
                end)
            else error('Unknown Dungeon phase: '..tostring(run.phase),0) end
            task.wait(.03);check()
        end
    end
end

local function runHardcoreLoop()
    local remote=findRemote('RaidFight')
    if not remote or not raidEvent then error('RaidFight / RaidEvent unavailable.',0)end
    local cfg=loadHardcoreConfig()
    local h=app.hardcore
    while h.enabled do
        check()
        local now=Workspace:GetServerTimeNow()
        local chosen,entry,slot,earliest=nil,nil,nil,math.huge
        local pendingRetry=false
        h.waits={}
        for _,id in ipairs(hardcoreIds)do
            if app.config['hardcore_'..id]then
                local raid=cfg.RAIDS[id]
                if not raid or not raid.SOLO or not raid.HARDCORE then error('Unsupported Hardcore config: '..id,0)end
                local cycle=raid.Slot(now)
                if h.retrySlots[id]~=cycle then h.nextTry[id]=nil;h.retrySlots[id]=cycle end
                local maximum=0
                for index in ipairs(raid.MILESTONES)do maximum=math.max(maximum,raid.MilestoneDamage(index))end
                local progress=h.progress[id]
                if progress and progress.slot==cycle and progress.dealt>=maximum and h.completed[id]~=cycle then
                    h.completed[id]=cycle
                    if not writeJson(storage..'/hardcore_cycles.json',h.completed)then h.storage='Cycle tracking is session-only'end
                end
                if h.completed[id]==cycle then
                    h.nextTry[id]=nil
                    local reset=raid.NextSlotAt(now)
                    h.waits[id]={kind='reset',at=reset,slot=cycle,name=raid.NAME}
                    earliest=math.min(earliest,reset)
                elseif (h.nextTry[id] or 0)>os.clock()then
                    pendingRetry=true
                    local retry=now+h.nextTry[id]-os.clock()
                    h.waits[id]={kind='retry',at=retry,slot=cycle,name=raid.NAME}
                    earliest=math.min(earliest,retry)
                elseif not chosen then chosen=id;entry=raid;slot=cycle end
            end
        end
        if not chosen then
            h.ready=false
            setStatus(earliest==math.huge and 'Select at least one Hardcore boss' or ((pendingRetry and 'Waiting to retry a rejected Fight: ' or 'Milestones complete — waiting for next reset: ')..math.max(0,math.ceil(earliest-now))..'s'))
            pause(1)
        else
            h.ready=true
            setStatus('Preparing '..entry.NAME..' / cycle '..slot)
            awaitPriority()
            -- Priority waits can cross a reset. Always recompute before sending a mutation.
            if entry.Slot(Workspace:GetServerTimeNow())~=slot then h.ready=false;continue end
            local before=h.hits[chosen] or 0
            h.busy=true;h.inFlightRaid=chosen;h.inFlightSlot=slot
            local response=call('Fight',chosen,nil,remote)
            if response.uncertain then error('RaidFight response lost; stopped without replaying.',0)end
            if not response.ok then
                h.busy=false;h.ready=false;h.inFlightRaid=nil;h.inFlightSlot=nil;h.nextTry[chosen]=os.clock()+60;h.retrySlots[chosen]=slot
                setStatus(entry.NAME..': '..tostring(response.reason)..' — retry in 60s')
                pause(1)
            else
                setStatus('Fighting '..entry.NAME)
                if not waitFor(function()return (h.hits[chosen]or 0)>before end,app.config.timeout)then
                    error('Raid result timed out; no duplicate Fight was sent.',0)
                end
                h.busy=false;h.ready=false
                -- The server respawns Hardcore bosses after five seconds.
                pause(5.2)
            end
        end
    end
end

local function runHuntLoop()
    local remote=findRemote('GuildHuntAction')
    if not remote then error('GuildHuntAction unavailable.',0)end
    local h=app.hunt
    local lastRead=-math.huge
    local function sync()
        if os.clock()-lastRead<1 then return end
        lastRead=os.clock()
        local getter=findRemote('GetSnapshot')
        if not getter then return end
        while app.requestBusy do check();task.wait(.05)end
        check();app.requestBusy=true
        local ok,data=pcall(function()return getter:InvokeServer()end)
        app.requestBusy=false
        check();if ok then acceptHuntState(data,false)end
    end
    local function mutate(name,arg,confirmed)
        local result=call(name,arg,nil,remote)
        if result.uncertain then error(name..' Hunt response lost; no replay was sent.',0)end
        if not result.ok then
            sync()
            if not h.view then error('Hunt '..name..' rejected: '..tostring(result.reason)..'; no Hunt State available.',0)end
            setStatus('Hunt '..name..' rejected: '..tostring(result.reason));pause(3);return false
        end
        if not waitFor(function()sync();return confirmed()end,15)then
            error('Hunt '..name..' not confirmed by State; stopped without resending.',0)
        end
        return true
    end
    sync()
    local fightingAt
    while h.enabled do
        check()
        sync()
        if not h.busy and awaitPriority()then fightingAt=nil end
        sync()
        local run=h.view and h.view.run
        if not run then
            local old=h.lastRun
            setStatus('Starting Solo Hunt with your in-game HUNT TEAM')
            mutate('Start',1,function()
                local r=h.view and h.view.run;return r and r.id~=old
            end)
            pause(.5)
        elseif run.size~=1 then error('Auto Hunt only controls SOLO runs; party runs were left unchanged.',0)
        elseif run.fighting or run.away then
            fightingAt=fightingAt or os.clock()
            if os.clock()-fightingAt>app.config.timeout then error('Hunt fight timed out; no duplicate Next was sent.',0)end
            setStatus('Hunt wave '..run.wave..(run.away and ' — waiting for battle recovery' or ' — fighting'))
            pause(.5)
        else
            fightingAt=nil;h.lastRun=run.id
            local id,wave,phase=run.id,run.wave,run.phase
            if phase=='decide'then
                local withdraw=run.cleared>=app.config.huntCashOut
                local command=withdraw and 'CashOut' or 'Continue'
                setStatus(command..' at Hunt checkpoint '..run.cleared..' / target '..app.config.huntCashOut)
                mutate(command,nil,function()
                    local r=h.view and h.view.run;return not r or r.id~=id or r.phase~=phase
                end)
                if withdraw then pause(3)end
            elseif phase=='fight'then
                setStatus('Starting Hunt wave '..wave)
                mutate('Next',nil,function()
                    local r=h.view and h.view.run
                    return not r or r.id~=id or r.fighting or r.wave~=wave or r.phase~=phase
                end)
            else error('Unknown Hunt phase: '..phase,0)end
            pause(.5)
        end
    end
end

-- EX uses the captured ExAction('Fight', card) and SetAttackSlot(slot, ownedVariant).
do
    local h=app.ex
    local exEvent=findRemote('ExEvent')
    local function clock()
        local ok,value=pcall(function()return Workspace:GetServerTimeNow()end)
        return ok and type(value)=='number'and value or nil
    end
    function h.acceptState(value)
        if type(value)~='table'then return end
        local data=value.Ex or value.ex or value
        if type(data)~='table'then return end
        if type(data.stages)=='table'then
            h.stages={}
            for _,stage in ipairs(data.stages)do if type(stage)=='table'and type(stage.card)=='string'then h.stages[stage.card]=stage end end
            if type(data.paid)=='number'then h.paid=data.paid end
            if type(data.cap)=='number'then h.cap=data.cap end
            if type(data.resetAt)=='number'then h.resetAt=data.resetAt end
        elseif type(data.Paid)=='number'and type(data.Day)=='number'then
            local now=clock()
            if now and math.floor(now/86400)==data.Day then h.paid=data.Paid;h.resetAt=(data.Day+1)*86400;h.firsts=type(data.Firsts)=='table'and data.Firsts or {}end
        end
    end
    local function finish(data)
        local p=h.pending
        data=type(data)=='table'and data or {}
        if type(data.paidToday)=='number'then h.paid=data.paidToday;local now=clock();if now then h.resetAt=(math.floor(now/86400)+1)*86400 end end
        if not p then return end
        if data.card and data.card~=p.stage then return end
        if data.stage and data.stage~=p.stage then return end
        local outcome=data.result or data.Result
        if not p.resultRecorded then
            if outcome=='Victory'or outcome=='Win'then h.wins=h.wins+1;h.firsts[p.stage]=true;p.resultRecorded=true
            elseif outcome=='Defeat'or outcome=='Loss'then h.losses=h.losses+1;p.resultRecorded=true end
        end
        if type(data.paidToday)=='number'then h.paid=data.paidToday;local now=clock();if now then h.resetAt=(math.floor(now/86400)+1)*86400 end end
        p.done=true;h.busy=false;h.battleId=nil
        h.acceptState(data)
        redraw()
    end
    if exEvent then track(exEvent.OnClientEvent,function(kind,data)
        if kind=='State'then h.acceptState(data)
        elseif kind=='Result'and type(data)=='table'and(data.result~=nil or data.Result~=nil)then h.acceptState(data);finish(data)end
    end)end
    if battleState then track(battleState.OnClientEvent,function(data)
        if type(data)~='table'then return end
        if data.active==true and(data.mode=='ex'or data.source=='ex')then
            h.busy=true;h.battleId=data.battleId;h.battleLane=tonumber(data.lane)or 1
            if h.pending then h.pending.battleId=data.battleId end
        elseif data.active==false and h.busy and ((h.battleId and data.battleId==h.battleId)or(data.battleId==nil and (tonumber(data.lane)or 1)==h.battleLane))then
            finish({});h.busy=false;h.battleId=nil
        end
    end)end
    if battleEvent then track(battleEvent.OnClientEvent,function(data)
        if type(data)=='table'and data.type=='BattleEnd'and h.battleId and data.battleId==h.battleId then
            local outcome=data.result or data.Result
            finish({result=outcome});h.busy=false;h.battleId=nil
        end
    end)end
    local function requiredCard(stage)
        local c=app.dungeon.collection
        if not c.ready then return nil end
        local chosen,score
        for id,card in pairs(c.cards)do
            local def=c.definitions[id]or{}
            local base=def.BaseId or def.SpookyOf or id
            local seen={}
            while c.definitions[base]and not seen[base]do
                seen[base]=true;local nextId=c.definitions[base].BaseId or c.definitions[base].SpookyOf
                if not nextId or nextId==base then break end;base=nextId
            end
            if base==stage or id==stage then
                local power=(tonumber(card.damage)or 0)+(tonumber(card.health)or 0)/2
                if not score or power>score then chosen=id;score=power end
            end
        end
        return chosen
    end
    function h.selectStage()
        local list=app.selectedExStages()
        if #list==0 then return nil,nil,'empty' end
        local capped=app.config.exStopAtCap and h.paid and h.paid>=(h.cap or 600)
        local rewardEligible=false
        for pass=1,2 do
            for offset=1,#list do
                local index=((h.cursor or 0)+offset-1)%#list+1
                local stage=list[index];local info=h.stages[stage]
                local firstDone=h.firsts[stage]==true or(info and info.firstDone==true)
                if (not capped or not firstDone)and(pass==2 or not firstDone)then
                    rewardEligible=true
                    local owned=requiredCard(stage)
                    local available=app.config.exAutoEquip and owned or(not app.config.exAutoEquip and(not info or info.inDeck~=false))
                    if available then h.cursor=index;return stage,owned end
                end
            end
        end
        return nil,nil,rewardEligible and 'missing'or'cap'
    end
    local function loop()
        local remote=findRemote('ExAction')
        if not remote then error('ExAction unavailable',0)end
        local refreshAt=-math.huge
        while h.enabled do
            check()
            if h.pending or h.busy then
                local pending=h.pending
                if pending and pending.done then pause(.5);if h.pending==pending then h.pending=nil end
                else
                    setStatus('Waiting for EX battle to finish')
                    if pending and os.clock()-pending.at>app.config.timeout then error('EX completion not confirmed; stopped without replaying Fight',0)end
                    pause(.1)
                end
            else
                awaitPriority()
                local now=clock()
                if now and h.resetAt and now>=h.resetAt then h.paid=0;h.firsts={};h.resetAt=(math.floor(now/86400)+1)*86400;h.stages={}end
                local stage,owned,reason=h.selectStage()
                if not stage then
                    if reason=='empty'then setStatus('Select at least one EX boss')
                    elseif reason=='cap'then setStatus('Selected EX first-win bonuses completed / daily cap reached — waiting for reset')
                    else
                        setStatus('No selected EX boss has an available required card')
                        if os.clock()-refreshAt>=15 then refreshAt=os.clock();app.refreshDungeonCollection()end
                    end
                    pause(1)
                else
                        if app.config.exAutoEquip and h.equipped~=owned then
                            local equip=findRemote('SetAttackSlot')
                            if not equip then error('SetAttackSlot unavailable',0)end
                            setStatus('Equipping '..owned..' in attack slot 4')
                            local result=call(4,owned,nil,equip)
                            if result.uncertain then error('EX equip response lost; stopped without replaying',0)end
                            if not result.ok then error('EX equip rejected: '..tostring(result.reason),0)end
                            h.equipped=owned
                        end
                        check();awaitPriority()
                        local pending={stage=stage,at=os.clock(),done=false};h.pending=pending
                        setStatus('Starting EX '..stage)
                        local result=call('Fight',stage,nil,remote)
                        if result.uncertain then error('EX Fight response lost; waiting for confirmation before another request',0)end
                        if not result.ok then
                            h.pending=nil;h.busy=false;h.equipped=nil
                            setStatus('EX rejected: '..tostring(result.reason));pause(5)
                        else
                            if not pending.done then h.busy=true end
                            -- ExEvent/BattleState owns completion; an ok return never means victory.
                        end
                end
            end
        end
    end
    function app.startEx()
        if not app.alive or h.worker then return end
        h.enabled=true;h.worker=true;app.config.exEnabled=true;app.config.savedModeSelection=true
        task.spawn(function()
            local thread=coroutine.running();workerContexts[thread]=h
            local ok,err=pcall(loop)
            h.enabled=false;h.worker=false
            if not ok and tostring(err)~='__STOP__'then h.lastError=tostring(err);setStatus('ERROR: '..h.lastError)
            else setStatus('Stopped')end
            workerContexts[thread]=nil
        end)
    end
    function app.stopEx()
        h.enabled=false;app.config.exEnabled=false;app.config.savedModeSelection=true
        h.status=h.worker and 'Stopping — current EX battle continues'or'Stopped';redraw()
    end
end

local function runRushLoop()
    local h=app.rush
    local remote=findRemote('BossRushAction')
    if not remote or not rushEvent then error('BossRushAction / BossRushEvent unavailable.',0)end
    local ok,cfg=pcall(function()
        local shared=RS:FindFirstChild('Shared')
        local module=shared and shared:FindFirstChild('BossRushConfig',true)
        return module and require(module)
    end)
    if not ok or type(cfg)~='table' or type(cfg.AutoBoon)~='function' then error('BossRushConfig unavailable; waiting for the game to load.',0)end
    local lastRead=-math.huge
    local function readState(values,authoritative)
        if not values[1]or values[2]==false then return false end
        for i=2,values.n do
            local data=values[i]
            if type(data)=='table' and data.ok~=false then
                if acceptRushState(data,authoritative)then h.syncStatus=nil;return true end
                for _,key in ipairs({'state','view','snapshot'})do
                    if acceptRushState(data[key],authoritative)then h.syncStatus=nil;return true end
                end
            end
        end
        return false
    end
    local function sync(force)
        if not force and h.stateSynced and not h.requireExisting and h.view and h.lastStateAt and os.clock()-h.lastStateAt<5 then return end
        if not force and os.clock()-lastRead<2 then return end
        if app.requestBusy then return end
        lastRead=os.clock();check()
        -- Ask the live mode before reading saved account data. Mobile snapshots
        -- may omit Run while an existing server-side run is still active.
        app.requestBusy=true
        local values=table.pack(pcall(function()return remote:InvokeServer('State',nil)end))
        app.requestBusy=false;check()
        if readState(values,true)then return end
        if h.stateSynced and h.view and not h.requireExisting then return end
        local getter=findRemote('GetSnapshot')
        if getter and not app.requestBusy then
            app.requestBusy=true
            local snapshot=table.pack(pcall(function()return getter:InvokeServer()end))
            app.requestBusy=false;check()
            if readState(snapshot,false)and h.view and h.view.run then return end
        end
        local response=values[2]
        if values[1]and response==false then h.syncStatus=tostring(values[3]or'State request rejected')
        elseif type(response)=='table' and response.ok==false then h.syncStatus=tostring(response.reason or response.message or'State request rejected')
        elseif not values[1]then h.syncStatus='State request failed: '..tostring(response)
        else h.syncStatus=h.requireExisting and 'Existing Boss Rush found — waiting for live run State'or'State requested — waiting for server reply'end
    end
    local function mutate(name,arg,confirmed)
        local before=h.version
        h.inFlight=true
        local result=call(name,arg,nil,remote)
        if result.uncertain then error('Boss Rush '..name..' response lost; no duplicate was sent.',0)end
        if not result.ok then
            local reason=tostring(result.reason):lower()
            if name=='Start'and reason:find('already',1,true)and reason:find('run',1,true)then
                h.requireExisting=true;h.stateSynced=false;h.view=nil;h.lastStateAt=nil
                h.inFlight=false;sync(true)
                setStatus('Existing Boss Rush found — syncing the active run');pause(.5);return false
            end
            h.inFlight=false;sync(true)
            setStatus('Boss Rush '..name..' rejected: '..tostring(result.reason));pause(1);return false
        end
        if not waitFor(function()sync(false);return h.version>before and confirmed()end,15,.03)then
            error('Boss Rush '..name..' not confirmed by State; stopped without resending.',0)
        end
        h.inFlight=false;return true
    end
    sync(true)
    local fightingAt
    while h.enabled do
        check()
        if not h.view or h.requireExisting or(not h.view.run and not h.stateSynced)then
            setStatus(h.syncStatus or 'Requesting initial Boss Rush State');sync(false);task.wait(.1)
        else
            local view=h.view;local run=view.run
            if h.nativeAuto==true or h.nativeAutoRunning==true then
                setStatus('Turn off the game Auto Boss Rush to use fast auto');sync(false);pause(1)
            elseif run and (run.fighting or run.away) then
                fightingAt=fightingAt or os.clock()
                if os.clock()-fightingAt>app.config.timeout then error('Boss Rush fight timed out; no duplicate Fight was sent.',0)end
                setStatus('Fighting '..(run.label or ('step '..run.step)))
                local version=h.version
                waitFor(function()return h.version~=version end,1,.03)
                sync(false)
            else
                fightingAt=nil
                awaitPriority()
                -- State may change while another activity has priority.
                if h.view~=view then continue end
                if not run then
                    local old=h.last and h.last.id
                    setStatus('Starting Boss Rush')
                    mutate('Start',nil,function()local r=h.view and h.view.run;return r and r.id~=old end)
                elseif run.phase=='fight' then
                    local id,step=run.id,run.step
                    setStatus('Starting '..(run.label or ('Boss Rush step '..step)))
                    mutate('Fight',nil,function()
                        local r=h.view and h.view.run
                        return not r or r.id~=id or r.step~=step or r.phase~='fight' or r.fighting or r.away
                    end)
                elseif run.phase=='boon' then
                    local policy=app.config.rushBoons=='Most Marks' and 'Greedy' or app.config.rushBoons
                    local index=cfg.AutoBoon(run.offer,run.boons,policy)
                    if type(index)~='number' or type(run.offer)~='table' or not run.offer[index] then error('Boss Rush boon offer unavailable; no arbitrary pick sent.',0)end
                    local id,step=run.id,run.step
                    setStatus('Choosing '..app.config.rushBoons..' boon')
                    mutate('Boon',index,function()
                        local r=h.view and h.view.run
                        return not r or r.id~=id or r.step~=step or r.phase~='boon'
                    end)
                else error('Unknown Boss Rush phase: '..tostring(run.phase),0)end
                task.wait(.03)
            end
        end
    end
end

-- Treasure collection supports walking or an opt-in 11-stud underground test.
-- Claims still require a server count or observed prompt confirmation.
do
    local h=app.frenzy
    local prompts=setmetatable({},{__mode='k'})
    local lobbyAnchors=setmetatable({},{__mode='k'})
    local function register(obj)
        if obj:IsA('ProximityPrompt')then prompts[obj]=true end
        if obj.Name=='Treasure Hunter'or obj.Name=='LuckFountain'then lobbyAnchors[obj]=true end
    end
    track(Workspace.DescendantAdded,register)
    track(Workspace.DescendantRemoving,function(obj)
        prompts[obj]=nil
        lobbyAnchors[obj]=nil
    end)
    local function clock()
        local ok,now=pcall(function()return Workspace:GetServerTimeNow()end)
        return ok and type(now)=='number' and now or nil
    end
    function h.schedule(now)
        local elapsed=now%3600
        if elapsed>=900 or (app.config.frenzyTiming=='After xx:10' and elapsed<600)then return nil end
        local wave=math.floor(elapsed/300)+1
        return math.floor(now/3600),wave,wave*8
    end
    local function checkF()
        if not app.alive or not app.config.autoFrenzy or app.burrow.enabled then error('__FRENZY_STOP__',0)end
        if h.count>=24 then error('__FRENZY_COMPLETE__',0)end
        local now=clock()
        if not now or not h.schedule(now)then error('__FRENZY_STOP__',0)end
    end
    local stabilizeUnderground
    local checkWalkStuck
    local function sleep(seconds)
        local deadline=os.clock()+seconds
        repeat checkF();if checkWalkStuck then checkWalkStuck()end;if stabilizeUnderground then stabilizeUnderground()end;task.wait(.05)until os.clock()>=deadline
    end
    local function body()
        local c=player.Character
        return c,c and c:FindFirstChild('HumanoidRootPart'),c and c:FindFirstChildOfClass('Humanoid')
    end
    local function restoreBurrow()
        local g=app.burrow;local session=g.session;g.session=nil
        if session and player.Character==session.character and session.root.Parent and session.humanoid.Health>0 then
            pcall(function()
                session.root.CFrame=session.returnFrame
                session.root.AssemblyLinearVelocity=Vector3.new(0,0,0)
                session.root.AssemblyAngularVelocity=Vector3.new(0,0,0)
            end)
        end
    end
    function app.setBurrow(enabled)
        local g=app.burrow
        g.generation=g.generation+1;local token=g.generation
        restoreBurrow();g.enabled=enabled==true
        if g.enabled then app.cancelDungeonWalk()end
        if not g.enabled then g.status='Off';redraw();return end
        g.status='Waiting for chest movement to stop';redraw()
        task.spawn(function()
            while h.worker and app.alive and g.enabled and g.generation==token do task.wait(.05)end
            if not app.alive or not g.enabled or g.generation~=token then return end
            local character,root,humanoid=body()
            if not root or not humanoid or humanoid.Health<=0 then g.enabled=false;g.status='Character unavailable';redraw();return end
            local ok,ground=pcall(function()
                local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances={character}
                return Workspace:Raycast(root.Position,Vector3.new(0,-128,0),params)
            end)
            if not ok or not ground then g.enabled=false;g.status='No ground detected below the character';redraw();return end
            local session={character=character,root=root,humanoid=humanoid,returnFrame=root.CFrame,
                target=CFrame.new(root.Position.X,ground.Position.Y-11,root.Position.Z)}
            g.session=session;g.status='11 studs below ground — turn OFF to return';redraw()
            local failed
            while app.alive and g.enabled and g.generation==token and player.Character==character and root.Parent and humanoid.Health>0 do
                local moved,reason=pcall(function()
                    root.CFrame=session.target
                    root.AssemblyLinearVelocity=Vector3.new(0,0,0)
                    root.AssemblyAngularVelocity=Vector3.new(0,0,0)
                end)
                if not moved then failed=tostring(reason);break end
                task.wait(.03)
            end
            if g.session==session then restoreBurrow()end
            if g.generation==token then g.enabled=false;g.status=failed and ('Test stopped: '..failed)or'Off';redraw()end
        end)
    end
    stabilizeUnderground=function()
        local session=h.underground
        if not session then return end
        if player.Character~=session.character or not session.root.Parent or session.humanoid.Health<=0 then return end
        session.root.CFrame=session.target
        session.root.AssemblyLinearVelocity=Vector3.new(0,0,0)
        session.root.AssemblyAngularVelocity=Vector3.new(0,0,0)
    end
    local function restoreSurface()
        local session=h.underground;h.underground=nil
        if not session then return end
        if player.Character==session.character and session.root.Parent and session.humanoid.Health>0 then
            pcall(function()
                session.root.CFrame=session.returnFrame
                session.root.AssemblyLinearVelocity=Vector3.new(0,0,0)
                session.root.AssemblyAngularVelocity=Vector3.new(0,0,0)
            end)
        end
    end
    local function belowChest(prompt,position)
        checkF()
        local character,root,humanoid=body()
        if not root or not humanoid or humanoid.Health<=0 then return false end
        local range=math.min(14,tonumber(prompt.MaxActivationDistance)or 14)
        if range<11 then h.status='Prompt range is below 11 studs — underground test cannot reach it';return false end
        if h.underground and h.underground.character~=character then restoreSurface()end
        if not h.underground then
            h.underground={character=character,root=root,humanoid=humanoid,returnFrame=root.CFrame,target=CFrame.new(position.X,position.Y-11,position.Z)}
            local session=h.underground
            task.spawn(function()
                while app.alive and app.config.autoFrenzy and app.config.frenzyMovement=='Underground (11)'and h.active and h.underground==session do
                    local now=clock();if not now or not h.schedule(now)then break end
                    pcall(stabilizeUnderground);task.wait(.03)
                end
                if h.underground==session then restoreSurface()end
            end)
        end
        h.underground.target=CFrame.new(position.X,position.Y-11,position.Z)
        local ok=pcall(stabilizeUnderground)
        if not ok then restoreSurface();h.status='Underground positioning unavailable';return false end
        h.status='Testing chest from 11 studs below';redraw();sleep(.2)
        return player.Character==character and (root.Position-position).Magnitude<=range
    end
    local function performJump(w)
        w.lastJump=os.clock()
        w.humanoid.Jump=true
        pcall(function()
            local state=w.humanoid:GetState()
            if state~=Enum.HumanoidStateType.Jumping and state~=Enum.HumanoidStateType.Freefall
                and w.humanoid.FloorMaterial~=Enum.Material.Air then
                w.humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
            end
        end)
    end
    local function requestJump(w)
        w.jumpUntil=os.clock()+.65
        performJump(w)
    end
    h.routeRetryAt=setmetatable({},{__mode='k'})
    local function probeObstacle(w)
        if os.clock()-(w.lastProbe or -math.huge)<.2 then return end
        w.lastProbe=os.clock()
        local dx=w.destination.X-w.root.Position.X
        local dz=w.destination.Z-w.root.Position.Z
        local length=math.sqrt(dx*dx+dz*dz)
        if length<2 or os.clock()-(w.lastJump or -math.huge)<.75 then return end
        pcall(function()
            local params=RaycastParams.new();params.FilterType=Enum.RaycastFilterType.Exclude
            params.FilterDescendantsInstances={w.character}
            local direction=Vector3.new(dx/length*2.5,0,dz/length*2.5)
            local pos=w.root.Position
            local low=Workspace:Raycast(Vector3.new(pos.X,pos.Y-1.5,pos.Z),direction,params)
            if not low or low.Instance.CanCollide==false then return end
            if w.targetObject and (low.Instance==w.targetObject or low.Instance:IsDescendantOf(w.targetObject))then return end
            local head=Workspace:Raycast(Vector3.new(pos.X,pos.Y+1,pos.Z),direction,params)
            if not head then requestJump(w)end
        end)
    end
    local motionName='AquaFrenzyWalk_'..tostring(player.UserId)
    function h.acquireMovement()
        if h.movementOwned then return end
        app.cancelDungeonWalk()
        h.movementOwned=true
        -- Default character controls can overwrite Humanoid.MoveTo every frame.
        local ok,controls=pcall(function()
            local scripts=player:FindFirstChild('PlayerScripts')
            local module=scripts and scripts:FindFirstChild('PlayerModule')
            return module and require(module):GetControls()
        end)
        if ok and controls and type(controls.Disable)=='function' then
            local enabled=controls.controlsEnabled~=false
            local disabled=pcall(function()controls:Disable()end)
            if disabled then h.controls=controls;h.restoreControls=enabled end
        end
        local valid,service=pcall(function()return game:GetService('RunService')end)
        if valid and service and service.BindToRenderStep then
            local priority=201
            pcall(function()priority=Enum.RenderPriority.Last.Value+1 end)
            local bound=pcall(function()
                service:BindToRenderStep(motionName,priority,function()
                    if h.underground then pcall(stabilizeUnderground);return end
                    local w=h.walking
                    if not h.active or not w or not w.destination or player.Character~=w.character
                        or not w.root.Parent or w.humanoid.Health<=0 then return end
                    probeObstacle(w)
                    if w.jumpUntil and os.clock()<w.jumpUntil and os.clock()-(w.lastJump or 0)>.12 then performJump(w)end
                    if not w.atWaypoint and w.reachedCheck and w.reachedCheck()then w.atWaypoint=true end
                    local dx=w.destination.X-w.root.Position.X
                    local dz=w.destination.Z-w.root.Position.Z
                    local length=math.sqrt(dx*dx+dz*dz)
                    local direction=not w.atWaypoint and length>.25 and Vector3.new(dx/length,0,dz/length)or Vector3.new(0,0,0)
                    w.humanoid:Move(direction,false)
                end)
            end)
            if bound then h.motionService=service end
        end
        h.movementBackend=h.motionService and 'Render steering' or (h.controls and 'PlayerModule movement lock' or 'Humanoid MoveTo')
    end
    local function releaseMovement()
        if h.motionService then pcall(function()h.motionService:UnbindFromRenderStep(motionName)end);h.motionService=nil end
        if h.controls and h.restoreControls then pcall(function()h.controls:Enable()end)end
        h.controls=nil;h.restoreControls=nil;h.movementOwned=false
    end
    local function stopWalk()
        if h.pathConnection then h.pathConnection:Disconnect();h.pathConnection=nil end
        if h.walking then
            local w=h.walking;h.walking=nil
            pcall(function()w.humanoid:Move(Vector3.new(0,0,0),false)end)
            pcall(function()w.humanoid:MoveTo(w.root.Position)end)
        end
    end
    function h.cancel()
        if h.restoreWalkSpeed then h.restoreWalkSpeed()end
        if h.release then pcall(h.release);h.release=nil end
        if h.triggerConnection then h.triggerConnection:Disconnect();h.triggerConnection=nil end
        if h.holdConnection then h.holdConnection:Disconnect();h.holdConnection=nil end
        h.walkWatch=nil;h.currentChest=nil
        stopWalk();restoreSurface();releaseMovement()
    end
    checkWalkStuck=function()
        local watch=h.walkWatch
        if not watch or not watch.started or app.config.frenzyMovement~='Walk' then return end
        if player.Character~=watch.character or not watch.root.Parent then return end
        local pos=watch.root.Position
        local dx,dz=pos.X-watch.anchor.X,pos.Z-watch.anchor.Z
        if dx*dx+dz*dz>=2.25 then watch.anchor=pos;watch.progressAt=os.clock();return end
        if os.clock()-watch.progressAt<3.5 then return end
        h.walkWatch=nil;stopWalk()
        if h.currentChest then h.routeRetryAt[h.currentChest]=os.clock()+90 end
        h.pendingChest=nil;h.status='Stuck for 3.5s — teleporting to lobby';redraw()
        while app.requestBusy do checkF();task.wait(.05)end
        local remote=findRemote('Teleport')
        if not remote then h.walkRecoveryOutcome='Stuck recovery: Lobby teleport unavailable';error('__FRENZY_LOBBY_RECOVERY__',0)end
        checkF();app.requestBusy=true
        local values=table.pack(pcall(function()return remote:InvokeServer('Lobby')end))
        app.requestBusy=false;checkF()
        local rejected=not values[1]or values[2]==false or(type(values[2])=='table' and values[2].ok==false)
        h.walkRecoveryOutcome=rejected and 'Stuck recovery: Lobby teleport rejected — retrying later' or 'Lobby teleport requested after 3.5s stuck — old path cancelled'
        error('__FRENZY_LOBBY_RECOVERY__',0)
    end
    local function walkRoute(position,range,arrived,targetObject)
        local character,root,humanoid=body()
        if not root or not humanoid or humanoid.Health<=0 then return false end
        -- Path waypoints sit on the navigation surface; HumanoidRootPart is
        -- above it. Use planar progress and allow the standing-height offset.
        local standingHeight=4
        pcall(function()standingHeight=math.max(4,humanoid.HipHeight+root.Size.Y*.5+1)end)
        local function waypointDistance(point)
            local dx=point.X-root.Position.X
            local dz=point.Z-root.Position.Z
            local height=math.max(0,root.Position.Y-point.Y-standingHeight,point.Y-root.Position.Y-1.5)
            return math.sqrt(dx*dx+dz*dz)+height
        end
        local function reached()
            local distance=(root.Position-position).Magnitude
            if distance>range then return false end
            local ok,hit=pcall(function()
                local params=RaycastParams.new()
                params.FilterType=Enum.RaycastFilterType.Exclude
                params.FilterDescendantsInstances={character}
                return Workspace:Raycast(root.Position,position-root.Position,params)
            end)
            if not ok then return distance<=2 end
            if not hit then return true end
            if targetObject then
                local matched=false
                pcall(function()matched=hit.Instance==targetObject or hit.Instance:IsDescendantOf(targetObject)end)
                return matched
            end
            return (hit.Position-position).Magnitude<=1
        end
        local totalDeadline=os.clock()+90
        local stalls=0
        local offsets={{0,0},{1,0},{-1,0},{0,1},{0,-1},{.7,.7},{-.7,.7},{.7,-.7}}
        for attempt=1,8 do
            checkF();stopWalk()
            if (arrived and arrived())or reached()then return true end
            local pathStart=root.Position
            local ok,path=pcall(function()
                local p=game:GetService('PathfindingService'):CreatePath({AgentRadius=1.75,AgentHeight=5,AgentCanJump=true,WaypointSpacing=3})
                local offset=offsets[attempt];local radius=math.min(4,range*.65)
                local destination=attempt==1 and position or Vector3.new(position.X+offset[1]*radius,position.Y,position.Z+offset[2]*radius)
                p:ComputeAsync(pathStart,destination);return p
            end)
            checkF()
            local routeFresh=(root.Position-pathStart).Magnitude<=6
            if ok and path.Status==Enum.PathStatus.Success and routeFresh then
                local waypoints=path:GetWaypoints()
                local blockedAt
                if path.Blocked then h.pathConnection=path.Blocked:Connect(function(index)blockedAt=index end)end
                h.walking={root=root,humanoid=humanoid,character=character,targetObject=targetObject,route=waypoints,standingHeight=standingHeight}
                local replan=false
                for index,point in ipairs(waypoints)do
                    checkF()
                    if player.Character~=character or humanoid.Health<=0 or not root.Parent then stopWalk();return false end
                    if (arrived and arrived())or reached()then stopWalk();return true end
                    if blockedAt and blockedAt>=index then replan=true;break end
                    if point.Action==Enum.PathWaypointAction.Jump then requestJump(h.walking)end
                    if waypointDistance(point.Position)<=1.25 then continue end
                    local segmentStart=root.Position
                    local function waypointReached()
                        if waypointDistance(point.Position)<=1.5 then return true end
                        -- Crossing a waypoint counts as arrival; don't reverse back
                        -- to it after momentum or a long frame carries us past it.
                        local dx=point.Position.X-segmentStart.X
                        local dz=point.Position.Z-segmentStart.Z
                        local length2=dx*dx+dz*dz
                        if length2<.01 then return false end
                        local x=root.Position.X-segmentStart.X
                        local z=root.Position.Z-segmentStart.Z
                        if x*dx+z*dz<length2 then return false end
                        local cross=math.abs(x*dz-z*dx)/math.sqrt(length2)
                        local planar=math.sqrt((root.Position.X-point.Position.X)^2+(root.Position.Z-point.Position.Z)^2)
                        return cross<=1.75 and waypointDistance(point.Position)-planar<=.25
                    end
                    if h.walkWatch and not h.walkWatch.started then
                        h.walkWatch.started=true;h.walkWatch.anchor=root.Position;h.walkWatch.progressAt=os.clock()
                    end
                    h.walking.index=index
                    h.walking.atWaypoint=false
                    h.walking.reachedCheck=waypointReached
                    h.walking.destination=point.Position
                    -- Render steering and MoveTo must not issue competing movement.
                    if not h.motionService then humanoid:MoveTo(point.Position)end
                    local deadline,lastProgress=os.clock()+8,os.clock()
                    local recovered=false
                    local previous=waypointDistance(point.Position)
                    while not h.walking.atWaypoint and not waypointReached()do
                        sleep(.05)
                        if player.Character~=character or humanoid.Health<=0 or not root.Parent then stopWalk();return false end
                        if (arrived and arrived())or reached()then stopWalk();return true end
                        probeObstacle(h.walking)
                        local distance=waypointDistance(point.Position)
                        if distance<previous-.5 then lastProgress=os.clock();previous=distance end
                        if os.clock()-lastProgress>1 and not recovered then
                            h.status='Obstacle detected — jump recovery and path retry';redraw()
                            requestJump(h.walking)
                            if not h.motionService then humanoid:MoveTo(point.Position)end
                            recovered=true;lastProgress=os.clock()
                        elseif (blockedAt and blockedAt>=index)or os.clock()-lastProgress>1.5 or os.clock()>deadline then
                            replan=true;break
                        end
                        if os.clock()>totalDeadline then stopWalk();return false end
                    end
                    if replan then break end
                end
                stopWalk()
                if (arrived and arrived())or reached()then return true end
                if replan then
                    stalls=stalls+1
                    if stalls>=3 then h.status='Repeated obstruction — skipping this route for now';return false end
                end
                h.status='Path blocked — recalculating ('..attempt..'/8)'
            else
                h.status=not routeFresh and 'Position changed — discarding old waypoints' or ('No walkable path — recalculating ('..attempt..'/8)')
            end
            if os.clock()>totalDeadline then return false end
            redraw();sleep(.3)
        end
        stopWalk();return false
    end
    local function restoreWalkSpeed()
        local speed=h.speedSession;h.speedSession=nil
        if speed then pcall(function()speed.humanoid.WalkSpeed=speed.original end)end
    end
    h.restoreWalkSpeed=restoreWalkSpeed
    local function walk(position,range,arrived,targetObject)
        local character,root,humanoid=body()
        local speed
        if app.config.frenzyMovement=='Walk'and humanoid and type(humanoid.WalkSpeed)=='number'then
            restoreWalkSpeed();speed={humanoid=humanoid,original=humanoid.WalkSpeed};h.speedSession=speed;humanoid.WalkSpeed=65
        end
        if app.config.frenzyMovement=='Walk' and root then
            h.walkWatch={character=character,root=root,anchor=root.Position,progressAt=os.clock(),started=false}
        end
        local values=table.pack(pcall(walkRoute,position,range,arrived,targetObject))
        if speed and h.speedSession==speed then restoreWalkSpeed()end
        h.walkWatch=nil
        if not values[1]then error(values[2],0)end
        return values[2]
    end
    local function positionOf(obj)
        if obj:IsA('BasePart')then return obj.Position end
        if obj:IsA('Attachment')then return obj.WorldPosition end
        if obj:IsA('Model')then return obj:GetPivot().Position end
    end
    local function chest(prompt)
        if not prompt:IsDescendantOf(Workspace)then return nil,'removed' end
        local node=prompt.Parent
        local target,matched,excluded=nil,false,false
        local text=(tostring(prompt.ObjectText)..' '..tostring(prompt.ActionText)):lower()
        matched=text:find('chest',1,true)~=nil or text:find('rương',1,true)~=nil
        if text:find('group',1,true)then excluded=true end
        -- Same target selection as the standalone ESP that already finds the chests.
        while node and node~=Workspace do
            local name=node.Name:lower()
            if name:find('groupchest',1,true)or name:find('group chest',1,true)or name:find('treasure hunter',1,true)then excluded=true end
            local chestName=name:find('chest',1,true)~=nil
            if chestName then matched=true end
            if node:IsA('Model')and(not target or chestName)then target=node end
            if not target and node:IsA('BasePart')then target=node end
            node=node.Parent
        end
        if excluded or not matched then return nil,'other' end
        if not prompt.Enabled then return nil,'disabled' end
        if not target then return nil,'no part' end
        local part
        if target:IsA('BasePart')then part=target
        else part=target.PrimaryPart or target:FindFirstChildWhichIsA('BasePart',true)end
        -- Model pivots can be remote from the visible chest mesh. ESP uses the part.
        if not part then return nil,'no part' end
        local position=part.Position
        if app.config.frenzyMovement=='Underground (11)'then
            if prompt.Parent:IsA('Attachment')then position=prompt.Parent.WorldPosition
            elseif prompt.Parent:IsA('BasePart')then position=prompt.Parent.Position end
        end
        return position,nil,target
    end
    local historyFile=storage..'/frenzy_history.json'
    h.history={}
    local savedHistory=readJson(historyFile)
    if type(savedHistory)=='table' and savedHistory.version==1 and type(savedHistory.rows)=='table'then
        local slots={}
        for _,row in ipairs(savedHistory.rows)do
            if type(row)=='table' and type(row.slot)=='number' and row.slot%1==0 and not slots[row.slot]then
                local count=tonumber(row.confirmed)
                if count and(count~=count or count<0 or count>24 or count%1~=0)then count=nil end
                h.history[#h.history+1]={slot=row.slot,confirmed=count,observed=math.clamp(tonumber(row.observed)or 0,0,24)}
                slots[row.slot]=true
            end
        end
        table.sort(h.history,function(a,b)return a.slot>b.slot end)
        while #h.history>168 do table.remove(h.history)end
    end
    function h.recordHistory()
        if h.slot==nil then return end
        local row
        for _,entry in ipairs(h.history)do if entry.slot==h.slot then row=entry;break end end
        local created=not row
        if not row then row={slot=h.slot,observed=0};h.history[#h.history+1]=row end
        local oldCount,oldObserved=row.confirmed,row.observed
        if h.countSource~='unknown'and h.countSource~=nil then row.confirmed=h.count or 0 end
        row.observed=math.max(row.observed or 0,h.localCount or 0)
        table.sort(h.history,function(a,b)return a.slot>b.slot end)
        while #h.history>168 do table.remove(h.history)end
        if created or oldCount~=row.confirmed or oldObserved~=row.observed then
            h.historySaved=writeJson(historyFile,{version=1,rows=h.history})
        end
    end
    function h.historyTotals()
        local total,recent,unknown=0,0,0
        local now=clock()or 0
        for _,row in ipairs(h.history)do
            if row.confirmed~=nil then
                total=total+row.confirmed
                if row.slot*3600>now-12*3600 then recent=recent+row.confirmed end
            else unknown=unknown+1 end
        end
        return total,recent,unknown
    end
    local lastRead=-math.huge
    function h.acceptSnapshot(data,explicit)
        if type(data)~='table' then return false end
        local record=data.Frenzy or data.frenzy
        if type(record)~='table' and explicit then record=data end
        if type(record)~='table' then return false end
        local now=clock();local slot=now and h.schedule(now)
        if slot==nil then return false end
        local recordSlot=record.Slot or record.slot
        if recordSlot~=nil and recordSlot~=slot then return false end
        local count=tonumber(record.Count or record.count)
        if not count or count~=count or count<0 or count>24 or count%1~=0 then return false end
        if h.slot~=slot then h.slot=slot;h.count=0;h.localCount=0;h.serverCount=0;h.opened=setmetatable({},{__mode='k'})end
        h.serverCount=math.max(h.serverCount or 0,count)
        h.count=math.max(h.localCount or 0,h.serverCount)
        h.countSource=h.serverCount>=(h.localCount or 0)and 'server' or 'prompt'
        h.recordHistory()
        return true
    end
    local frenzyEvent=findRemote('FrenzyEvent')
    if frenzyEvent and frenzyEvent.OnClientEvent then track(frenzyEvent.OnClientEvent,function(kind,data)
        if kind=='State' then h.acceptSnapshot(data,true)end
    end)end
    local function sync(force)
        if not force and os.clock()-lastRead<1 then return false end
        if app.requestBusy then return false end
        local getter=findRemote('GetSnapshot');if not getter then return false end
        app.requestBusy=true;lastRead=os.clock()
        local values=table.pack(pcall(function()return getter:InvokeServer()end))
        app.requestBusy=false;checkF()
        if not values[1]then return false end
        for i=2,values.n do
            local data=values[i]
            if h.acceptSnapshot(data,false)then return true end
            if type(data)=='table' then
                for _,key in ipairs({'state','view','snapshot'})do
                    if h.acceptSnapshot(data[key],false)then return true end
                end
            end
        end
        return false
    end
    local indexed=false
    local lastFullScan=-math.huge
    local recoveryScanInterval=15
    local function scanPrompts(recoverMissing)
        if indexed and(not recoverMissing or os.clock()-lastFullScan<recoveryScanInterval)then return false end
        indexed=true;lastFullScan=os.clock()
        for _,obj in ipairs(Workspace:GetDescendants())do register(obj)end
        return true
    end
    local function nearbyChest(maxDistance)
        local _,root=body();if not root then return nil end
        for prompt in pairs(prompts)do
            local pos=chest(prompt)
            if pos and (not maxDistance or (root.Position-pos).Magnitude<maxDistance)then return pos end
        end
    end
    local function lobbyAnchor()
        for obj in pairs(lobbyAnchors)do
            local ancestor=obj
            while ancestor and ancestor~=Workspace do ancestor=ancestor.Parent end
            if ancestor~=Workspace or(obj.Name~='Treasure Hunter'and obj.Name~='LuckFountain')then
                lobbyAnchors[obj]=nil
            else
                -- Read the live position; streamed anchors can move without being re-added.
                local pos=positionOf(obj);if pos then return pos end
            end
        end
    end
    local function nearLobby()
        local _,root=body();if not root then return false end
        local anchor=lobbyAnchor()
        return (anchor and (root.Position-anchor).Magnitude<600)or nearbyChest(600)~=nil
    end
    local function returnToLobby()
        scanPrompts()
        local character,root=body()
        if not root then h.status='Waiting for character';return false end
        local proof=h.lobbyArrival
        if nearLobby()then
            h.lobbyArrival={character=character,position=root.Position,entryRevision=app.dungeon.entryRevision or 0}
            return true
        end
        if proof and proof.character==character and proof.entryRevision==(app.dungeon.entryRevision or 0)
            and(root.Position-proof.position).Magnitude<1200 then return true end
        h.lobbyArrival=nil
        local remote=findRemote('Teleport')
        if not remote then h.status='Game Lobby teleport unavailable — retrying later';return false end
        while app.requestBusy do sleep(.1)end
        checkF();app.requestBusy=true
        h.status='Teleporting to Lobby';redraw()
        local values=table.pack(pcall(function()return remote:InvokeServer('Lobby')end))
        app.requestBusy=false;checkF()
        local rejected=not values[1]or values[2]==false or(type(values[2])=='table'and values[2].ok==false)
        if rejected then h.status='Lobby teleport rejected — retrying later';return false end
        h.lobbyArrival={character=character,position=root.Position,entryRevision=app.dungeon.entryRevision or 0}
        local start=root.Position;local untilAt=os.clock()+10
        repeat
            sleep(.5);scanPrompts(true)
            if player.Character~=character then h.lobbyArrival=nil;return false end
            if nearLobby()or(root.Position-start).Magnitude>30 then
                h.lobbyArrival.position=root.Position
                return true
            end
        until os.clock()>untilAt
        -- The accepted request is not resent just because lobby geometry is still streaming.
        return true
    end
    local function waitForLobbyChests()
        h.status='In lobby — waiting for chest streaming';redraw()
        local _,root=body()
        if root then pcall(function()player:RequestStreamAroundAsync(root.Position,3)end)end
        checkF()
        local untilAt=os.clock()+25
        repeat
            if nearbyChest()then return true end
            scanPrompts(true)
            if nearbyChest()then return true end
            sleep(.5)
        until os.clock()>untilAt
        h.status='Lobby reached; no unopened chests streamed after 25s — retrying later'
        return false
    end
    local function claimChest(prompt,position,slot,target)
        local _,_,physicalChest=chest(prompt)
        local function stillHere(character)
            local _,root,humanoid=body()
            return player.Character==character and root and humanoid and humanoid.Health>0
                and (root.Position-position).Magnitude<=math.min(12,prompt.MaxActivationDistance or 14)
        end
        for attempt=1,3 do
            checkF();sync(true)
            if h.count>=target then return true end
            local before=h.count
            local character=player.Character
            if not stillHere(character)then
                local _,_,targetObject=chest(prompt)
                if app.config.frenzyMovement=='Underground (11)'then
                    if not belowChest(prompt,position)then return false,'cannot reach 11-stud depth within prompt range'end
                elseif not walk(position,math.min(6,prompt.MaxActivationDistance or 14),nil,targetObject)then return false,'cannot approach prompt' end
                character=player.Character
            end
            local focused=false;pcall(function()focused=UIS:GetFocusedTextBox()~=nil end)
            if focused then return false,'text input focused' end
            stopWalk();sleep(.25)
            if not stillHere(character)then return false,'character moved out of range' end
            local triggered=false
            local holdBegan=os.clock()
            if prompt.PromptButtonHoldBegan then
                h.holdConnection=prompt.PromptButtonHoldBegan:Connect(function(who)
                    if who==nil or who==player then holdBegan=os.clock()end
                end)
            end
            local triggerConnection
            if prompt.Triggered then
                triggerConnection=prompt.Triggered:Connect(function(who)
                    if who==nil or who==player then triggered=true end
                end)
                h.triggerConnection=triggerConnection
            end
            h.status='Holding E — chest '..(before+1)..' / '..target..' ('..attempt..'/3)';redraw()
            local held=false
            local direct=false
            local fire=env.fireproximityprompt or fireproximityprompt
            if type(fire)=='function' then
                local success,result=pcall(function()return fire(prompt,math.max(.5,tonumber(prompt.HoldDuration)or .5))end)
                direct=success and result~=false;held=direct
                if direct then h.promptBackend='Targeted prompt';h.status='Selected chest activated — waiting for claim receipt';redraw()end
            end
            if not held and attempt~=2 then held=pcall(function()
                local virtual=game:GetService('VirtualInputManager')
                h.release=function()virtual:SendKeyEvent(false,Enum.KeyCode.E,false,game)end
                local key=prompt.KeyboardKeyCode
                if key==nil or key==Enum.KeyCode.Unknown then key=Enum.KeyCode.E end
                h.release=function()virtual:SendKeyEvent(false,key,false,game)end
                virtual:SendKeyEvent(true,key,false,game)
            end)end
            if not held then
                if h.release then pcall(h.release);h.release=nil end
                h.release=function()prompt:InputHoldEnd()end
                held=pcall(function()prompt:InputHoldBegin()end)
            end
            if held and not direct then
                local required=math.max(1.5,tonumber(prompt.HoldDuration)or 0)+.35
                local holdLimit=os.clock()+math.max(5,required+3)
                repeat
                    checkF()
                    h.status='Holding E until prompt completes — '..string.format('%.1fs',os.clock()-holdBegan);redraw()
                    if os.clock()-holdBegan>=required and (triggered or h.count>before)then break end
                    sleep(.05)
                until os.clock()>=holdLimit
            end
            if h.holdConnection then h.holdConnection:Disconnect();h.holdConnection=nil end
            if h.release then pcall(h.release);h.release=nil end
            local untilAt=os.clock()+8
            local closedAt
            local confirmed=false
            repeat
                sync(true)
                if h.count>before then confirmed=true;break end
                local alive=prompt:IsDescendantOf(Workspace)
                local closed=not alive or not prompt.Enabled
                -- Disabled during input is not a reward receipt. For the visual
                -- fallback requires trigger plus closure, or explicit-target removal.
                if held and (triggered or (direct and not alive))and stillHere(character)and closed then
                    closedAt=closedAt or os.clock()
                    if os.clock()-closedAt>=1.5 then confirmed=true;break end
                else closedAt=nil end
                h.status='Waiting for chest claim confirmation ('..attempt..'/3)';redraw()
                sleep(.25)
            until os.clock()>untilAt
            if triggerConnection then triggerConnection:Disconnect();h.triggerConnection=nil end
            if confirmed then
                h.opened[prompt]=slot
                if physicalChest then h.opened[physicalChest]=slot end
                if h.count<=before then
                    h.localCount=math.max(h.localCount or 0,before)+1
                    h.count=math.max(h.localCount,h.serverCount or 0);h.countSource='prompt'
                else h.localCount=math.max(h.localCount or 0,h.count)end
                return true
            end
            h.status='Claim not confirmed — retrying this same chest';redraw()
            sleep(.5)
        end
        if app.config.frenzyMovement=='Underground (11)'then
            h.retryAfter=os.clock()+60
            return false,'no claim acknowledgement from 11-stud depth'
        end
        return false,'claim not confirmed after 3 holds'
    end
    local function collect(slot,wave,target)
        sync(true) -- Count is optional: visible chest prompts can confirm opening too.
        if h.count>=target then return end
        h.active=true;h.status='Waiting for Dungeon movement to finish'
        local deadline=os.clock()+15
        -- Existing fights can finish; no new Dungeon movement while active.
        while app.requestBusy do sleep(.1);if os.clock()>deadline then return end end
        h.acquireMovement()
        app.dungeon.needsReenter=true
        if not returnToLobby()then return end
        if not waitForLobbyChests()then return end
        local untilAt=os.clock()+240
        local failures=setmetatable({},{__mode='k'})
        local disabledWait
        while h.count<target and os.clock()<untilAt do
            checkF()
            local _,root=body();if not root then h.status='Waiting for character';return end
            local best,position,nearest,bestTarget
            local filtered={opened=0,disabled=0,noPart=0,failed=0,eligible=0}
            for prompt in pairs(prompts)do
                if not prompt:IsDescendantOf(Workspace)then prompts[prompt]=nil
                else
                    local pos,reason,targetObject=chest(prompt)
                    if reason=='disabled'then filtered.disabled=filtered.disabled+1
                    elseif reason=='no part'then filtered.noPart=filtered.noPart+1
                    elseif pos then
                        if h.opened[prompt]==slot or h.opened[targetObject]==slot then filtered.opened=filtered.opened+1
                        elseif failures[prompt]or (app.config.frenzyMovement=='Walk'and os.clock()<(h.routeRetryAt[prompt]or 0))then
                            filtered.failed=filtered.failed+1
                            local retry=h.routeRetryAt[prompt]
                            if retry and retry>os.clock()then h.retryAfter=math.min(h.retryAfter or retry,retry)end
                        else
                            filtered.eligible=filtered.eligible+1
                            local d=(root.Position-pos).Magnitude
                            if prompt==h.pendingChest or ((best==nil or best~=h.pendingChest)and (not nearest or d<nearest))then best=prompt;position=pos;nearest=d;bestTarget=targetObject end
                        end
                    end
                end
            end
            h.scanState=filtered
            if not best then
                -- DescendantAdded handles normal discovery; recover missed streaming events only.
                if scanPrompts(true)then continue end
                if filtered.disabled>0 then
                    disabledWait=disabledWait or os.clock()
                    if os.clock()-disabledWait<7 then
                        h.status='Waiting for chest prompts to finish loading';redraw();sleep(.5);continue
                    end
                end
                h.status='No eligible chest: '..filtered.opened..' already opened, '..filtered.disabled..' disabled, '..filtered.failed..' unreachable, '..filtered.noPart..' missing part — Dungeon resumes'
                return
            end
            disabledWait=nil
            h.currentChest=best
            h.status='Walking to chest '..(h.count+1)..' / '..target
            local approached
            if app.config.frenzyMovement=='Underground (11)'then approached=belowChest(best,position)
            else approached=walk(position,math.min(6,best.MaxActivationDistance or 14),nil,bestTarget)end
            if not approached then
                failures[best]=true;h.routeRetryAt[best]=os.clock()+90
                h.status='Route blocked after recovery — trying another reachable chest';redraw()
            else
                local claimed,reason=claimChest(best,position,slot,target)
                if not claimed then
                    -- Do not silently skip an unclaimed chest or count a failed hold.
                    h.status='Chest claim unresolved: '..tostring(reason)..' — collector paused for retry'
                    h.pendingChest=best
                    return
                end
                h.pendingChest=nil
            end
            sync(false);redraw()
        end
        h.status=h.count>=target and ('Opened '..h.count..' / '..target..(h.countSource=='prompt' and ' (prompt confirmed)' or '')..' — Dungeon resumes')or'Collection window ended — Dungeon resumes'
    end
    function h.tick()
        if not app.alive or h.worker then return end
        if app.burrow.enabled then h.status='Paused — underground visibility test';return end
        if not app.config.autoFrenzy then h.status='Off';return end
        if type(game.PrivateServerId)=='string' and game.PrivateServerId~='' then h.status='Treasure Frenzy needs a public server';return end
        local now=clock();local slot,wave,target
        if now then slot,wave,target=h.schedule(now)end
        if not slot then h.status=now and now%3600<600 and app.config.frenzyTiming=='After xx:10' and 'Waiting for xx:10 lobby collection' or 'Waiting for next Treasure Frenzy';return end
        if h.wave~=wave or h.slot~=slot then h.nextTry=0;h.wave=wave end
        if os.clock()<h.nextTry then return end
        if h.slot~=slot then h.slot=slot;h.count=0;h.localCount=0;h.serverCount=0;h.countSource=nil;h.opened=setmetatable({},{__mode='k'})end
        if h.count>=24 then h.status='Collected 24/24 — waiting for next hourly Frenzy';return end
        if h.count>=target then h.status='Collected '..h.count..' — waiting for next chest wave';return end
        h.worker=true
        local ok,err=pcall(collect,slot,wave,target)
        h.recordHistory()
        h.cancel();h.active=false;h.worker=false;h.nextTry=math.max(os.clock()+20,h.retryAfter or 0);h.retryAfter=nil
        if not ok then
            h.status=tostring(err)=='__FRENZY_COMPLETE__' and 'Collected 24/24 — waiting for next hourly Frenzy' or tostring(err)=='__FRENZY_LOBBY_RECOVERY__' and h.walkRecoveryOutcome or tostring(err)=='__FRENZY_STOP__' and (app.config.autoFrenzy and 'Frenzy closed — Dungeon resumes' or 'Off') or ('Chest collection: '..tostring(err))
        end
        redraw()
    end
    function h.monitor()
        if not app.alive or h.monitorPending then return end
        -- Own both the running tick and its next timer. Extra calls cannot
        -- create another self-repeating chain, even while collection yields.
        h.monitorPending=true
        h.tick();redraw()
        if app.alive then task.delay(1,function()
            h.monitorPending=false
            if app.alive then h.monitor()end
        end)else h.monitorPending=false end
    end
end

local function stopController(ctx)
    local mode=ctx==app.rush and 'rush' or ctx==app.hunt and 'hunt' or ctx==app.hardcore and 'hardcore' or ctx==app.climb and 'climb' or (ctx==app.story and 'story' or (ctx==app.dungeon and 'dungeon' or 'draft'))
    app.config[mode..'Enabled']=false;app.config.savedModeSelection=true
    ctx.enabled=false
    if ctx==app.dungeon then app.cancelDungeonWalk()end
    ctx.status=ctx.worker and 'Stopping — current server fight continues' or 'Stopped'
end
function app.stop(mode)
    if mode=='ex'then app.stopEx();return end
    if not mode then app.stopEx()end
    if mode=='draft' then stopController(app)
    elseif mode=='climb' then stopController(app.climb)
    elseif mode=='story' then stopController(app.story)
    elseif mode=='dungeon' then stopController(app.dungeon)
    elseif mode=='rush' then stopController(app.rush)
    elseif mode=='hunt' then stopController(app.hunt)
    elseif mode=='hardcore' then stopController(app.hardcore)
    else if app.setBurrow then app.setBurrow(false)end;app.config.autoFrenzy=false;if app.frenzy.cancel then app.frenzy.cancel()end;stopController(app);stopController(app.climb);stopController(app.story);stopController(app.dungeon);stopController(app.hardcore);stopController(app.hunt);stopController(app.rush) end
    redraw()
end
function app.start(mode)
    if mode=='ex'then app.startEx();return end
    if mode~='draft' and mode~='climb' and mode~='story' and mode~='dungeon' and mode~='hardcore' and mode~='hunt' and mode~='rush' then mode=app.config.mode end
    local ctx=mode=='rush' and app.rush or mode=='hunt' and app.hunt or mode=='hardcore' and app.hardcore or mode=='climb' and app.climb or (mode=='story' and app.story or (mode=='dungeon' and app.dungeon or app))
    if not app.alive or ctx.worker then return end
    app.config.mode=mode -- Auto Load preference only; never selects the live worker.
    app.config[mode..'Enabled']=true;app.config.savedModeSelection=true
    ctx.stopReason=nil;ctx.lastError=nil
    ctx.enabled=true;ctx.worker=true
    task.spawn(function()
        local thread=coroutine.running()
        workerContexts[thread]=ctx
        local ok,err=pcall(mode=='rush' and runRushLoop or mode=='hunt' and runHuntLoop or mode=='hardcore' and runHardcoreLoop or mode=='climb' and runClimbLoop or (mode=='story' and runStoryLoop or (mode=='dungeon' and runDungeonLoop or runLoop)))
        if ctx==app.dungeon then app.cancelDungeonWalk()end
        if ctx==app.rush then ctx.inFlight=false;ctx.busy=false end
        if ctx==app.hardcore then ctx.ready=false;ctx.busy=false;ctx.inFlightRaid=nil;ctx.inFlightSlot=nil end
        ctx.enabled=false;ctx.worker=false
        if not ok and tostring(err)~='__STOP__' then
            ctx.lastError=tostring(err)
            setStatus('ERROR: '..ctx.lastError)
        else setStatus(ctx.stopReason or 'Stopped') end
        workerContexts[thread]=nil
    end)
end

function app.restoreSavedModes()
    if not app.config.savedModeSelection then return end
    local modes={}
    for _,mode in ipairs({'story','dungeon','hardcore','hunt','rush','ex'}) do modes[mode]=app.config[mode..'Enabled']==true end
    for _,mode in ipairs({'story','dungeon','hardcore','hunt','rush','ex'}) do if modes[mode] then app.start(mode) end end
end

-- Native renderer styled from the supplied hub reference.
-- Appearance is independent of the gameplay controllers above.
local UILibrary=(function()
-- Shared local renderer; no external UI library is downloaded.
local Library={Version=1}
function Library.Create(ctx)
local profile=ctx.profile
local repaintControls=function() end
local playerGui=ctx.playerGui
local state=ctx.state
if type(state.__animeUiDestroy)=='function' then state.__animeUiDestroy() end
local flags=ctx.flags
local Workspace=ctx.Workspace
local UIS=ctx.UIS
local boss=ctx.boss
local setFlag=ctx.setFlag
local saveAppearance=ctx.saveAppearance or function() end
local lifecycle={alive=true,connections={},tweens=setmetatable({}, {__mode='k'})}
local TweenService=ctx.TweenService
if not TweenService then pcall(function() TweenService=game:GetService('TweenService') end) end
local function trackUI(connection)
    lifecycle.connections[connection]=true
    state.connections=state.connections or {}
    state.connections[#state.connections+1]=connection
    return connection
end
local function disconnectUI(connection)
    if not connection then return end
    pcall(function() connection:Disconnect() end)
    lifecycle.connections[connection]=nil
    for index=#(state.connections or {}),1,-1 do
        if state.connections[index]==connection then table.remove(state.connections,index) end
    end
end
local function animate(obj,properties,duration)
    if not lifecycle.alive or not obj.Parent then return end
    local previous=lifecycle.tweens[obj]
    if previous then previous:Cancel() end
    if not TweenService or type(TweenService.Create)~='function' then for key,value in pairs(properties) do obj[key]=value end;return end
    local tween=TweenService:Create(obj,TweenInfo.new(duration or .16,Enum.EasingStyle.Quint,Enum.EasingDirection.Out),properties)
    lifecycle.tweens[obj]=tween
    local connection
    connection=tween.Completed:Connect(function()
        connection:Disconnect()
        if lifecycle.tweens[obj]==tween then lifecycle.tweens[obj]=nil end
    end)
    tween:Play()
end
local window={width=805,height=565,x=.5,y=.5,compact=false,minimized=false,visible=true}
local applyResponsiveLayout=function() end
local openSizeMenu=function()end
local cancelInteraction=function() end
local notify=function() end
local tooltip=function() end
local responsiveRows={}
local themes={
    Midnight={bg='071522',side='091D2B',panel='0C2634',row='102F3E',text='EAFBFF',muted='88A8B8',accent='42DDEB',line='2D6274',selected='104B59',selectedText='D8FFFF',mint='53E1B0',gold='FFD47A',rose='FFA4BE',violet='C1AAFF'},
    Ocean={bg='08182B',side='0B2036',panel='0E2B42',row='12364D',text='EAF8FF',muted='8DADC6',accent='65C9FF',line='315A7A',selected='17465F',selectedText='DEF6FF',mint='53E1B0',gold='FFD47A',rose='FFA4BE',violet='C1AAFF'},
    Emerald={bg='071C23',side='09252D',panel='0B3036',row='103B3F',text='EAFFF8',muted='8AB7AE',accent='35DCB2',line='2C6663',selected='104F4A',selectedText='D5FFF1',mint='68E9B6',gold='FFD47A',rose='FFA4BE',violet='C1AAFF'},
    Violet={bg='151224',side='1D1931',panel='26203D',row='30294A',text='F5EFFF',muted='AAA0C4',accent='B49CFF',line='574B7C',selected='443364',selectedText='F4EAFF',mint='68E9B6',gold='FFD47A',rose='FFA4BE',violet='CBB5FF'},
    Rose={bg='211421',side='2B1C2B',panel='352236',row='402B42',text='FFF0F7',muted='BEA0B4',accent='F19EC3',line='735068',selected='58364F',selectedText='FFF0F8',mint='68E9B6',gold='FFD47A',rose='FFB3CC',violet='CBB5FF'},
    Light={bg='EDF5F7',side='E4EFF2',panel='F9FDFF',row='DDECF0',text='17333E',muted='526F7A',accent='0B7B8D',line='A3C4CE',selected='C9E8EA',selectedText='14566A',mint='197C61',gold='8D650B',rose='A74570',violet='7753A7'},
}
local function rgb(hex)
    return Color3.fromRGB(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16))
end
local themeColors={}
local skinned=setmetatable({}, {__mode='k'})
local surfaces=setmetatable({}, {__mode='k'})
local transparency=-1
local updateTransparencyLabel=function() end
local function transparencyValue()
    local value=tonumber(flags.AO_UI_Transparency) or 15
    if value~=value then value=15 end
    return math.clamp(value,0,65)/100*.3
end
local function applyTransparency()
    local value=transparencyValue()
    if value==transparency then return end
    transparency=value
    for obj,base in pairs(surfaces) do
        if obj.Parent then obj.BackgroundTransparency=base+(1-base)*value end
    end
    updateTransparencyLabel(value)
end
local function color(role)
    if role=='carry' then return rgb(flags.AO_UI_Theme=='Light' and '9B6500' or 'FFD479') end
    if role=='support' then return rgb(flags.AO_UI_Theme=='Light' and '087B72' or '6AE3CC') end
    return themeColors[role] or Color3.fromRGB(255,255,255)
end
local function skin(obj,property,role)
    skinned[obj]=skinned[obj] or {}
    skinned[obj][property]=role
    obj[property]=color(role)
    return obj
end
local function make(class,parent,props)
    local obj=Instance.new(class)
    for key,value in pairs(props or {}) do obj[key]=value end
    obj.Parent=parent
    if obj:IsA('GuiObject') then obj.Selectable=false end
    if obj:IsA('GuiObject') and obj.BackgroundTransparency<1 then
        local base=obj.BackgroundTransparency
        surfaces[obj]=base
        obj.BackgroundTransparency=base+(1-base)*transparencyValue()
    end
    return obj
end
local function corner(obj,size)
    make('UICorner',obj,{CornerRadius=UDim.new(0,size or 9)})
end
local function stroke(obj)
    local s=make('UIStroke',obj,{Thickness=1,Transparency=0.38})
    skin(s,'Color','line')
end
local textGradients=setmetatable({}, {__mode='k'})
local function gradientText(label,bright)
    -- Static themed ink keeps the reference's typography readable and avoids animated text.
    skin(label,'TextColor3',bright and 'selectedText'or'text')
end

local function newText(parent,label,size,bold)
    local l=make('TextLabel',parent,{
        BackgroundTransparency=1,Text=tostring(label),
        Font=bold and Enum.Font.BuilderSansBold or Enum.Font.BuilderSans,
        TextSize=size or 14,TextXAlignment=Enum.TextXAlignment.Left,
        TextTruncate=Enum.TextTruncate.AtEnd,BorderSizePixel=0,
    })
    skin(l,'TextColor3',bold and 'text' or 'muted')
    if bold and (size or 13)>=16 then gradientText(l) end
    return l
end
local function uiButton(parent,caption,size)
    local b=make('TextButton',parent,{
        Text=caption,Size=size or UDim2.fromOffset(120,28),
        BackgroundTransparency=0,BorderSizePixel=0,
        Font=Enum.Font.BuilderSansMedium,TextSize=12,AutoButtonColor=true,
        TextTruncate=Enum.TextTruncate.AtEnd,
    })
    corner(b,8)
    skin(b,'BackgroundColor3','row')
    skin(b,'TextColor3','text')
    local outline=make('UIStroke',b,{Name='ButtonOutline',Thickness=1,Transparency=.74})
    skin(outline,'Color','accent')
    b.MouseEnter:Connect(function() animate(outline,{Transparency=.45},.12) end)
    b.MouseLeave:Connect(function() animate(outline,{Transparency=.74},.16) end)
    b.MouseButton1Down:Connect(function() animate(outline,{Transparency=.1},.07) end)
    b.MouseButton1Up:Connect(function() animate(outline,{Transparency=.45},.1) end)
    return b
end

-- Optional native vector icons for the existing Library.Create scope.
-- Requires make(), skin(), UDim2 and Vector2 already used by the library.
-- No image downloads, custom fonts, RenderStepped connection or animation.
-- Keep a tab's Text empty and place its caption in a separate TextLabel;
-- avoid UIPadding on the tab because it offsets these child coordinates too.
local function vortexIcon(parent,kind,size,role)
    local edge=size or 18
    local host=make('Frame',parent,{Name='NavIcon',BackgroundTransparency=1,
        Size=UDim2.fromOffset(edge,edge),Active=false})
    local paths={
        Boss={{3,7,7,11,12,3,17,11,21,7,19,20,5,20,3,7},{5,16,19,16}},
        Dungeon={{6,3,6,21,18,21,18,3,6,3},{10,21,10,15,14,15,14,21},{9,7,9,9},{15,7,15,9}},
        EX={{14,2,4,14,11,14,9,22,20,9,13,9,14,2}},
        ['Boss Rush']={{2,7,12,7,12,3,20,10,12,17,12,13,2,13},{19,16,22,16,22,20,16,20}},
        ['Divinity Tower']={{6,3,18,3,16,8,8,8,6,3},{8,8,16,16,18,21,6,21,8,16,16,8}},
        Frenzy={{3,8,3,20,21,20,21,8,3,8},{3,8,6,3,18,3,21,8},{3,12,21,12},{11,10,13,10,13,15,11,15,11,10}},
        Hardcore={{12,2,21,6,19,16,12,22,5,16,3,6,12,2},{8,16,16,8},{8,8,16,16}},
        Hunt={{12,4,20,12,12,20,4,12,12,4},{12,1,12,7},{12,17,12,23},{1,12,7,12},{17,12,23,12}},
        Config={{3,6,10,6,12,9,21,9,21,21,3,21,3,6},{3,12,21,12}},
        Settings={{9,3,15,3,21,9,21,15,15,21,9,21,3,15,3,9,9,3},{12,8,16,12,12,16,8,12,12,8}},
    }
    for _,path in ipairs(paths[kind]or paths.Config)do
        for index=1,#path-2,2 do
            local x1,y1,x2,y2=path[index],path[index+1],path[index+2],path[index+3]
            local dx,dy=x2-x1,y2-y1
            local line=make('Frame',host,{Name='VectorStroke',BorderSizePixel=0,Active=false,
                AnchorPoint=Vector2.new(.5,.5),
                Position=UDim2.fromOffset((x1+x2)*edge/48,(y1+y2)*edge/48),
                Size=UDim2.fromOffset(math.sqrt(dx*dx+dy*dy)*edge/24,1.5),
                Rotation=math.deg(math.atan2(dy,dx)),
            })
            skin(line,'BackgroundColor3',role or'muted')
        end
    end
    return host
end

local root=make('ScreenGui',playerGui,{
    Name='AnimeDuelScript',ResetOnSpawn=false,IgnoreGuiInset=true,
    ZIndexBehavior=Enum.ZIndexBehavior.Sibling,DisplayOrder=9900,
})
state.gui=root
local main=make('Frame',root,{
    Name='Window',Active=false,ClipsDescendants=true,
    Size=UDim2.fromOffset(805,565),Position=UDim2.new(.5,-402,.5,-282),
    BorderSizePixel=0,BackgroundTransparency=0,
})
local shadow=make('Frame',root,{Name='WindowShadow',BorderSizePixel=0,Active=false,
    BackgroundColor3=Color3.fromRGB(0,0,0),BackgroundTransparency=.78,ZIndex=1})
corner(shadow,20)
main.ZIndex=2
corner(main,18)
skin(main,'BackgroundColor3','bg')
stroke(main)
local artwork=make('ImageLabel',main,{Name='ThemeArtwork',BackgroundTransparency=1,Size=UDim2.fromScale(1,1),
    Image=state.gameIcon or '',ImageTransparency=.96,ScaleType=Enum.ScaleType.Crop,Active=false,Visible=false})
corner(artwork,18)
local wash=make('Frame',main,{Name='ThemeWash',Size=UDim2.fromScale(1,1),BorderSizePixel=0,BackgroundTransparency=.88,Active=false})
corner(wash,18);skin(wash,'BackgroundColor3','bg')
local washGradient=make('UIGradient',wash,{Rotation=30})

local accentLine=make('Frame',main,{
    Position=UDim2.fromOffset(18,0),Size=UDim2.new(1,-36,0,2),BorderSizePixel=0,
})
skin(accentLine,'BackgroundColor3','accent')
accentLine.Visible=true
make('UIGradient',accentLine,{Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(31,112,145)),ColorSequenceKeypoint.new(.5,Color3.fromRGB(66,221,235)),ColorSequenceKeypoint.new(1,Color3.fromRGB(40,202,159))})})
local scale=make('UIScale',main,{Scale=1})
local function viewport()
    local camera=Workspace.CurrentCamera
    return camera and camera.ViewportSize or Vector2.new(1280,720)
end
local function readGeometry()
    local function number(key,fallback,low,high)
        local value=tonumber(flags[key])
        if not value or value~=value or value==math.huge or value==-math.huge then return fallback end
        return math.clamp(value,low,high)
    end
    window.width=number('AO_UI_WindowW',805,600,1200)
    window.height=number('AO_UI_WindowH',565,420,1000)
    local zoom=number('AO_UI_WindowScale',0,0,125)
    window.scalePercent=zoom==0 and 0 or math.clamp(math.floor(zoom),55,125)
    window.x=number('AO_UI_WindowX',.5,0,1)
    window.y=number('AO_UI_WindowY',.5,0,1)
    if tonumber(flags.AO_UI_WindowX)==-1 then window.x=.5 end
    if tonumber(flags.AO_UI_WindowY)==-1 then window.y=.5 end
end
local function sizeForDevice()
    local view=viewport()
    window.compact=view.X<680
    local width=window.compact and math.min(window.width,math.max(240,view.X-16)) or window.width
    local height=window.compact and math.min(window.height,math.max(260,view.Y-16)) or window.height
    window.shownWidth=width;window.shownHeight=height
    local fit=math.min(math.max(.01,(view.X-16)/width),math.max(.01,(view.Y-16)/height))
    window.zoom=window.scalePercent==0 and(UIS.TouchEnabled and .8 or 1)or window.scalePercent/100
    scale.Scale=math.min(fit,math.min(1,fit)*window.zoom)
    local actualHeight=window.minimized and 48 or height
    main.Size=UDim2.fromOffset(width,actualHeight)
    main.Position=UDim2.fromOffset(math.max(0,view.X-width*scale.Scale)*window.x,
        math.max(0,view.Y-actualHeight*scale.Scale)*window.y)
    shadow.Position=UDim2.fromOffset(main.Position.X.Offset+4,main.Position.Y.Offset+7)
    shadow.Size=UDim2.fromOffset(width*scale.Scale,actualHeight*scale.Scale)
    applyResponsiveLayout()
    if window.reflowOverlays then window.reflowOverlays() end
end
local function saveGeometry()
    flags.AO_UI_WindowScale=window.scalePercent
    flags.AO_UI_WindowW=window.width;flags.AO_UI_WindowH=window.height
    flags.AO_UI_WindowX=window.x;flags.AO_UI_WindowY=window.y
    saveAppearance()
end
local cameraConnection
local function bindCamera()
    disconnectUI(cameraConnection)
    local camera=Workspace.CurrentCamera
    cameraConnection=camera and trackUI(camera:GetPropertyChangedSignal('ViewportSize'):Connect(function()
        cancelInteraction();sizeForDevice()
    end)) or nil
    cancelInteraction();sizeForDevice()
end
readGeometry()
bindCamera()
trackUI(Workspace:GetPropertyChangedSignal('CurrentCamera'):Connect(bindCamera))
local header=make('Frame',main,{
    Name='WindowHeader',Size=UDim2.new(1,0,0,48),BackgroundTransparency=1,
})
local headerRule=make('Frame',header,{Position=UDim2.new(0,16,1,-1),Size=UDim2.new(1,-32,0,1),
    BackgroundTransparency=.5,BorderSizePixel=0})
skin(headerRule,'BackgroundColor3','line')
local iconTile=make('Frame',header,{
    Position=UDim2.fromOffset(12,8),Size=UDim2.fromOffset(32,32),BorderSizePixel=0,
})
corner(iconTile,10)
skin(iconTile,'BackgroundColor3','accent')
local gameIconImage=make('ImageLabel',iconTile,{Name='GameIcon',BackgroundTransparency=1,Size=UDim2.fromScale(1,1),Image=state.gameIcon or '',ScaleType=Enum.ScaleType.Crop})
corner(gameIconImage,10)
local bigTitle=newText(header,'ANIME DUEL',16,true)
bigTitle.Position=UDim2.fromOffset(54,6)
bigTitle.Size=UDim2.fromOffset(220,19)
local smallTitle=newText(header,'V20',10,false)
smallTitle.Position=UDim2.fromOffset(54,27)
smallTitle.Size=UDim2.fromOffset(32,14)
smallTitle.BackgroundTransparency=.08;smallTitle.BorderSizePixel=0
smallTitle.TextXAlignment=Enum.TextXAlignment.Center
corner(smallTitle,4);skin(smallTitle,'BackgroundColor3','selected');skin(smallTitle,'TextColor3','accent')
local performanceStats=newText(header,'FPS: -- | Ping: --',10,false)
performanceStats.Name='PerformanceStats'
performanceStats.Position=UDim2.fromOffset(94,27)
performanceStats.Size=UDim2.new(1,-218,0,14)
performanceStats.TextTruncate=Enum.TextTruncate.AtEnd
-- One lightweight frame counter. Ping reads local engine statistics, never a remote.
do
    local ok,service=pcall(function()return game:GetService('RunService')end)
    local statsOK,stats=pcall(function()return game:GetService('Stats')end)
    local frames,elapsed=0,0
    local renderSignal=ok and service and service.RenderStepped
    local signal=renderSignal or(ok and service and service.Heartbeat)
    local function pingMilliseconds()
        local success,value=pcall(function()return statsOK and stats.Network.ServerStatsItem['Data Ping']:GetValue()end)
        if success and type(value)=='number'and value==value and value>=0 and value<math.huge then return value end
        success,value=pcall(function()return player:GetNetworkPing()*2000 end)
        if success and type(value)=='number'and value==value and value>=0 and value<math.huge then return value end
    end
    if signal then trackUI(signal:Connect(function(dt)
        if not lifecycle.alive then return end
        dt=tonumber(dt)
        if not dt or dt~=dt or dt<=0 or dt==math.huge then return end
        frames=frames+1;elapsed=elapsed+dt
        if elapsed<1 then return end
        local fps=renderSignal and math.floor(frames/elapsed+.5)or nil
        frames=0;elapsed=0
        if not root.Enabled then return end
        local ping=pingMilliseconds()
        performanceStats.Text=(fps and (fps..' FPS')or'FPS: N/A')..' | '..(ping and (math.floor(ping+.5)..' ms')or'Ping: N/A')
    end))else performanceStats.Text='FPS: N/A | Ping: N/A'end
end
local sessionBadge=newText(header,'● READY',11,true)
sessionBadge.Position=UDim2.new(1,-230,0,13)
sessionBadge.Size=UDim2.fromOffset(105,22)
sessionBadge.TextXAlignment=Enum.TextXAlignment.Center
sessionBadge.BackgroundTransparency=.08
corner(sessionBadge,7);skin(sessionBadge,'BackgroundColor3','selected');skin(sessionBadge,'TextColor3','mint')
do
    local sizeShortcut=uiButton(header,'Size',UDim2.fromOffset(38,26))
    sizeShortcut.Name='WindowSizeButton';sizeShortcut.Position=UDim2.new(1,-114,0,11)
    trackUI(sizeShortcut.Activated:Connect(function()openSizeMenu(sizeShortcut)end))
end
local hide=uiButton(header,'—',UDim2.fromOffset(28,26))
hide.Position=UDim2.new(1,-70,0,11)
local dismiss=uiButton(header,'×',UDim2.fromOffset(28,26))
dismiss.Position=UDim2.new(1,-38,0,11)
skin(dismiss,'TextColor3','rose')

local sidebar=make('ScrollingFrame',main,{Name='Sidebar',
    CanvasSize=UDim2.fromOffset(0,0),AutomaticCanvasSize=Enum.AutomaticSize.X,ScrollBarThickness=0,BackgroundTransparency=.12,
    Position=UDim2.fromOffset(0,48),Size=UDim2.new(1,0,0,40),BorderSizePixel=0,
})
skin(sidebar,'BackgroundColor3','side')
local divider=make('Frame',main,{
    Position=UDim2.fromOffset(12,88),Size=UDim2.new(1,-24,0,1),BorderSizePixel=0,
})
skin(divider,'BackgroundColor3','line')
local navLayout=make('UIListLayout',sidebar,{
    Padding=UDim.new(0,4),FillDirection=Enum.FillDirection.Horizontal,
    HorizontalAlignment=Enum.HorizontalAlignment.Left,
    SortOrder=Enum.SortOrder.LayoutOrder,
})
local navPadding=make('UIPadding',sidebar,{PaddingTop=UDim.new(0,4),PaddingBottom=UDim.new(0,4),PaddingLeft=UDim.new(0,8),PaddingRight=UDim.new(0,8)})
local body=make('Frame',main,{
    Name='WindowBody',Position=UDim2.fromOffset(0,89),Size=UDim2.new(1,0,1,-113),
    BackgroundTransparency=1,ClipsDescendants=true,
})
local selectedTab='Boss'
local navButtons={}
local tabPages={}
local tabNames={'Boss','Dungeon','EX','Boss Rush','Divinity Tower','Frenzy','Hardcore','Hunt','Config','Settings'}
for i,name in ipairs(tabNames) do
    local tab=uiButton(sidebar,'',UDim2.fromOffset(#name*6+48,32))
    tab.Name='Nav'..name
    local caption=newText(tab,name,12,true)
    caption.Name='NavCaption';caption.Position=UDim2.fromOffset(32,0);caption.Size=UDim2.new(1,-38,1,0)
    local icon=vortexIcon(tab,name,17,'muted');icon.Position=UDim2.new(0,8,.5,-8.5)
    local marker=make('Frame',tab,{Name='SelectedMarker',Position=UDim2.new(0,12,1,-2),Size=UDim2.new(1,-24,0,1),BorderSizePixel=0,Visible=false})
    local edge=make('UIStroke',tab,{Name='NavOutline',Thickness=1,Transparency=1})
    skin(edge,'Color','accent')
    surfaces[tab]=nil
    corner(marker,3);skin(marker,'BackgroundColor3','accent')
    tab.LayoutOrder=i
    navButtons[name]=tab
    local page=make('ScrollingFrame',body,{
        Name=name,Position=UDim2.fromOffset(0,0),Size=UDim2.fromScale(1,1),
        BackgroundTransparency=1,BorderSizePixel=0,Visible=name==selectedTab,
        CanvasSize=UDim2.fromOffset(0,0),AutomaticCanvasSize=Enum.AutomaticSize.Y,
        ScrollBarThickness=4,ScrollBarImageTransparency=.25,
    })
    skin(page,'ScrollBarImageColor3','accent')
    make('UIPadding',page,{
        PaddingTop=UDim.new(0,8),PaddingBottom=UDim.new(0,12),
        PaddingLeft=UDim.new(0,10),PaddingRight=UDim.new(0,10),
    })
    make('UIListLayout',page,{
        Padding=UDim.new(0,7),SortOrder=Enum.SortOrder.LayoutOrder,
    })
    tabPages[name]=page
    tab.MouseButton1Click:Connect(function()
        selectedTab=name
        smallTitle.Text='V20'
        for title,p in pairs(tabPages) do p.Visible=(title==name) end
        page.Position=UDim2.fromOffset(0,9)
        animate(page,{Position=UDim2.fromOffset(0,0)},.18)
        repaintControls()
        if window.footerTab then window.footerTab.Text=name end
        if window.refreshOverview then window.refreshOverview()end
    end)
end
do
    local footer=make('Frame',main,{Name='WindowFooter',Position=UDim2.new(0,12,1,-22),Size=UDim2.new(1,-24,0,18),BackgroundTransparency=1})
    local rule=make('Frame',footer,{Name='FooterRule',Size=UDim2.new(1,0,0,1),BorderSizePixel=0,BackgroundTransparency=.45})
    skin(rule,'BackgroundColor3','line')
    window.footer=footer
    window.footerTab=newText(footer,'Boss',10,true);window.footerTab.Name='FooterCurrentTab'
    window.footerTab.Position=UDim2.fromOffset(2,3);window.footerTab.Size=UDim2.new(.35,0,0,14)
    skin(window.footerTab,'TextColor3','accent')
    local hint=newText(footer,UIS.TouchEnabled and 'Tap the floating icon to show UI'or'Right Shift  /  Toggle UI',10,false)
    hint.Name='FooterShortcut';hint.TextXAlignment=Enum.TextXAlignment.Right;window.footerHint=hint
    hint.Position=UDim2.new(.4,0,0,3);hint.Size=UDim2.new(.6,-2,0,14)
end
local widgets={}
local statusLabels={}
local orderCounter=0
local dungeonUI={groups={},buttons={},active='Overview',current=nil}
local function contentParent(tab)
    return tab=='Dungeon' and dungeonUI.current or tabPages[tab]
end
local function section(tab,label)
    orderCounter=orderCounter+1
    local t=newText(contentParent(tab),label,14,true)
    t.Size=UDim2.new(1,0,0,24)
    gradientText(t)
    skin(t,'TextColor3','accent')
    t.LayoutOrder=orderCounter
    t.TextSize=14
    t.TextTruncate=Enum.TextTruncate.None
    return t
end
local function row(tab,label)
    orderCounter=orderCounter+1
    local parent=contentParent(tab)
    local r=make('Frame',parent,{
        Name='OptionRow',Size=UDim2.new(1,-2,0,44),BorderSizePixel=0,
        LayoutOrder=orderCounter,
    })
    corner(r,10)
    skin(r,'BackgroundColor3','panel')
    -- Flat neutral rows keep small text crisp.
    stroke(r)
    local nameLabel=newText(r,label,13,true)
    nameLabel.Name='OptionLabel';nameLabel.TextWrapped=true
    nameLabel.Position=UDim2.fromOffset(10,4)
    nameLabel.Size=UDim2.new(1,-174,1,-8)
    responsiveRows[r]={label=nameLabel,kind='row'}
    return r
end
local function addStatus(tab,label,initial)
    local r=row(tab,label)
    r.Size=UDim2.new(1,-2,0,58);r.AutomaticSize=Enum.AutomaticSize.Y
    make('UIPadding',r,{PaddingBottom=UDim.new(0,8)})
    local heading=responsiveRows[r].label
    heading.Position=UDim2.fromOffset(10,7);heading.Size=UDim2.new(1,-20,0,16)
    local accent=make('Frame',r,{Position=UDim2.fromOffset(0,14),Size=UDim2.new(0,3,1,-28),BorderSizePixel=0})
    accent.Visible=false;corner(accent,2);skin(accent,'BackgroundColor3','accent')
    local s=newText(r,initial or '--',12,false)
    s.Position=UDim2.fromOffset(10,27);s.Size=UDim2.new(1,-20,0,0)
    s.AutomaticSize=Enum.AutomaticSize.Y
    s.TextXAlignment=Enum.TextXAlignment.Left;s.TextYAlignment=Enum.TextYAlignment.Top
    s.TextWrapped=true;s.TextTruncate=Enum.TextTruncate.None
    skin(s,'TextColor3','text')
    tooltip(s,function() return s.Text end)
    statusLabels[label]=s
    responsiveRows[r].kind='status';responsiveRows[r].value=s
    return s
end
local function addToggle(tab,label,key,onChanged)
    local r=row(tab,label)
    local b=make('TextButton',r,{Name=key..'Toggle',Text='',BackgroundTransparency=1,BorderSizePixel=0,
        Size=UDim2.fromOffset(48,36),Position=UDim2.new(1,-58,.5,-18),AutoButtonColor=false})
    local rail=make('Frame',b,{Name='ToggleTrack',Position=UDim2.fromOffset(3,7),Size=UDim2.fromOffset(42,22),BorderSizePixel=0})
    corner(rail,11);skin(rail,'BackgroundColor3','line')
    local thumb=make('Frame',rail,{Name='ToggleThumb',Position=UDim2.fromOffset(3,3),Size=UDim2.fromOffset(16,16),BorderSizePixel=0})
    corner(thumb,8);skin(thumb,'BackgroundColor3','panel')
    responsiveRows[r].kind='toggle';responsiveRows[r].control=b
    trackUI(b.MouseButton1Click:Connect(function()
        local enabled=not flags[key]
        if onChanged then onChanged(enabled) else setFlag(key,enabled) end
    end))
    widgets[#widgets+1]=function()
        local on=flags[key]==true
        b:SetAttribute('ToggleState',on)
        skin(rail,'BackgroundColor3',on and 'accent'or'line')
        animate(thumb,{Position=UDim2.fromOffset(on and 23 or 3,3)},.12)
    end
    return b
end

local function modeActions(tab,mode,startCaption,stopCaption)
    orderCounter=orderCounter+1
    local bar=make('Frame',contentParent(tab),{Name=mode..'ActionBar',LayoutOrder=orderCounter,BackgroundTransparency=1,Size=UDim2.new(1,-2,0,49)})
    local start=uiButton(bar,startCaption,UDim2.new(.64,-4,1,0));start.Position=UDim2.fromOffset(0,0)
    skin(start,'BackgroundColor3','accent');skin(start,'TextColor3','bg')
    local stop=uiButton(bar,stopCaption,UDim2.new(.36,-4,1,0));stop.Position=UDim2.new(.64,4,0,0)
    skin(stop,'TextColor3','rose')
    trackUI(start.MouseButton1Click:Connect(function()ctx.app.start(mode)end))
    trackUI(stop.MouseButton1Click:Connect(function()ctx.app.stop(mode)end))
end

local menuDismiss=make('TextButton',root,{
    Name='DropdownDismiss',Visible=false,Size=UDim2.fromScale(1,1),
    Position=UDim2.fromScale(0,0),Text='',AutoButtonColor=false,
    BackgroundTransparency=1,BorderSizePixel=0,Active=true,ZIndex=149,
})
local menu=make('Frame',root,{
    Name='DropdownMenu',Visible=false,Size=UDim2.fromOffset(184,0),BorderSizePixel=0,
    BackgroundTransparency=0,ZIndex=150,
})
corner(menu,10)
skin(menu,'BackgroundColor3','side')
stroke(menu)
local menuConnections={}
local menuSearch=make('TextBox',menu,{Name='DropdownSearch',Position=UDim2.fromOffset(6,6),
    Size=UDim2.new(1,-82,0,30),Text='',PlaceholderText='Search…',ClearTextOnFocus=false,
    Font=Enum.Font.BuilderSans,TextSize=12,BorderSizePixel=0,ZIndex=152})
corner(menuSearch,8);skin(menuSearch,'BackgroundColor3','row');skin(menuSearch,'TextColor3','text')
skin(menuSearch,'PlaceholderColor3','muted')
local menuList=make('ScrollingFrame',menu,{Name='DropdownOptions',Position=UDim2.fromOffset(6,42),
    Size=UDim2.new(1,-12,1,-48),BackgroundTransparency=1,BorderSizePixel=0,ZIndex=151,
    CanvasSize=UDim2.fromOffset(0,0),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollBarThickness=3})
skin(menuList,'ScrollBarImageColor3','accent')
make('UIListLayout',menuList,{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder})
local multiToolbar=make('Frame',menu,{Name='MultiSelectToolbar',Visible=false,BackgroundTransparency=1,
    Position=UDim2.fromOffset(6,42),Size=UDim2.new(1,-12,0,30),ZIndex=153})
local selectAll=uiButton(multiToolbar,'Select all',UDim2.new(.5,-3,1,0))
selectAll.Name='SelectAllOptions';selectAll.ZIndex=154
local deselectAll=uiButton(multiToolbar,'Deselect all',UDim2.new(.5,-3,1,0))
deselectAll.Name='DeselectAllOptions';deselectAll.Position=UDim2.new(.5,3,0,0);deselectAll.ZIndex=154
local menuData=nil
local function releaseOwnFocus()
    pcall(function()
        local focused=UIS:GetFocusedTextBox()
        if focused and focused:IsDescendantOf(root) then focused:ReleaseFocus() end
    end)
end
local function hideMenu()
    menu.Visible=false;menuDismiss.Visible=false;multiToolbar.Visible=false;menuData=nil
    releaseOwnFocus()
    for _,connection in ipairs(menuConnections) do connection:Disconnect() end
    menuConnections={}
    for _,child in ipairs(menuList:GetChildren()) do
        if child:IsA('GuiButton') or child:IsA('TextLabel') then child:Destroy() end
    end
end
do
    menuDismiss.Activated:Connect(hideMenu)
    local close=uiButton(menu,'Close',UDim2.fromOffset(64,30))
    close.Name='CloseDropdown';close.Position=UDim2.new(1,-70,0,6);close.ZIndex=153
    close.Activated:Connect(hideMenu)
end
local function paintOption(option,label,checked)
    option.Text=label
    skin(option,'BackgroundColor3',checked and 'selected' or 'row')
    skin(option,'TextColor3',checked and 'selectedText' or 'text')
end
local function renderMenuOptions()
    if not menuData then return end
    local multi=menuData.multi==true
    multiToolbar.Visible=multi
    menuList.Position=UDim2.fromOffset(6,multi and 78 or 42)
    menuList.Size=UDim2.new(1,-12,1,multi and -84 or -48)
    for _,connection in ipairs(menuConnections) do connection:Disconnect() end
    menuConnections={}
    for _,child in ipairs(menuList:GetChildren()) do
        if child:IsA('GuiButton') or child:IsA('TextLabel') then child:Destroy() end
    end
    local scrollBefore=menuList.CanvasPosition
    local query=tostring(menuSearch.Text):lower()
    local count=0
    for index,label in ipairs(menuData.options) do
        if tostring(label):lower():find(query,1,true) then
            count=count+1
            local selected=menuData.multi and menuData.selected and menuData.selected()[label]
            local caption=tostring(label)
            local choice=uiButton(menuList,caption,UDim2.new(1,-4,0,menuData.rowHeight))
            choice.LayoutOrder=index;choice.ZIndex=152;choice:SetAttribute('ChoiceLabel',tostring(label))
            choice.TextXAlignment=Enum.TextXAlignment.Left
            make('UIPadding',choice,{PaddingLeft=UDim.new(0,12),PaddingRight=UDim.new(0,12)})
            if menuData.multi then paintOption(choice,tostring(label),selected) end
            local callback=menuData.choose
            local indexValue,labelValue=index,label
            menuConnections[#menuConnections+1]=choice.Activated:Connect(function()
                local data=menuData
                if data and data.multi then
                    callback(indexValue,labelValue)
                    for _,option in ipairs(menuList:GetChildren()) do
                        if option:IsA('TextButton') then
                            local label=option:GetAttribute('ChoiceLabel')
                            if label then
                                local checked=data.selected()[label]
                                paintOption(option,label,checked)
                            end
                        end
                    end
                else hideMenu();callback(indexValue,labelValue) end
            end)
        end
    end
    if count==0 then
        local empty=newText(menuList,'No matching options',12,false)
        empty.Size=UDim2.new(1,-8,0,38);empty.ZIndex=152
    end
    menuList.CanvasPosition=scrollBefore
end
local function selectEveryOption(enabled)
    local data=menuData
    if not data or not data.multi then return end
    if data.setAll then data.setAll(enabled)
    else
        local current=data.selected and data.selected()or {}
        for index,label in ipairs(data.options)do
            if menuData~=data then break end
            if (current[label]==true)~=enabled then data.choose(index,label)end
        end
    end
    if menuData==data then renderMenuOptions()end
end
trackUI(selectAll.Activated:Connect(function()selectEveryOption(true)end))
trackUI(deselectAll.Activated:Connect(function()selectEveryOption(false)end))
menuSearch:GetPropertyChangedSignal('Text'):Connect(function() menuList.CanvasPosition=Vector2.new(0,0);renderMenuOptions() end)
local function openMenu(anchor,options,choose,rowHeight)
    hideMenu()
    local view=viewport()
    rowHeight=rowHeight or(UIS.TouchEnabled and 36 or 30)
    local width=math.min(336,view.X-20)
    local height=math.min(math.max(116,#options*(rowHeight+4)+48),340,view.Y-20)
    local position=anchor.AbsolutePosition
    local top=position.Y+anchor.AbsoluteSize.Y+6
    if top+height>view.Y-8 then top=position.Y-height-6 end
    menu.Size=UDim2.fromOffset(width,height)
    menu.Position=UDim2.fromOffset(math.clamp(position.X,8,math.max(8,view.X-width-8)),
        math.clamp(top,8,math.max(8,view.Y-height-8)))
    menuList.CanvasPosition=Vector2.new(0,0)
    menuSearch.Text=''
    menuData={options=options,choose=choose,anchor=anchor,rowHeight=rowHeight}
    renderMenuOptions()
    menuDismiss.Visible=true;menu.Visible=true
    local target=menu.Size
    menu.Size=UDim2.fromOffset(width,math.max(72,height-12))
    animate(menu,{Size=target},.14)
end
openSizeMenu=function(anchor)
    if menu.Visible then hideMenu();return end
    local values={0,65,80,100,115}
    openMenu(anchor,{'Auto','Small (65%)','Medium (80%)','Large (100%)','Extra large (115%)'},function(index)
        setFlag('AO_UI_WindowScale',values[index])
    end,44)
end

local function dropdownChevron(button)
    for i,rotation in ipairs({45,-45})do
        local arm=make('Frame',button,{Name='DropdownChevron'..i,AnchorPoint=Vector2.new(.5,.5),Position=UDim2.new(1,-17+(i-1)*4,.5,0),Size=UDim2.fromOffset(6,2),Rotation=rotation,BorderSizePixel=0})
        skin(arm,'BackgroundColor3','muted')
    end
end
local function addDropdown(tab,label,key,choices,indexed)
    local r=row(tab,label)
    local b=uiButton(r,'--',UDim2.fromOffset(144,28))
    dropdownChevron(b)
    b.Position=UDim2.new(1,-154,.5,-14)
    responsiveRows[r].kind='choice';responsiveRows[r].control=b
    b.Activated:Connect(function()
        if menu.Visible then hideMenu();return end
        openMenu(b,choices,function(index,value)
            setFlag(key,indexed and index or value)
        end)
    end)
    widgets[#widgets+1]=function()
        local v=flags[key]
        if indexed then v=choices[math.clamp(tonumber(v) or 1,1,#choices)] end
        b.Text=tostring(v or '--')..''
    end
    return b
end
local function addInput(tab,label,key,placeholder)
    local r=row(tab,label)
    local box=make('TextBox',r,{
        Size=UDim2.fromOffset(144,28),Position=UDim2.new(1,-154,.5,-14),
        BackgroundTransparency=0,BorderSizePixel=0,TextSize=12,
        Font=Enum.Font.BuilderSansMedium,PlaceholderText=placeholder or '',
        ClearTextOnFocus=false,TextXAlignment=Enum.TextXAlignment.Center,
    })
    corner(box,8);stroke(box)
    responsiveRows[r].kind='input';responsiveRows[r].control=box
    skin(box,'BackgroundColor3','row')
    skin(box,'TextColor3','text')
    skin(box,'PlaceholderColor3','muted')
    box.FocusLost:Connect(function() if lifecycle.alive then setFlag(key,box.Text) end end)
    widgets[#widgets+1]=function()
        if not box:IsFocused() then box.Text=tostring(flags[key] or '') end
    end
    return box
end
local function addAction(tab,label,caption,callback)
    local r=row(tab,label)
    local b=uiButton(r,caption,UDim2.fromOffset(144,28))
    b.Position=UDim2.new(1,-154,.5,-14)
    responsiveRows[r].kind='action';responsiveRows[r].control=b
    b.MouseButton1Click:Connect(callback)
    local actionRole=({START='mint',STOP='rose',['START DRAFT']='mint',['STOP DRAFT']='rose',['START CLIMB']='mint',['STOP CLIMB']='rose',['START BOSS']='mint',['STOP BOSS']='rose',SAVE='mint',LOAD='violet',DELETE='rose',PREVIEW='gold',['SET AUTO LOAD']='gold'})[caption]
    if actionRole then
        skin(b,'BackgroundColor3','selected')
        skin(b,'TextColor3',actionRole)
        local edge=make('UIStroke',b,{Thickness=1,Transparency=.5})
        skin(edge,'Color',actionRole)
    end
    return b
end
local paintedTheme=nil
local paintedTab=nil
local paintedFlags={}
local function paintTheme()
    local theme=themes[flags.AO_UI_Theme] and flags.AO_UI_Theme or 'Midnight'
    if theme==paintedTheme then return false end
    paintedTheme=theme
    washGradient.Color=ColorSequence.new({ColorSequenceKeypoint.new(0,rgb(themes[theme].panel)),ColorSequenceKeypoint.new(.55,rgb(themes[theme].bg)),ColorSequenceKeypoint.new(1,rgb(themes[theme].selected))})
    for role,hex in pairs(themes[theme]) do themeColors[role]=rgb(hex) end
    for label,entry in pairs(textGradients) do if label.Parent then gradientText(label,entry.bright) end end
    for obj,properties in pairs(skinned) do
        local tween=lifecycle.tweens[obj]
        if tween then tween:Cancel();lifecycle.tweens[obj]=nil end
        if obj.Parent then
            for property,role in pairs(properties) do obj[property]=color(role) end
        end
    end
    return true
end
repaintControls=function()
    if not lifecycle.alive then return end
    local themeChanged=paintTheme()
    local dirty=themeChanged
    for key,value in pairs(flags) do
        if key~='AO_UI_Transparency' and paintedFlags[key]~=value then dirty=true end
        paintedFlags[key]=value
    end
    if themeChanged or paintedTab~=selectedTab then
        paintedTab=selectedTab
        for title,b in pairs(navButtons) do
            b.BackgroundColor3=(title==selectedTab) and color('selected') or color('side')
            b.BackgroundTransparency=(title==selectedTab)and .04 or 1
            b.TextColor3=(title==selectedTab) and color('selectedText') or color('text')
            local marker=b:FindFirstChild('SelectedMarker');if marker then marker.Visible=title==selectedTab end
            local caption=b:FindFirstChild('NavCaption')
            if caption then skin(caption,'TextColor3',title==selectedTab and 'selectedText'or'muted')end
            local icon=b:FindFirstChild('NavIcon')
            if icon then for _,line in ipairs(icon:GetChildren())do skin(line,'BackgroundColor3',title==selectedTab and 'accent'or'muted')end end
            local edge=b:FindFirstChild('NavOutline');if edge then edge.Transparency=title==selectedTab and .25 or 1 end
        end
    end
    local geometryChanged=false
    for _,key in ipairs({'AO_UI_WindowScale','AO_UI_WindowW','AO_UI_WindowH','AO_UI_WindowX','AO_UI_WindowY'}) do
        if window[key]~=flags[key] then geometryChanged=true;window[key]=flags[key] end
    end
    if geometryChanged then readGeometry();cancelInteraction();sizeForDevice() end
    applyTransparency()
    if dirty then for _,fn in ipairs(widgets) do fn() end end
end

local delay=ctx.Delay or function(seconds,callback) task.delay(seconds,callback) end
local tooltipBox=make('TextLabel',root,{Name='Tooltip',Visible=false,Size=UDim2.fromOffset(240,54),
    BackgroundTransparency=.06,BorderSizePixel=0,ZIndex=220,TextWrapped=true,
    TextSize=12,Font=Enum.Font.BuilderSans,Text='',TextXAlignment=Enum.TextXAlignment.Left})
corner(tooltipBox,10);skin(tooltipBox,'BackgroundColor3','side');skin(tooltipBox,'TextColor3','text')
make('UIPadding',tooltipBox,{PaddingLeft=UDim.new(0,12),PaddingRight=UDim.new(0,12)})
tooltip=function(obj,text)
    local held=false
    local function show()
        if not lifecycle.alive or not root.Enabled or not obj.Parent then return end
        local view=viewport();local position=obj.AbsolutePosition
        tooltipBox.Text=type(text)=='function' and text() or text
        tooltipBox.Position=UDim2.fromOffset(math.clamp(position.X,6,math.max(6,view.X-246)),
            math.clamp(position.Y+obj.AbsoluteSize.Y+7,6,math.max(6,view.Y-60)))
        tooltipBox.Visible=true
    end
    obj.MouseEnter:Connect(show)
    obj.MouseLeave:Connect(function() tooltipBox.Visible=false end)
    obj.InputBegan:Connect(function(input)
        if input.UserInputType==Enum.UserInputType.Touch then
            held=true;delay(.5,function() if held then show() end end)
        end
    end)
    obj.InputEnded:Connect(function() held=false;tooltipBox.Visible=false end)
end
local toast={queue={},active=false,generation=0}
local toastBox=make('Frame',root,{Name='Toast',Visible=false,Size=UDim2.fromOffset(300,84),
    BorderSizePixel=0,ZIndex=210})
corner(toastBox,12);stroke(toastBox);skin(toastBox,'BackgroundColor3','side')
local toastBar=make('Frame',toastBox,{Size=UDim2.new(0,3,1,-20),Position=UDim2.fromOffset(0,10),BorderSizePixel=0,ZIndex=211})
local toastTitle=newText(toastBox,'',12,true);toastTitle.Position=UDim2.fromOffset(15,12)
toastTitle.Size=UDim2.new(1,-30,0,18);toastTitle.ZIndex=211
local toastMessage=newText(toastBox,'',12,false);toastMessage.Position=UDim2.fromOffset(15,34)
toastMessage.Size=UDim2.new(1,-30,0,40);toastMessage.TextWrapped=true;toastMessage.ZIndex=211
local function pumpToast()
    if not lifecycle.alive or toast.active or not root.Enabled or #toast.queue==0 then return end
    while #toast.queue>0 and os.clock()-(toast.queue[1].createdAt or os.clock())>6 do table.remove(toast.queue,1) end
    if #toast.queue==0 then return end
    local item=table.remove(toast.queue,1)
    toast.item=item
    toast.active=true;toast.generation=toast.generation+1
    local generation=toast.generation
    local tint={info='8BAFFF',success='4ACBA7',warning='E3B658',error='ED8193'}
    toastTitle.Text=string.upper(item.kind);toastBar.BackgroundColor3=rgb(tint[item.kind] or tint.info)
    toastMessage.Text=item.message
    local view=viewport();local width=math.min(320,view.X-24)
    toastBox.Size=UDim2.fromOffset(width,84)
    toastBox.Position=UDim2.fromOffset(view.X-width-12,view.Y+10);toastBox.Visible=true
    animate(toastBox,{Position=UDim2.fromOffset(view.X-width-12,view.Y-96)},.2)
    delay(item.duration,function()
        if not lifecycle.alive or generation~=toast.generation then return end
        animate(toastBox,{Position=UDim2.fromOffset(view.X-width-12,view.Y+10)},.16)
        delay(.17,function()
            if not lifecycle.alive or generation~=toast.generation then return end
            toastBox.Visible=false;toast.active=false;toast.item=nil;pumpToast()
        end)
    end)
end
notify=function(message,kind,duration)
    if not lifecycle.alive then return end
    if kind~='success' and kind~='warning' and kind~='error' then kind='info' end
    duration=tonumber(duration) or 3
    if duration~=duration then duration=3 end
    if #toast.queue>=8 then table.remove(toast.queue,1) end
    toast.queue[#toast.queue+1]={createdAt=os.clock(),message=tostring(message),kind=kind or 'info',
        duration=math.clamp(duration,1,10)}
    pumpToast()
end
window.reflowOverlays=function()
    local view=viewport()
    if menu.Visible then
        local width=math.min(menu.Size.X.Offset,view.X-16)
        local height=math.min(menu.Size.Y.Offset,view.Y-16)
        animate(menu,{Size=UDim2.fromOffset(width,height),Position=UDim2.fromOffset(
            math.clamp(menu.Position.X.Offset,8,math.max(8,view.X-width-8)),
            math.clamp(menu.Position.Y.Offset,8,math.max(8,view.Y-height-8)))},.1)
    end
    tooltipBox.Visible=false
end
local function suspendOverlays()
    hideMenu();tooltipBox.Visible=false
    toast.queue={}
    if toast.active then
        toast.item=nil
        toast.generation=toast.generation+1;toast.active=false;toastBox.Visible=false
    end
end

local function clearNotifications()
    toast.generation=toast.generation+1
    toast.queue={};toast.active=false;toast.item=nil
    toastBox.Visible=false
end
section('Boss','Boss control center')
local selectedBosses
selectedBosses=addAction('Boss','Bosses','SELECT',function()
    if menu.Visible then hideMenu();return end
    local options={}
    for _,boss in ipairs(ctx.storyBosses) do options[#options+1]=boss.name..(boss.secret and ' [SECRET]' or '') end
    local function selected()
        local out={}
        for i,boss in ipairs(ctx.storyBosses) do if ctx.app.config['story_'..boss.key] then out[options[i]]=true end end
        return out
    end
    openMenu(selectedBosses,options,function(index)
        local key='story_'..ctx.storyBosses[index].key
        ctx.app.config[key]=not ctx.app.config[key]
        flags.BossSelectionRevision=(tonumber(flags.BossSelectionRevision) or 0)+1
        repaintControls()
    end)
    menuData.multi=true;menuData.selected=selected
    menuData.setAll=function(enabled)
        for _,boss in ipairs(ctx.storyBosses)do ctx.app.config['story_'..boss.key]=enabled end
        flags.BossSelectionRevision=(tonumber(flags.BossSelectionRevision)or 0)+1
        repaintControls()
    end
    renderMenuOptions()
end)
selectedBosses.Name='StoryBossSelection'
dropdownChevron(selectedBosses)
widgets[#widgets+1]=function()
    local count=0
    for _,boss in ipairs(ctx.storyBosses) do if ctx.app.config['story_'..boss.key] then count=count+1 end end
    selectedBosses.Text=count..' selected'
end
addDropdown('Boss','Difficulty','storyDifficulty',{'Easy','Medium','Hard','Nightmare'})
addToggle('Boss','Auto Start Fight','BossRunning')
-- Story Boss is controlled only by its Auto toggle.
local bossLive=addStatus('Boss','Status','Ready')
section('Boss','Learned server cooldowns')
local cooldownLabels={}
for _,boss in ipairs(ctx.storyBosses) do
    cooldownLabels[boss.id]=addStatus('Boss',boss.name..(boss.secret and ' [SECRET]' or ''),'--')
end
do
    local tabs={'Overview','Team','Cards','History','Settings'}
    local navigation=make('Frame',tabPages.Dungeon,{Name='DungeonNavigation',LayoutOrder=-10,Size=UDim2.new(1,-2,0,30),BackgroundTransparency=1})
    for i,name in ipairs(tabs) do
        local panel=make('Frame',tabPages.Dungeon,{Name='DungeonGroup'..name,LayoutOrder=i,Size=UDim2.new(1,0,0,0),AutomaticSize=Enum.AutomaticSize.Y,BackgroundTransparency=1,Visible=name=='Overview'})
        make('UIListLayout',panel,{Padding=UDim.new(0,6),SortOrder=Enum.SortOrder.LayoutOrder})
        dungeonUI.groups[name]=panel
        local button=uiButton(navigation,name,UDim2.new(.2,-5,1,0));button.Name='DungeonNav'..name
        button.Position=UDim2.new((i-1)*.2,0,0,0);button.TextSize=11
        dungeonUI.buttons[name]=button
        trackUI(button.Activated:Connect(function()
            dungeonUI.active=name
            for key,group in pairs(dungeonUI.groups) do group.Visible=key==name end
            for key,control in pairs(dungeonUI.buttons) do skin(control,'BackgroundColor3',key==name and 'selected' or 'row') end
            tabPages.Dungeon.CanvasPosition=Vector2.new(0,0)
            if window.refreshOverview then window.refreshOverview()end
        end))
    end
    widgets[#widgets+1]=function()
        for key,button in pairs(dungeonUI.buttons) do skin(button,'BackgroundColor3',key==dungeonUI.active and 'selected' or 'row') end
    end
end
dungeonUI.current=dungeonUI.groups.Overview
section('Dungeon','Expedition control')
addToggle('Dungeon','Auto Dungeon','DungeonRunning')
addToggle('Dungeon','Move to room NPCs','dungeonWalk')
addDropdown('Dungeon','Movement','dungeonMovement',{'Auto','Teleport','Walk'})
local dungeonTravel=addStatus('Dungeon','Movement status','Auto — checking area')
-- Auto Dungeon is controlled only by its toggle.
local dungeonLive=addStatus('Dungeon','Status','Ready — Start requests the server directly')
local dungeonProgress=addStatus('Dungeon','Room / phase','--')
local dungeonHealth=addStatus('Dungeon','Alive / average HP','--')
dungeonUI.current=dungeonUI.groups.Settings
section('Dungeon','Route & difficulty')
addDropdown('Dungeon','Difficulty','dungeonDifficulty',{'Normal','Hard','Nightmare'})
local pathButton
pathButton=addAction('Dungeon','Path','Balanced',function()
    openMenu(pathButton,{'Balanced','Most Loot','Safest'},function(index)
        setFlag('dungeonPath',({'Balanced','Loot','Safe'})[index])
    end)
end)
dropdownChevron(pathButton)
widgets[#widgets+1]=function()pathButton.Text=({Balanced='Balanced',Loot='Most Loot',Safe='Safest'})[flags.dungeonPath]..''end
addDropdown('Dungeon','Cash out at room','dungeonCashOut',{5,10,15,20})
do
    local app=ctx.app
    local picker={query='',border='All',sort='Power',page=1,active=1,revision=nil,tiles={},slots={},grids={},visible=0}
    dungeonUI.current=dungeonUI.groups.Cards
    local collectionStatus=addStatus('Dungeon','Collection','Loading your collection…')
    local function panel(name,height)
        orderCounter=orderCounter+1
        return make('Frame',contentParent('Dungeon'),{Name=name,LayoutOrder=orderCounter,Size=UDim2.new(1,-2,0,height),BackgroundTransparency=1,BorderSizePixel=0})
    end
    local function grid(parent,height)
        picker.grids[parent]=make('UIGridLayout',parent,{CellSize=UDim2.new(1/3,-4,0,height),CellPadding=UDim2.fromOffset(6,6),SortOrder=Enum.SortOrder.LayoutOrder})
    end
    local function tile(parent,name,index)
        local b=make('TextButton',parent,{Name=name,Text='',LayoutOrder=index,AutoButtonColor=false,BorderSizePixel=0})
        corner(b,10);skin(b,'BackgroundColor3','row')
        local ring=make('UIStroke',b,{Thickness=1,Color=Color3.fromRGB(110,120,145),Transparency=.15})
        local image=make('ImageLabel',b,{Name='CardArt',BackgroundTransparency=1,Position=UDim2.fromOffset(6,6),Size=UDim2.fromOffset(34,46),ScaleType=Enum.ScaleType.Fit,Image=''})
        local title=newText(b,'',11,true);title.Name='CardName';title.Position=UDim2.new(0,46,0,6);title.Size=UDim2.new(1,-52,0,40);title.TextWrapped=true
        local detail=newText(b,'',10,false);detail.Name='CardDetail';detail.Position=UDim2.fromOffset(6,55);detail.Size=UDim2.new(1,-12,0,28);detail.TextWrapped=true
        skin(title,'TextColor3','text');skin(detail,'TextColor3','muted')
        return {button=b,image=image,title=title,detail=detail,ring=ring}
    end
    local function paintRing(t,border,selected)
        local colors={Basic=Color3.fromRGB(126,142,168),Grey=Color3.fromRGB(126,142,168),Gold=Color3.fromRGB(255,203,92),Rainbow=Color3.fromRGB(86,228,225),Secret=Color3.fromRGB(208,124,255)}
        t.ring.Color=colors[border] or colors.Basic;t.ring.Thickness=selected and 2 or 1
    end
    dungeonUI.current=dungeonUI.groups.Team
    section('Dungeon','01 / Main squad     02 / Reserves')
    local slotPanel=panel('DungeonTeamSlots',182);grid(slotPanel,88)
    local refreshPicker
    for i=1,6 do
        local index=i
        local t=tile(slotPanel,'DungeonSlot'..i,i);picker.slots[i]=t
        trackUI(t.button.Activated:Connect(function()picker.active=index;picker.revision=nil;refreshPicker()end))
    end
    addAction('Dungeon','Selected slot','CLEAR SLOT',function()
        app.setDungeonSlot(picker.active,nil);picker.revision=nil;refreshPicker()
    end)
    dungeonUI.current=dungeonUI.groups.Cards
    section('Dungeon','Your collection')
    addAction('Dungeon','Owned cards','REFRESH COLLECTION',function()app.refreshDungeonCollection()end)
    local searchRow=row('Dungeon','Find a card')
    local search=make('TextBox',searchRow,{Name='DungeonCardSearch',Text='',PlaceholderText='Search card name…',ClearTextOnFocus=false,
        Position=UDim2.new(1,-154,.5,-14),Size=UDim2.fromOffset(144,28),BorderSizePixel=0,Font=Enum.Font.BuilderSans,TextSize=12})
    responsiveRows[searchRow].kind='input';responsiveRows[searchRow].control=search
    corner(search,8);skin(search,'BackgroundColor3','row');skin(search,'TextColor3','text');skin(search,'PlaceholderColor3','muted')
    trackUI(search:GetPropertyChangedSignal('Text'):Connect(function()picker.query=search.Text;picker.page=1;picker.revision=nil;refreshPicker()end))
    local borderButton,sortButton
    borderButton=addAction('Dungeon','Border filter','All',function()
        openMenu(borderButton,{'All','Basic','Gold','Rainbow','Secret'},function(_,value)
            picker.border=value;picker.page=1;picker.revision=nil;refreshPicker()
        end)
    end)
    sortButton=addAction('Dungeon','Sort cards','Power',function()
        openMenu(sortButton,{'Power','Name','Quantity'},function(_,value)
            picker.sort=value;picker.page=1;picker.revision=nil;refreshPicker()
        end)
    end)
    local pageStatus=addStatus('Dungeon','Available cards','--')
    local listPanel=panel('DungeonOwnedCards',370);grid(listPanel,88)
    window.reflowCards=function(contentWidth)
        local columns=contentWidth>=330 and 3 or 2
        for parent,layout in pairs(picker.grids)do
            layout.CellSize=UDim2.new(1/columns,-6*(columns-1)/columns,0,88)
            layout.FillDirectionMaxCells=columns
            local count=parent==slotPanel and 6 or picker.visible
            local rows=math.ceil(count/columns)
            parent.Size=UDim2.new(1,-2,0,rows*88+math.max(0,rows-1)*6)
        end
    end
    for i=1,12 do
        local t=tile(listPanel,'DungeonOwnedCard'..i,i);picker.tiles[i]=t
        trackUI(t.button.Activated:Connect(function()
            if not t.card then return end
            local slots=app.getDungeonSlots();local index=table.find(slots,t.card.id)
            if index then app.setDungeonSlot(index,nil);picker.active=index
            else
                local ok,reason=app.setDungeonSlot(picker.active,t.card.id)
                if not ok then notify(reason,'warning');return end
                slots=app.getDungeonSlots()
                for n,id in ipairs(slots) do if id=='' then picker.active=n;break end end
            end
            picker.revision=nil;refreshPicker()
        end))
    end
    addAction('Dungeon','Previous page','PREVIOUS',function()picker.page=math.max(1,picker.page-1);picker.revision=nil;refreshPicker()end)
    addAction('Dungeon','Next page','NEXT',function()picker.page=picker.page+1;picker.revision=nil;refreshPicker()end)
    refreshPicker=function()
        local c=app.dungeon.collection
        collectionStatus.Text=c.status
        local revision=c.revision..'/'..app.config.dungeonTeam..'/'..app.config.dungeonReserves..'/'..picker.query..'/'..picker.border..'/'..picker.sort..'/'..picker.page..'/'..picker.active
        if picker.revision==revision then return end
        picker.revision=revision
        local slots=app.getDungeonSlots()
        for i,t in ipairs(picker.slots) do
            local id=slots[i];local card=c.cards[id];local def=c.definitions[id]
            local name=card and card.name or (def and def.Name) or (id~='' and id or 'Empty')
            t.title.TextSize=11
            t.title.Text=name;t.image.Image=card and card.image or (def and def.Image) or ''
            t.detail.Text=(i<=4 and ('TEAM '..i) or ('RESERVE '..(i-4)))..(i==picker.active and ' · SELECTED' or '')..(id~='' and c.ready and not card and '\nNot owned' or '')
            paintRing(t,card and card.border or (def and def.Variant),i==picker.active)
            skin(t.button,'BackgroundColor3',i==picker.active and 'selected' or 'row')
        end
        local cards=app.listDungeonCards(picker.query,picker.border,picker.sort)
        local pages=math.max(1,math.ceil(#cards/12));picker.page=math.clamp(picker.page,1,pages)
        borderButton.Text=picker.border..'';sortButton.Text=picker.sort..''
        pageStatus.Text=#cards..' cards · page '..picker.page..' / '..pages..'\nClick a card to equip; click it again to remove.'
        local visible=0
        for i,t in ipairs(picker.tiles) do
            local card=cards[(picker.page-1)*12+i];t.card=card;t.button.Visible=card~=nil
            if card then
                visible=visible+1;local slot=table.find(slots,card.id)
                t.title.Text=card.name;t.image.Image=card.image
                t.detail.Text=card.border..' · x'..card.count..'\n'..(slot and (slot<=4 and 'TEAM '..slot or 'RESERVE '..(slot-4)) or ('DMG '..card.damage..' · HP '..card.health))
                paintRing(t,card.border,slot~=nil)
                skin(t.button,'BackgroundColor3',slot and 'selected' or 'row')
            end
        end
        picker.visible=visible;listPanel.Visible=visible>0
        window.reflowCards(window.contentWidth or(window.shownWidth-22))
    end
    widgets[#widgets+1]=refreshPicker
    refreshPicker()
end

dungeonUI.current=dungeonUI.groups.Settings
section('Dungeon','Automation & priorities')
addToggle('Dungeon','Pause autos for native Rift','pauseForRift')
addToggle('Dungeon','Prioritize ready Story Boss','sequenceBossDungeon')
local priorityLive=addStatus('Dungeon','Battle priority','Ready')
local slotsLive=addStatus('Dungeon','Battle slots','Waiting for battle state')
addStatus('Dungeon','Checkpoint policy','Withdraw when in trouble; Safest also banks early when injured')
addStatus('Dungeon','Movement','Teleports to the current room NPC before actions; waits for server State between steps.')
dungeonUI.current=dungeonUI.groups.History
section('Dungeon','Last 5 runs · time tracked this session')
local dungeonHistory={}
for i=1,ctx.app.runHistoryLimit do dungeonHistory[i]=addStatus('Dungeon','Run #'..i,i==1 and 'No completed runs yet' or '--') end
section('EX','EX Mode')
addToggle('EX','Auto EX','ExRunning')
local exBosses
exBosses=addAction('EX','Bosses','SELECT',function()
    if menu.Visible then hideMenu();return end
    local labels={}
    for _,id in ipairs(exStages)do labels[#labels+1]=id:gsub('_',' '):gsub('%a[%w]*',function(word)return word:sub(1,1):upper()..word:sub(2)end)end
    local function selected()
        local ids={};for _,id in ipairs(app.selectedExStages())do ids[id]=true end
        local out={};for index,id in ipairs(exStages)do if ids[id]then out[labels[index]]=true end end
        return out
    end
    openMenu(exBosses,labels,function(index)
        local ids={};for _,id in ipairs(app.selectedExStages())do ids[id]=true end
        local id=exStages[index];ids[id]=not ids[id]
        local out={};for _,stage in ipairs(exStages)do if ids[stage]then out[#out+1]=stage end end
        setFlag('exSelection',table.concat(out,','))
    end)
    menuData.multi=true;menuData.selected=selected
    menuData.setAll=function(enabled)setFlag('exSelection',enabled and table.concat(exStages,',')or'')end
    renderMenuOptions()
end)
exBosses.Name='ExBossSelection'
dropdownChevron(exBosses)
widgets[#widgets+1]=function()exBosses.Text=#app.selectedExStages()..' selected'end
addToggle('EX','Equip required card in slot 4','exAutoEquip')
addToggle('EX','Wait at daily reward cap','exStopAtCap')
local exLive=addStatus('EX','Status','Ready')
local exRewards=addStatus('EX','Daily rewards','Waiting for game state')
section('Divinity Tower','Divinity Tower')
do
    local elapsedStatus=addStatus('Divinity Tower','Total Elapsed Battle Time','Waiting for Divinity Tower summary')
    local floorStatus=addStatus('Divinity Tower','Current Floor','Divinity Tower UI not detected')
    local lastFloorText
    local hideBattleStatus
    local settingInFlight=false
    local function setHideBattle(enabled)
        if settingInFlight then return end
        local remote=findRemote('SetSetting')
        if not remote or not remote:IsA('RemoteFunction') then
            hideBattleStatus.Text='SetSetting unavailable'
            return
        end
        settingInFlight=true
        hideBattleStatus.Text='Updating the game setting…'
        task.spawn(function()
            local sent,result=pcall(function()
                return remote:InvokeServer('HideBattleOn',enabled)
            end)
            settingInFlight=false
            if not lifecycle.alive then return end
            if not sent or result==false or (type(result)=='table' and result.ok==false) then
                hideBattleStatus.Text='Setting update failed'
                return
            end
            flags.DivinityHideBattle=enabled
            hideBattleStatus.Text=enabled and 'Hide requested · looking for Show Battle' or 'Show battle requested'
            repaintControls()
        end)
    end
    addToggle('Divinity Tower','Hide Battle (game setting)','DivinityHideBattle',setHideBattle)
    hideBattleStatus=addStatus('Divinity Tower','Hide Battle status','Use Hide Battle to show the floor label')
    local endFloor=addInput('Divinity Tower','End at floor','DivinityEndFloor','1–100000')
    local divinityConfig=ctx.app.config
    local endStatus
    local restartPending
    local restartingFromFloor
    local lastEndedFloor
    local idleSince
    local sawBattleLabelDisappear=false
    local ending=false
    local function updateAutoEnd(floor)
        ctx.app.divinityAutoEndUsed=false
        restartingFromFloor=nil
        if floor then divinityConfig.DivinityEndFloor=floor end
        divinityConfig.DivinityAutoEnd=floor~=nil
        flags.DivinityAutoEnd=divinityConfig.DivinityAutoEnd
        repaintControls()
    end
    addToggle('Divinity Tower','Auto End','DivinityAutoEnd',function(enabled)
        if not enabled then
            updateAutoEnd(nil)
            endStatus.Text='Off'
            return
        end
        if ending or restartPending then return end
        local floor=tonumber(endFloor.Text)
        if not floor or floor%1~=0 or floor<1 or floor>100000 then
            endStatus.Text='Enter a whole floor from 1 to 100000'
            return
        end
        updateAutoEnd(floor)
        endStatus.Text=('Waiting to reach floor %d'):format(floor)
    end)
    addToggle('Divinity Tower','Restart after End','DivinityRestartAfterEnd',function(enabled)
        divinityConfig.DivinityRestartAfterEnd=enabled
        flags.DivinityRestartAfterEnd=enabled
        if not enabled and restartPending then
            restartPending=nil
            endStatus.Text='Restart canceled'
        end
        repaintControls()
    end)
    endStatus=addStatus('Divinity Tower','Auto End status',
        flags.DivinityAutoEnd and ('Waiting to reach floor %d'):format(divinityConfig.DivinityEndFloor) or 'Off')
    widgets[#widgets+1]=function()
        if ending or restartPending or ctx.app.divinityAutoEndUsed then return end
        if divinityConfig.DivinityAutoEnd then
            endStatus.Text=('Waiting to reach floor %d'):format(divinityConfig.DivinityEndFloor)
        elseif endStatus.Text:find('Waiting to reach floor',1,true)==1 then
            endStatus.Text='Off'
        end
    end

    section('Divinity Tower','Last 5 runs · this session')
    local history,historyLabels={},{}
    local lastSummary
    for index=1,ctx.app.runHistoryLimit do
        historyLabels[index]=addStatus('Divinity Tower','Run #'..index,index==1 and 'No completed runs yet' or '--')
    end

    local function recordDivinitySummary(duration,cleared)
        local summary=duration..(cleared and (' · %d floors cleared'):format(cleared) or '')
        if summary==lastSummary then return end
        lastSummary=summary
        table.insert(history,1,summary)
        if #history>ctx.app.runHistoryLimit then table.remove(history) end
        for index,label in ipairs(historyLabels) do
            label.Text=history[index] or '--'
        end
    end

    addToggle('Divinity Tower','Auto Start after 60s idle','DivinityAutoStartIdle',function(enabled)
        divinityConfig.DivinityAutoStartIdle=enabled
        flags.DivinityAutoStartIdle=enabled
        idleSince=nil
        repaintControls()
    end)

    local function endDivinityRun(floor)
        lastEndedFloor=floor
        ctx.app.divinityAutoEndUsed=true
        local remotes=game:GetService('ReplicatedStorage'):FindFirstChild('Remotes')
        local remote=remotes and remotes:FindFirstChild('TowerAction')
        if not remote or not remote:IsA('RemoteFunction') then
            endStatus.Text='TowerAction unavailable · toggle Auto End to retry'
            return
        end
        local restartAfterEnd=flags.DivinityRestartAfterEnd
        ending=true
        endStatus.Text=('Requesting Pause at floor %d'):format(floor)
        task.spawn(function()
            local paused,pauseResult=pcall(function()
                return remote:InvokeServer('Pause','Divinity')
            end)
            if not lifecycle.alive then return end
            if not paused or pauseResult==false or (type(pauseResult)=='table' and pauseResult.ok==false) then
                ending=false
                endStatus.Text='Pause failed · toggle Auto End to retry'
                return
            end
            endStatus.Text='Pause requested · waiting 7 seconds'
            task.wait(7)
            if not lifecycle.alive then return end
            endStatus.Text='Sending End'
            local sent,result=pcall(function()
                return remote:InvokeServer('End','Divinity',nil,nil)
            end)
            ending=false
            if not lifecycle.alive then return end
            if not sent or result==false or (type(result)=='table' and result.ok==false) then
                endStatus.Text='End failed · check the tower window'
            elseif restartAfterEnd and flags.DivinityRestartAfterEnd then
                local pending={remote=remote,floor=floor}
                restartPending=pending
                endStatus.Text='Waiting for the Divinity restart screen'
                task.delay(20,function()
                    if lifecycle.alive and restartPending==pending then
                        restartPending=nil
                        endStatus.Text='Restart screen not detected'
                    end
                end)
            else
                endStatus.Text='End requested · check the tower summary'
            end
        end)
    end

    local function startDivinityRun(remote,previousFloor)
        idleSince=nil
        ending=true
        endStatus.Text='Requesting a new Divinity run'
        task.spawn(function()
            local sent,result=pcall(function()
                return remote:InvokeServer('Start','Divinity',{},nil)
            end)
            ending=false
            if not lifecycle.alive then return end
            if not sent or result==false or (type(result)=='table' and result.ok==false) then
                endStatus.Text='Restart failed · check the tower window'
            else
                restartingFromFloor=previousFloor
                sawBattleLabelDisappear=false
                endStatus.Text='Restart sent · waiting for the new run floor'
                if flags.DivinityHideBattle then setHideBattle(true) end
            end
        end)
    end


    local function visibleText(label)
        if not (label:IsA('TextLabel') or label:IsA('TextButton')) then return nil end
        local ancestor=label
        while ancestor and ancestor~=playerGui do
            if ancestor:IsA('GuiObject') and not ancestor.Visible then return nil end
            if ancestor:IsA('LayerCollector') and not ancestor.Enabled then return nil end
            ancestor=ancestor.Parent
        end
        if ancestor~=playerGui then return nil end
        return label.ContentText:match('^%s*(.-)%s*$')
    end

    local fireSignal=env.firesignal or firesignal

    local function labelText(obj)
        local text=visibleText(obj)
        return text and text:upper():gsub('%s+',' ')
    end

    local function guiPath(obj)
        local path={}
        while obj~=playerGui do
            table.insert(path,1,obj.Name)
            obj=obj.Parent
        end
        return path
    end

    local function resolveGuiPath(path)
        local obj=playerGui
        for _,name in ipairs(path) do
            obj=obj:FindFirstChild(name)
            if not obj then return nil end
        end
        return obj
    end

    local function summaryMatches(option,title,rewards,okLabel,button)
        return button:IsA('GuiButton') and button.Interactable
            and (okLabel==button or okLabel:IsDescendantOf(button))
            and (labelText(title) or ''):match(option.title)
            and labelText(rewards)==option.rewards and labelText(okLabel)=='OK'
    end

    local function sendSummaryOk(option,title,rewards,okLabel,button)
        local sent=pcall(fireSignal,button.Activated,nil,1)
        option.status.Text=sent and ('Sent OK to the %s summary'):format(option.name) or 'Could not send OK'
        task.delay(.25,function()
            if lifecycle.alive and flags[option.key] and summaryMatches(option,title,rewards,okLabel,button) then
                local clicked=pcall(fireSignal,button.MouseButton1Click)
                if not clicked then option.status.Text='Could not send OK' end
            end
        end)
    end

    local function dismissSummary(option)
        if not lifecycle.alive or not flags[option.key] then return end
        local cached=option.paths
        if cached then
            local title=resolveGuiPath(cached.title)
            local rewards=resolveGuiPath(cached.rewards)
            local okLabel=resolveGuiPath(cached.okLabel)
            local button=resolveGuiPath(cached.button)
            if title and rewards and okLabel and button then
                if summaryMatches(option,title,rewards,okLabel,button) then
                    sendSummaryOk(option,title,rewards,okLabel,button)
                end
                return
            end
            option.paths=nil
        end
        for _,title in ipairs(playerGui:GetDescendants()) do
            if (labelText(title) or ''):match(option.title) then
                local panel=title.Parent
                while panel and panel:IsA('GuiObject') do
                    local button,okLabel,rewards
                    for _,obj in ipairs(panel:GetDescendants()) do
                        local text=labelText(obj)
                        if text==option.rewards then rewards=obj end
                        if text=='OK' then
                            local candidate=obj:IsA('GuiButton') and obj or obj:FindFirstAncestorWhichIsA('GuiButton')
                            if candidate and candidate:IsDescendantOf(panel) and candidate.Interactable then
                                if button and button~=candidate then return end
                                button=candidate
                                okLabel=obj
                            end
                        end
                    end
                    if rewards and button then
                        option.paths={title=guiPath(title),rewards=guiPath(rewards),okLabel=guiPath(okLabel),button=guiPath(button)}
                        sendSummaryOk(option,title,rewards,okLabel,button)
                        return
                    end
                    panel=panel.Parent
                end
            end
        end
        option.status.Text=('Waiting for the %s summary'):format(option.name)
    end

    local function addSummaryOption(name,key,title,rewards)
        local option={name=name,key=key,title=title,rewards=rewards}
        addToggle('Divinity Tower','Dismiss '..name..' summary',key,function(enabled)
            if enabled and type(fireSignal)~='function' then
                option.status.Text='This executor cannot activate the OK button'
                return
            end
            flags[key]=enabled
            repaintControls()
            option.status.Text=enabled and ('Waiting for the %s summary'):format(name) or 'Off'
            if enabled then task.defer(dismissSummary,option) end
        end)
        option.status=addStatus('Divinity Tower',name..' summary dismissal','Off')
        return option
    end

    local rushSummary=addSummaryOption('Boss Rush','DivinityDismissBossRush','^BOSS RUSH CLEARED!$','DROPS THIS RUN')
    local dungeonSummary=addSummaryOption('Dungeon','DivinityDismissDungeon','^VAULT%s+.*CLEARED!?$','CHESTS ARE IN YOUR BACKPACK.')
    local rushSummaryEvent=findRemote('BossRushEvent')
    if rushSummaryEvent and rushSummaryEvent:IsA('RemoteEvent') then
        trackUI(rushSummaryEvent.OnClientEvent:Connect(function(kind)
            if kind=='Result' and flags[rushSummary.key] then
                task.delay(.6,dismissSummary,rushSummary)
            end
        end))
    end

    local dungeonSummaryEvent=findRemote('DungeonEvent')
    if dungeonSummaryEvent and dungeonSummaryEvent:IsA('RemoteEvent') then
        local lastRun
        trackUI(dungeonSummaryEvent.OnClientEvent:Connect(function(kind,data)
            local last=kind=='State' and type(data)=='table' and data.last
            if type(last)~='table' or last.run==nil or last.run==lastRun then return end
            lastRun=last.run
            if flags[dungeonSummary.key] then
                task.delay(.6,dismissSummary,dungeonSummary)
            end
        end))
    end

    local function inspectTowerWindow(window)
        local armedFloor=not ending and not restartPending and not ctx.app.divinityAutoEndUsed
            and divinityConfig.DivinityAutoEnd and divinityConfig.DivinityEndFloor
        local titleFound=false
        local floor, clearedFloor, currentFloor, duration
        local terminal=false
        local pausedOrRunning=false
        local restartVisible=false
        for _,label in ipairs(window:GetDescendants()) do
            if label:IsA('TextLabel') or label:IsA('TextButton') then
                local text=label.ContentText:lower():match('^%s*(.-)%s*$')
                if text=='divinity tower' then
                    titleFound=visibleText(label)~=nil or titleFound
                elseif text:find('total elapsed battle time:',1,true)==1 then
                    local line=visibleText(label)
                    if line then duration=line:match('^Total Elapsed Battle Time:%s*(.+)$') end
                elseif text=='restart' then
                    restartVisible=visibleText(label)~=nil or restartVisible
                elseif text=='resume' or text=='resume run' or text=='continue run' or text=='pause' then
                    pausedOrRunning=visibleText(label)~=nil or pausedOrRunning
                elseif text:match('^floors cleared%s*:') and visibleText(label) then
                    local digits=text:match('^floors cleared%s*:%s*([%d,]+)')
                    floor=digits and tonumber((digits:gsub(',','')))
                elseif visibleText(label) then
                    local digits=text:match('^floor%s+([%d,]+)%s+cleared')
                        or text:match('^cleared floor%s+([%d,]+)')
                    if digits then clearedFloor=tonumber((digits:gsub(',',''))) end
                    local pausedDigits=text:match('^paused after clearing floor%s+([%d,]+)')
                        or text:match('^paused after floor%s+([%d,]+)')
                    local currentDigits=text:match('^current floor%s*:?%s*([%d,]+)')
                        or text:match('^floor%s*:?%s*([%d,]+)%s*$')
                        or text:match('^defeated on floor%s+([%d,]+)')
                    if currentDigits then currentFloor=tonumber((currentDigits:gsub(',',''))) end
                    if pausedDigits then
                        pausedOrRunning=true
                        clearedFloor=tonumber((pausedDigits:gsub(',','')))
                    end
                    if text:match('^defeated on floor') then terminal=true end
                end
            end
        end
        if not titleFound then return end
        if duration and duration:find('%d') then elapsedStatus.Text=duration end
        local completed=floor or clearedFloor
        if restartVisible and duration and duration:find('%d') then
            recordDivinitySummary(duration,completed)
        elseif currentFloor and not terminal then
            lastSummary=nil
        end
        local floorText
        if currentFloor then
            floorText=('Floor %d'):format(currentFloor)
            if completed then floorText=floorText..(' · %d cleared'):format(completed) end
        elseif completed then
            floorText=('Floor %d cleared'):format(completed)
        end
        if floorText then
            lastFloorText=floorText
        end
        if restartPending and divinityConfig.DivinityRestartAfterEnd and restartVisible and duration then
            local pending=restartPending
            restartPending=nil
            startDivinityRun(pending.remote,pending.floor)
            return true,floorText~=nil
        end
        floor=completed
        if armedFloor and not terminal and floor then
            if not restartVisible and floor>=armedFloor then
                endDivinityRun(floor)
            else
                endStatus.Text=('Read floor %d · waiting for a clear at or above %d'):format(floor,armedFloor)
            end
        end
        return true,floorText~=nil,not terminal and not restartVisible and (pausedOrRunning or currentFloor~=nil)
    end

    local function readShowBattleFloor(screenName,buttonName)
        local screen=playerGui:FindFirstChild(screenName)
        local canvas=screen and screen:FindFirstChild('Canvas')
        local button=canvas and canvas:FindFirstChild(buttonName)
        local label=button and button:FindFirstChild('Label')
        local text=label and visibleText(label)
        local digits=text and text:lower():match('divinity%s+tower%s*[%-%:]%s*floor%s+([%d,]+)')
        return digits and tonumber((digits:gsub(',','')))
    end

    local towerWindows={}
    local function inspectVisibleTowers()
        if not lifecycle.alive then return end
        local foundWindow, foundFloor, runVisible
        for window in pairs(towerWindows) do
            if (window:IsA('LayerCollector') and window.Enabled)
                or (window:IsA('GuiObject') and window.Visible) then
                local visible,readFloor,runActive=inspectTowerWindow(window)
                runVisible=runVisible or runActive
                foundWindow=foundWindow or visible
                foundFloor=foundFloor or readFloor
            end
        end
        local battleFloor=readShowBattleFloor('MultiBattle','ShowOther') or readShowBattleFloor('HiddenBattle','ShowBattle')
        if restartingFromFloor then
            if not battleFloor then
                sawBattleLabelDisappear=true
            elseif battleFloor<restartingFromFloor or (battleFloor==1 and sawBattleLabelDisappear) then
                restartingFromFloor=nil
                ctx.app.divinityAutoEndUsed=false
                endStatus.Text=divinityConfig.DivinityAutoEnd
                    and ('New run detected · waiting to reach floor %d'):format(divinityConfig.DivinityEndFloor) or 'Off'
            end
        end
        if battleFloor then
            if not foundFloor then
                lastFloorText=('Floor %d · Show Battle'):format(battleFloor)
                foundFloor=true
            end
            local target=divinityConfig.DivinityEndFloor
            if not ending and not restartPending and not ctx.app.divinityAutoEndUsed
                and divinityConfig.DivinityAutoEnd and target and battleFloor>=target then
                endDivinityRun(battleFloor)
            end
        end
        if not divinityConfig.DivinityAutoStartIdle or battleFloor or runVisible or ending or restartPending then
            idleSince=nil
        else
            local now=os.clock()
            idleSince=idleSince or now
            if now-idleSince>=60 then
                idleSince=now
                local remote=findRemote('TowerAction')
                if remote and remote:IsA('RemoteFunction') then
                    startDivinityRun(remote,lastEndedFloor)
                else
                    endStatus.Text='Auto Start · TowerAction unavailable'
                end
            end
        end
        if foundFloor then
            floorStatus.Text=lastFloorText
        else
            local message=foundWindow and 'Floor text not detected' or 'Divinity floor text not detected'
            floorStatus.Text=lastFloorText and (lastFloorText..' · last seen\n'..message) or message
        end
    end

    local inspectionPending=false
    local function scheduleInspection()
        if inspectionPending then return end
        inspectionPending=true
        task.delay(.08,function()
            inspectionPending=false
            inspectVisibleTowers()
        end)
    end

    local function registerTowerWindow(instance)
        if instance.Name=='Tower' and not towerWindows[instance]
            and (instance:IsA('GuiObject') or instance:IsA('LayerCollector')) then
            local property=instance:IsA('LayerCollector') and 'Enabled' or 'Visible'
            towerWindows[instance]=trackUI(instance:GetPropertyChangedSignal(property):Connect(scheduleInspection))
            scheduleInspection()
        end
    end
    trackUI(playerGui.DescendantAdded:Connect(registerTowerWindow))
    trackUI(playerGui.DescendantRemoving:Connect(function(instance)
        local connection=towerWindows[instance]
        if connection then
            towerWindows[instance]=nil
            disconnectUI(connection)
        end
    end))
    for _,instance in ipairs(playerGui:GetDescendants()) do
        registerTowerWindow(instance)
    end

    local remotes=game:GetService('ReplicatedStorage'):FindFirstChild('Remotes')
    local towerEvent=remotes and remotes:FindFirstChild('TowerEvent')
    if towerEvent and towerEvent:IsA('RemoteEvent') then
        trackUI(towerEvent.OnClientEvent:Connect(scheduleInspection))
    end

    task.spawn(function()
        while lifecycle.alive do
            inspectVisibleTowers()
            task.wait(4)
        end
    end)
end

section('Boss Rush','Boss Rush')
addToggle('Boss Rush','Auto Boss Rush','RushRunning')
addDropdown('Boss Rush','Boon selection','rushBoons',{'Safe','Balanced','Most Marks'})
local rushLive=addStatus('Boss Rush','Status','Ready')
local rushProgress=addStatus('Boss Rush','Wave / rewards','No active run')
section('Boss Rush','Last 5 runs · server elapsed time')
local rushHistory={}
for i=1,ctx.app.runHistoryLimit do rushHistory[i]=addStatus('Boss Rush','Run #'..i,i==1 and 'No completed runs yet' or '--')end
section('Hardcore','Hourly Hardcore Raids')
addToggle('Hardcore','Auto Hardcore Raids','HardcoreRunning')
addToggle('Hardcore','Green Saiyan · reset xx:45','hardcore_broly_hc')
addToggle('Hardcore','Destroyer Cat · reset xx:10','hardcore_beerus_hc')
addToggle('Hardcore','Wheel General · reset xx:25','hardcore_wheel_hc')
local hardcoreLive=addStatus('Hardcore','Status','Ready')
local hardcoreTimers={}
for _,id in ipairs(hardcoreIds)do hardcoreTimers[id]=addStatus('Hardcore',id,'Not selected / ready')end
section('Hunt','Guild Hunt Solo')
addToggle('Hunt','Auto Guild Hunt','HuntRunning')
local huntLive=addStatus('Hunt','Status','Ready')
local huntProgress=addStatus('Hunt','Wave / checkpoint','—')
addInput('Hunt','Cash out after cleared wave','huntCashOut','10')
section('Config','Profiles')
local nameBox=addInput('Config','Profile name','ProfileName','Default')
local savedDrop
savedDrop=addAction('Config','Saved profiles','SELECT',function()
    openMenu(savedDrop,profile.storedNames,function(_,name)
        flags.ProfileName=name;repaintControls()
    end)
end)
dropdownChevron(savedDrop)
addAction('Config','Save profile','SAVE',function() ctx.saveProfile(flags.ProfileName) end)
addAction('Config','Load profile','LOAD',function() ctx.loadProfile(flags.ProfileName) end)
addAction('Config','Delete profile','DELETE',function() ctx.deleteProfile(flags.ProfileName) end)
local configStatus=addStatus('Config','Storage','Ready')
local configAuto=addStatus('Config','Auto Load','None')
section('Settings','Server')
addAction('Settings','Rejoin same server','REJOIN',ctx.rejoinServer)
addAction('Settings','Hop server','HOP',function()app.hopServer()end)
local serverHopStatus=addStatus('Settings','Server selection',app.serverHop.status)
addToggle('Settings','Anti-AFK','antiAfk')
addToggle('Settings','Auto execute after hop','autoExecuteOnHop')
section('Frenzy','Treasure Frenzy')
addToggle('Frenzy','Auto collect chests','autoFrenzy')
addDropdown('Frenzy','Chest movement','frenzyMovement',{'Walk','Underground (11)'})
addDropdown('Frenzy','Chest collection time','frenzyTiming',{'After xx:10','Each wave'})
local frenzyLive=addStatus('Frenzy','Chest collection','Off')
addToggle('Frenzy','Underground visibility test (11 studs)','ManualUnderground')
local burrowLive=addStatus('Frenzy','Underground test','Off')
local frenzyCount=addStatus('Frenzy','Current hourly event','Waiting for server count')
section('Frenzy','History')
local frenzyTotals=addStatus('Frenzy','Confirmed totals','0')
local frenzyHistory={}
for i=1,12 do frenzyHistory[i]=addStatus('Frenzy','Event #'..i,i==1 and 'No recorded events yet' or '--')end
section('Settings','Realm potions')
addToggle('Settings','Auto Realm potion','autoRealm')
addDropdown('Settings','Realm potion','realmPotion',{'Random','Ice','Flame','Hunter','Kimetsu','TYBW','Dragon'})
local realmLive=addStatus('Settings','Realm status','Off')
section('Settings','Performance')
addToggle('Settings','Boost FPS','boostFps')
addToggle('Settings','No Render 3D','noRender')
local graphicsStatus=addStatus('Settings','Graphics status','Off')
section('Settings','Appearance')
addDropdown('Settings','Theme','AO_UI_Theme',{'Midnight','Ocean','Violet','Emerald','Rose','Light'})
do
    local sizePreset
    sizePreset=addAction('Settings','Interface size','AUTO',function()openSizeMenu(sizePreset)end)
    sizePreset.Name='WindowSizePreset';dropdownChevron(sizePreset)
    local scaleRow=row('Settings','Size adjustment')
    local scaleControls=make('Frame',scaleRow,{Name='WindowScaleControls',BackgroundTransparency=1,
        Position=UDim2.new(1,-156,.5,-16),Size=UDim2.fromOffset(146,32)})
    responsiveRows[scaleRow].kind='windowScale';responsiveRows[scaleRow].controls=scaleControls
    local smaller=uiButton(scaleControls,'-',UDim2.fromOffset(32,32));smaller.Name='WindowSizeDecrease'
    local scaleValue=newText(scaleControls,'100%',12,true);scaleValue.Name='WindowScaleValue'
    scaleValue.Position=UDim2.fromOffset(36,0);scaleValue.Size=UDim2.fromOffset(74,32);scaleValue.TextXAlignment=Enum.TextXAlignment.Center
    local larger=uiButton(scaleControls,'+',UDim2.fromOffset(32,32));larger.Name='WindowSizeIncrease';larger.Position=UDim2.fromOffset(114,0)
    local function stepScale(step)
        local current=tonumber(flags.AO_UI_WindowScale)or 0
        if current==0 then current=UIS.TouchEnabled and 80 or 100 end
        setFlag('AO_UI_WindowScale',math.clamp(current+step,55,125))
    end
    trackUI(smaller.Activated:Connect(function()stepScale(-5)end))
    trackUI(larger.Activated:Connect(function()stepScale(5)end))
    widgets[#widgets+1]=function()
        local percent=tonumber(flags.AO_UI_WindowScale)or 0
        sizePreset.Text=percent==0 and 'Auto'or(percent..'%')
        scaleValue.Text=percent==0 and('Auto '..(UIS.TouchEnabled and '80%'or'100%'))or(percent..'%')
    end
end

local transparencyRow=row('Settings','Transparency')
responsiveRows[transparencyRow].kind='transparency'
local transparencyText=newText(transparencyRow,'15%',12,true)
transparencyText.Position=UDim2.new(1,-42,0,0)
transparencyText.Size=UDim2.new(0,32,1,0)
transparencyText.TextXAlignment=Enum.TextXAlignment.Right
local slider=make('TextButton',transparencyRow,{
    Name='TransparencySlider',Text='',AutoButtonColor=false,
    BackgroundTransparency=1,Position=UDim2.new(1,-176,.5,-16),
    Size=UDim2.fromOffset(124,32),BorderSizePixel=0,
})
local track=make('Frame',slider,{
    Position=UDim2.new(0,0,.5,-3),Size=UDim2.new(1,0,0,6),BorderSizePixel=0,
})
corner(track,3);skin(track,'BackgroundColor3','row')
local fill=make('Frame',track,{Size=UDim2.new(15/65,0,1,0),BorderSizePixel=0})
corner(fill,3);fill.BackgroundColor3=Color3.fromRGB(255,255,255)
make('UIGradient',fill,{Color=ColorSequence.new({ColorSequenceKeypoint.new(0,Color3.fromRGB(177,126,245)),ColorSequenceKeypoint.new(.5,Color3.fromRGB(98,180,252)),ColorSequenceKeypoint.new(1,Color3.fromRGB(77,217,181))})})
local knob=make('Frame',slider,{
    AnchorPoint=Vector2.new(.5,.5),Position=UDim2.new(15/65,0,.5,0),
    Size=UDim2.fromOffset(14,14),BorderSizePixel=0,
})
corner(knob,7);skin(knob,'BackgroundColor3','accent')
updateTransparencyLabel=function(value)
    local ratio=value/.65
    transparencyText.Text=tostring(math.floor(value*100+.5))..'%'
    fill.Size=UDim2.new(ratio,0,1,0)
    knob.Position=UDim2.new(ratio,0,.5,0)
end
local sliderInput=nil
local function adjustTransparency(x)
    if slider.AbsoluteSize.X<=0 then return end
    local ratio=math.clamp((x-slider.AbsolutePosition.X)/slider.AbsoluteSize.X,0,1)
    local value=math.floor(ratio*65+.5)
    if value~=flags.AO_UI_Transparency then setFlag('AO_UI_Transparency',value) end
end
slider.InputBegan:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1
        or input.UserInputType==Enum.UserInputType.Touch then
        sliderInput=input
        adjustTransparency(input.Position.X)
    end
end)

section('Settings','Script')
addAction('Settings','Unload script and UI','UNLOAD',function() state.stop() end)

-- Responsive window interaction: all coordinates are clamped to the viewport.
local dragging=false
local resizing=false
local originMouse,originPosition,dragTouch
local resizeOrigin,resizeWidth,resizeHeight
local resizeHandle=uiButton(main,'◢',UDim2.fromOffset(30,30))
resizeHandle.Name='ResizeHandle';resizeHandle.Position=UDim2.new(1,-32,1,-32)
resizeHandle.ZIndex=20;resizeHandle.BackgroundTransparency=1
surfaces[resizeHandle]=nil
local function pointer(input)
    return input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch
end
cancelInteraction=function()
    dragging=false;resizing=false;dragTouch=nil;sliderInput=nil
end
local function movedPosition(x,y)
    local view=viewport()
    local width=main.Size.X.Offset*scale.Scale
    local height=main.Size.Y.Offset*scale.Scale
    local maxX=math.max(0,view.X-width);local maxY=math.max(0,view.Y-height)
    window.x=maxX>0 and math.clamp(x,0,maxX)/maxX or 0
    window.y=maxY>0 and math.clamp(y,0,maxY)/maxY or 0
    sizeForDevice()
end
header.InputBegan:Connect(function(input)
    if pointer(input) then
        dragging=true;resizing=false
        dragTouch=input.UserInputType==Enum.UserInputType.Touch and input or nil
        originMouse=input.Position;originPosition=main.Position
    end
end)
resizeHandle.InputBegan:Connect(function(input)
    if pointer(input) and not window.minimized then
        resizing=true;dragging=false
        dragTouch=input.UserInputType==Enum.UserInputType.Touch and input or nil
        resizeOrigin=input.Position;resizeWidth=window.width;resizeHeight=window.height
    end
end)
local dragMove=trackUI(UIS.InputChanged:Connect(function(input)
    if not root.Enabled then cancelInteraction();return end
    if sliderInput and (input==sliderInput or input.UserInputType==Enum.UserInputType.MouseMovement) then
        adjustTransparency(input.Position.X)
    elseif (dragging or resizing) and (input==dragTouch or input.UserInputType==Enum.UserInputType.MouseMovement) then
        if dragging then
            movedPosition(originPosition.X.Offset+input.Position.X-originMouse.X,
                originPosition.Y.Offset+input.Position.Y-originMouse.Y)
        else
            window.width=math.clamp(resizeWidth+(input.Position.X-resizeOrigin.X)/scale.Scale,600,1200)
            window.height=math.clamp(resizeHeight+(input.Position.Y-resizeOrigin.Y)/scale.Scale,420,1000)
            sizeForDevice()
        end
    end
end))
local dragEnd=trackUI(UIS.InputEnded:Connect(function(input)
    if input==sliderInput then sliderInput=nil end
    if input==dragTouch or input.UserInputType==Enum.UserInputType.MouseButton1 then
        if (dragging or resizing) and not window.minimized then saveGeometry() end
        dragging=false;resizing=false;dragTouch=nil
    end
end))
local function setWindowVisible(show)
    window.visibilityRevision=(window.visibilityRevision or 0)+1
    local token=window.visibilityRevision
    window.visible=show
    cancelInteraction();suspendOverlays();
    if show then
        root.Enabled=true;shadow.Visible=true;sizeForDevice()
        local target=main.Position
        main.Position=UDim2.fromOffset(target.X.Offset,target.Y.Offset+12)
        animate(main,{Position=target},.18)
        repaintControls()
        if window.refreshOverview then window.refreshOverview()end
        pumpToast()
    else
        releaseOwnFocus()
        delay(.16,function()
            if not lifecycle.alive or token~=window.visibilityRevision then return end
            root.Enabled=false;shadow.Visible=false
        end)
    end
end
local touchRoot=make('ScreenGui',playerGui,{
    Name='AnimeDuelScriptToggle',ResetOnSpawn=false,IgnoreGuiInset=true,
    ZIndexBehavior=Enum.ZIndexBehavior.Sibling,DisplayOrder=9901,Enabled=UIS.TouchEnabled==true,
})
local touchToggle=uiButton(touchRoot,'',UDim2.fromOffset(46,40))
touchToggle.Name='TouchWindowToggle'
local touchGameIcon=make('ImageLabel',touchToggle,{Name='GameIcon',BackgroundTransparency=1,Position=UDim2.fromOffset(4,4),Size=UDim2.new(1,-8,1,-8),Image=state.gameIcon or '',ScaleType=Enum.ScaleType.Crop})
corner(touchGameIcon,8)
touchToggle.Position=UDim2.new(1,-54,0,54)
touchToggle.MouseButton1Click:Connect(function()
    if lifecycle.alive then setWindowVisible(not window.visible) end
end)
local hotkey=trackUI(UIS.InputBegan:Connect(function(input,used)
    if not used and input.KeyCode==Enum.KeyCode.RightShift and state.alive then
        setWindowVisible(not window.visible)
    elseif menu.Visible and (input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch) then
        local point=input.Position
        local function contains(object)
            if not object then return false end
            local position,size=object.AbsolutePosition,object.AbsoluteSize
            return point.X>=position.X and point.Y>=position.Y and point.X<=position.X+size.X and point.Y<=position.Y+size.Y
        end
        -- The anchor's own Activated handler closes it; do not close then reopen on the same tap.
        if not contains(menu) and not contains(menuData and menuData.anchor) then hideMenu() end
    end
end))
trackUI(root:GetPropertyChangedSignal('Enabled'):Connect(function()
    if window.visible~=root.Enabled then
        window.visibilityRevision=(window.visibilityRevision or 0)+1
        window.visible=root.Enabled
        local tween=lifecycle.tweens[main]
        if tween then tween:Cancel();lifecycle.tweens[main]=nil end
    end
    if not root.Enabled then cancelInteraction();suspendOverlays(); end
    shadow.Visible=root.Enabled
end))
hide.MouseButton1Click:Connect(function()
    cancelInteraction();suspendOverlays();
    local position=main.Position
    window.minimized=not window.minimized
        local height=window.minimized and 48 or window.shownHeight
    local view=viewport()
    window.y=math.clamp(position.Y.Offset/math.max(1,view.Y-height*scale.Scale),0,1)
    sizeForDevice()
    local target=main.Size
    main.Size=UDim2.fromOffset(window.shownWidth,window.minimized and height+12 or height-12)
    animate(main,{Size=target},.18)
    hide.Text=window.minimized and '▢' or '—'
end)
dismiss.MouseButton1Click:Connect(function() setWindowVisible(false) end)
tooltip(hide,'Minimize the window. Automation keeps running.')
tooltip(dismiss,'Hide this window. Press Right Shift to show it again.')
tooltip(resizeHandle,'Drag to resize. Size and position are saved with the profile.')
local stopWrapper
local function destroyUI(removeRoot)
    if not lifecycle.alive then return end
    lifecycle.alive=false;toast.generation=toast.generation+1;toast.queue={}
    cancelInteraction();suspendOverlays()
    for connection in pairs(lifecycle.connections) do disconnectUI(connection) end
    for obj,tween in pairs(lifecycle.tweens) do tween:Cancel();lifecycle.tweens[obj]=nil end
    if touchRoot.Parent then touchRoot:Destroy() end
    if state.gui==root then state.gui=nil end
    if state.__animeUiDestroy==destroyUI then state.__animeUiDestroy=nil end
    if state.stop==stopWrapper then state.stop=state.__animeUiStopBase end
    if removeRoot~=false and root.Parent then root:Destroy() end
end
trackUI(root.Destroying:Connect(function() destroyUI(false) end))
local stopEverything=state.__animeUiStopBase or state.stop
state.__animeUiStopBase=stopEverything
state.__animeUiDestroy=destroyUI
stopWrapper=function()
    stopEverything()
    destroyUI(true)
end
state.stop=stopWrapper
-- Lay out controls by their role; narrow screens do not stretch every control into a second row.
applyResponsiveLayout=function()
    local compact=window.compact
    local width=window.shownWidth
    local contentWidth=width-22
    window.contentWidth=contentWidth
    sidebar.Position=UDim2.fromOffset(0,48)
    sidebar.Size=UDim2.new(1,0,0,40)
    sidebar.AutomaticCanvasSize=Enum.AutomaticSize.X
    sidebar.ScrollingDirection=Enum.ScrollingDirection.X
    navLayout.FillDirection=Enum.FillDirection.Horizontal
    navLayout.HorizontalAlignment=Enum.HorizontalAlignment.Left
    navPadding.PaddingTop=UDim.new(0,4);navPadding.PaddingLeft=UDim.new(0,8)
    for name,button in pairs(navButtons)do
        button.Size=UDim2.fromOffset(#name*6+48,32)
    end
    body.Position=UDim2.fromOffset(0,89)
    body.Size=UDim2.new(1,0,1,-113)
    sidebar.Visible=not window.minimized;body.Visible=not window.minimized
    divider.Visible=not window.minimized
    if window.footer then
        window.footer.Visible=not window.minimized
        window.footerHint.Size=UDim2.new(.6,compact and -2 or -30,0,14)
    end
    sessionBadge.Visible=not compact
    bigTitle.Size=UDim2.new(1,-176,0,19)
    performanceStats.Visible=width>=300
    resizeHandle.Visible=not window.minimized and not compact
    for r,entry in pairs(responsiveRows)do
        r.Size=UDim2.new(1,-2,0,entry.kind=='status'and 58 or 44)
        entry.label.Position=UDim2.fromOffset(10,4)
        entry.label.Size=UDim2.new(1,-20,1,-8)
        if entry.kind=='status'then
            entry.label.Position=UDim2.fromOffset(10,7);entry.label.Size=UDim2.new(1,-20,0,16)
            entry.value.Position=UDim2.fromOffset(10,27);entry.value.Size=UDim2.new(1,-20,0,0)
        elseif entry.kind=='toggle'then
            entry.label.Size=UDim2.new(1,-78,1,-8)
            entry.control.Position=UDim2.new(1,-58,.5,-18);entry.control.Size=UDim2.fromOffset(48,36)
        elseif entry.kind=='windowScale'then
            entry.controls.Size=UDim2.fromOffset(146,32)
            if contentWidth>=300 then
                entry.label.Size=UDim2.new(1,-176,1,-8)
                entry.controls.Position=UDim2.new(1,-156,.5,-16)
            else
                r.Size=UDim2.new(1,-2,0,64)
                entry.label.Size=UDim2.new(1,-20,0,18)
                entry.controls.Position=UDim2.new(1,-156,0,26)
            end
        elseif entry.kind=='transparency'then
            if contentWidth>=300 then
                entry.label.Size=UDim2.new(1,-200,1,-8)
                transparencyText.Position=UDim2.new(1,-42,0,0);transparencyText.Size=UDim2.new(0,32,1,0)
                slider.Position=UDim2.new(1,-176,.5,-16);slider.Size=UDim2.fromOffset(124,32)
            else
                r.Size=UDim2.new(1,-2,0,60)
                entry.label.Position=UDim2.fromOffset(10,5);entry.label.Size=UDim2.new(1,-62,0,18)
                transparencyText.Position=UDim2.new(1,-42,0,5);transparencyText.Size=UDim2.fromOffset(32,18)
                slider.Position=UDim2.fromOffset(10,28);slider.Size=UDim2.new(1,-20,0,26)
            end
        elseif entry.control then
            local controlWidth=math.min(144,math.max(112,math.floor(contentWidth*.42)))
            entry.label.Size=UDim2.new(1,-controlWidth-30,1,-8)
            entry.control.Position=UDim2.new(1,-controlWidth-10,.5,-14)
            entry.control.Size=UDim2.fromOffset(controlWidth,28)
        end
    end
    if window.reflowCards then window.reflowCards(contentWidth)end
end
sizeForDevice()
local function showStatus(widget,value)
    if widget and widget.Parent and widget.Text~=value then widget.Text=value end
end
local function refreshOverview()
    if not lifecycle.alive or not root.Enabled or window.minimized then return end
    pumpToast()
    local app=ctx.app
    local running=(app.ex.enabled and 1 or 0)+(app.rush.enabled and 1 or 0)+(app.story.enabled and 1 or 0)+(app.dungeon.enabled and 1 or 0)+(app.hardcore.enabled and 1 or 0)+(app.hunt.enabled and 1 or 0)
    showStatus(sessionBadge,running>0 and (running..' ACTIVE') or 'STANDBY')
    -- Background events update model state immediately. Formatting hidden histories is unnecessary.
    if selectedTab=='Boss'then
    showStatus(bossLive,app.story.status)
    local selectedCount,readyCount,coolingCount=0,0,0
    for _,boss in ipairs(ctx.storyBosses) do
        local remaining=(app.story.cooldowns[ctx.cooldownKey(boss.id,boss.secret and 'Secret' or app.config.storyDifficulty)] or 0)-os.clock()
        local selected=app.config['story_'..boss.key]
        cooldownLabels[boss.id].Parent.Visible=selected or remaining>0
        if selected then
            selectedCount=selectedCount+1
            if remaining>0 then coolingCount=coolingCount+1 else readyCount=readyCount+1 end
        end
        showStatus(cooldownLabels[boss.id],remaining>0 and ctx.cooldownText(remaining) or 'No known cooldown')
    end
    elseif selectedTab=='Frenzy'then
    showStatus(burrowLive,app.burrow.status)
    showStatus(frenzyLive,app.frenzy.status)
    local f=app.frenzy
    showStatus(frenzyCount,tostring(f.count or 0)..' / 24 collected')
    local total,recent,unknown=f.historyTotals()
    showStatus(frenzyTotals,total..' recorded / '..recent..' in last 12h / '..unknown..' events without server count'..(f.historySaved==false and ' / Session only: file storage unavailable' or ''))
    for i,label in ipairs(frenzyHistory)do
        local item=f.history[i]
        label.Parent.Visible=item~=nil or i==1
        if item then
            local stamp=os.date('!%d/%m %H:%M',item.slot*3600+7*3600)..' VN'
            showStatus(label,stamp..' / '..(item.confirmed~=nil and (item.confirmed..' / 24 confirmed')or'Unknown server count')..' / '..item.observed..' prompt receipts')
        else showStatus(label,i==1 and 'No recorded events yet' or '--')end
    end
    elseif selectedTab=='EX'then
    showStatus(exLive,app.ex.status)
    showStatus(exRewards,(app.ex.paid and (tostring(app.ex.paid)..' / '..tostring(app.ex.cap or 600)..' daily cores')or'Waiting for game state')..' / '..app.ex.wins..' wins / '..app.ex.losses..' losses')
    elseif selectedTab=='Boss Rush'then
    showStatus(rushLive,app.rush.status)
    local rr=app.rush.view and app.rush.view.run
    showStatus(rushProgress,rr and ((rr.label or ('Step '..rr.step))..' / '..rr.phase..' / '..tostring(rr.earned or 0)..' Marks') or 'No active run')
    for i,label in ipairs(rushHistory)do
        local item=app.rush.history[i]
        if item then
            local elapsed=item.seconds and string.format('%dm %.1fs',math.floor(item.seconds/60),item.seconds%60)or'Time unavailable'
            showStatus(label,(item.cleared and 'CLEAR' or 'DEFEAT')..' / '..elapsed..' / Wave '..tostring(item.wave or '?')..' / '..tostring(item.earned or 0)..' Marks')
        else showStatus(label,i==1 and 'No completed runs yet' or '--')end
    end
    elseif selectedTab=='Hunt'then
    showStatus(huntLive,app.hunt.status)
    local hr=app.hunt.view and app.hunt.view.run
    showStatus(huntProgress,hr and ('Wave '..hr.wave..' / '..hr.phase..' / '..hr.cleared..' cleared')or'No active hunt')
    elseif selectedTab=='Hardcore'then
    showStatus(hardcoreLive,app.hardcore.status)
    local serverNow=0
    pcall(function()serverNow=Workspace:GetServerTimeNow()end)
    for _,id in ipairs(hardcoreIds)do
        local wait=app.hardcore.waits[id]
        local text='Not selected / ready'
        if wait then
            local remaining=math.max(0,math.ceil(wait.at-serverNow))
            text=wait.kind=='reset' and ('Milestones complete · RESET in '..ctx.cooldownText(remaining)) or ('Fight rejected · RETRY in '..ctx.cooldownText(remaining))
        end
        showStatus(hardcoreTimers[id],text)
    end
    elseif selectedTab=='Dungeon'then
        if dungeonUI.active=='Overview'then
    showStatus(dungeonLive,app.dungeon.status)
    showStatus(dungeonTravel,app.dungeon.travelStatus or 'Auto — checking area')
    local dr=app.dungeon.view and app.dungeon.view.run
    showStatus(dungeonProgress,dr and ('Room '..tostring(dr.room)..' / '..tostring(dr.phase)) or 'No active Dungeon')
    if dr then local alive,average=ctx.dungeonVitals(dr);showStatus(dungeonHealth,alive..' alive / '..math.floor(average*100+.5)..'% HP') else showStatus(dungeonHealth,'--') end
        elseif dungeonUI.active=='History'then
    for i,label in ipairs(dungeonHistory) do
        local item=app.dungeon.history[i]
        label.Parent.Visible=item~=nil or i==1
        if item then
            local seconds=math.floor(item.seconds)
            showStatus(label,tostring(item.difficulty or '?')..' · '..tostring(item.reason)..' · '..string.format('%02d:%02d',math.floor(seconds/60),seconds%60)..' · '..tostring(item.cleared or '?')..' rooms\n'..item.rewards)
        else showStatus(label,'No completed runs yet') end
    end
        elseif dungeonUI.active=='Settings'then
            showStatus(priorityLive,app.priority.status)
            local capacity,used,free=app.battleSlots()
            showStatus(slotsLive,used..' / '..capacity..' busy · '..free..' free')
        end
    elseif selectedTab=='Settings'then
        showStatus(realmLive,app.realm.status)
        showStatus(graphicsStatus,app.graphics.status)
        showStatus(serverHopStatus,app.serverHop.status)
    elseif selectedTab=='Config'then
        showStatus(configStatus,app.profiles.status)
        showStatus(configAuto,app.profiles.auto or 'OFF')
    end
end
window.refreshOverview=refreshOverview

repaintControls()
refreshOverview()
return {Repaint=repaintControls,Refresh=refreshOverview,Root=root,Notify=notify,Destroy=destroyUI,ClearNotifications=clearNotifications}
end
return Library

end)()
local ui
local uiState={alive=true,connections={},gameIcon='rbxthumb://type=GameIcon&id='..tostring(game.GameId or game.PlaceId)..'&w=150&h=150'}
local uiFlags={}
local profileView={}
local flagKeys={AO_UI_WindowScale='windowScale',AO_UI_Theme='theme',AO_UI_Transparency='transparency',AO_UI_WindowW='windowW',AO_UI_WindowH='windowH',AO_UI_WindowX='windowX',AO_UI_WindowY='windowY'}
local function syncUI()
    uiFlags.DivinityEndFloor=app.config.DivinityEndFloor or ''
    uiFlags.DivinityAutoEnd=app.config.DivinityAutoEnd==true
    uiFlags.DivinityRestartAfterEnd=app.config.DivinityRestartAfterEnd==true
    uiFlags.DivinityAutoStartIdle=app.config.DivinityAutoStartIdle==true
    for key,configKey in pairs(flagKeys) do uiFlags[key]=app.config[configKey] end
    for _,key in ipairs({'exSelection','exStage','exAutoEquip','exStopAtCap','boostFps','noRender','frenzyMovement','frenzyTiming','autoFrenzy','rushBoons','dungeonMovement','dungeonWalk','autoRealm','realmPotion','huntCashOut','farm','bossFarm','delay','timeout','autoRealm','antiAfk','autoExecuteOnHop','pauseForRift','sequenceBossDungeon','storyDifficulty','dungeonDifficulty','dungeonPath','dungeonCashOut','dungeonTeam','dungeonReserves'}) do uiFlags[key]=app.config[key] end
    uiFlags.DungeonCollectionRevision=app.dungeon.collection.revision..'/'..app.dungeon.collection.status
    for _,id in ipairs(hardcoreIds)do uiFlags['hardcore_'..id]=app.config['hardcore_'..id]end
    uiFlags.ManualUnderground=app.burrow.enabled
    uiFlags.ExRunning=app.ex.enabled
    uiFlags.RushRunning=app.rush.enabled
    uiFlags.HuntRunning=app.hunt.enabled
    uiFlags.HardcoreRunning=app.hardcore.enabled
    uiFlags.DungeonRunning=app.dungeon.enabled;uiFlags.DraftRunning=app.enabled;uiFlags.ClimbRunning=app.climb.enabled;uiFlags.BossRunning=app.story.enabled
    local selection={}
    for _,boss in ipairs(storyBosses) do selection[#selection+1]=app.config['story_'..boss.key] and '1' or '0' end
    uiFlags.BossSelectionRevision=table.concat(selection)
    profileView.currentProfile=app.profiles.current;profileView.storedNames=app.profiles.names
    if uiFlags.ProfileName==nil then uiFlags.ProfileName=app.profiles.current end
end
local function setUIFlag(key,value)
    uiFlags.InputRevision=(tonumber(uiFlags.InputRevision) or 0)+1
    if key=='ManualUnderground' then app.setBurrow(value);return end
    if key=='ProfileName' then uiFlags[key]=value;return end
    if key=='DivinityEndFloor' then
        local floor=tonumber(value)
        if floor and floor%1==0 and floor>=1 and floor<=100000 then
            app.config.DivinityEndFloor=floor
        elseif value:match('^%s*$') then
            app.config.DivinityEndFloor=nil
            app.config.DivinityAutoEnd=false
        end
        redraw()
        return
    end
    local modes={ExRunning='ex',RushRunning='rush',HuntRunning='hunt',HardcoreRunning='hardcore',DraftRunning='draft',ClimbRunning='climb',BossRunning='story',DungeonRunning='dungeon'}
    if modes[key] then if value then app.start(modes[key]) else app.stop(modes[key]) end;return end
    local configKey=flagKeys[key] or key
    local range=ranges[configKey]
    if range then
        local number=tonumber(value)
        if number and number==number and number>=range[1] and number<=range[2] and(configKey~='windowScale'or number==0 or number>=55)then app.config[configKey]=range[3] and math.floor(number) or number end
    elseif configKey=='boostFps'or configKey=='noRender'then
        if type(value)=='boolean'then app.config[configKey]=value;app.applyPerformance()end
    elseif configKey=='exSelection'then
        if type(value)=='string'then app.config.exSelection=cleanExSelection(value);app.ex.cursor=0 end
    elseif configKey=='exStage'then
        if table.find(exStages,value)then app.config.exStage=value;app.ex.equipped=nil end
    elseif configKey=='dungeonMovement' then
        if table.find({'Auto','Teleport','Walk'},value)then app.config.dungeonMovement=value;app.cancelDungeonWalk()end
    elseif configKey=='frenzyMovement' then
        if table.find({'Walk','Underground (11)'},value)then app.config.frenzyMovement=value end
    elseif configKey=='frenzyTiming' then
        if table.find({'Each wave','After xx:10'},value)then app.config.frenzyTiming=value end
    elseif configKey=='rushBoons' then
        if table.find({'Safe','Balanced','Most Marks'},value) then app.config.rushBoons=value end
    elseif configKey=='realmPotion' then
        if table.find({'Random','Ice','Flame','Hunter','Kimetsu','TYBW','Dragon'},value) then app.config.realmPotion=value end
    elseif configKey=='dungeonPath' then
        if table.find({'Balanced','Loot','Safe'},value) then app.config.dungeonPath=value end
    elseif configKey=='dungeonDifficulty' then
        if table.find({'Normal','Hard','Nightmare'},value) then app.config.dungeonDifficulty=value end
    elseif configKey=='dungeonTeam' or configKey=='dungeonReserves' then
        app.config[configKey]=tostring(value)
    elseif configKey=='theme' then
        if themesAllowed[value] then app.config.theme=value end
    elseif configKey=='storyDifficulty' then
        if table.find(storyDifficulties,value) then app.config.storyDifficulty=value end
    elseif type(app.config[configKey])=='boolean' and type(value)=='boolean' then
        app.config[configKey]=value
        if configKey=='dungeonWalk' and not value then app.cancelDungeonWalk()end
    end
    redraw()
end
function app.destroy()
    if not app.alive then return end
    app.config.boostFps=false;app.config.noRender=false;app.applyPerformance()
    app.stop();app.alive=false;uiState.alive=false
    if app.frenzy and app.frenzy.cancel then app.frenzy.cancel()end
    if app.afk.release then pcall(app.afk.release);app.afk.release=nil end
    if ui then ui.Destroy() end
    for _,connection in ipairs(app.connections) do connection:Disconnect() end
    table.clear(app.connections)
end
uiState.stop=function()app.destroy()end
syncUI()
ui=UILibrary.Create({app=app,state=uiState,profile=profileView,flags=uiFlags,playerGui=playerGui,
    Workspace=Workspace,UIS=UIS,GuiService=GuiService,env=env,setFlag=setUIFlag,
    dungeonVitals=dungeonVitals,storyBosses=storyBosses,cooldownKey=storyCooldownKey,cooldownText=cooldownText,
    saveProfile=function(name)app.saveProfile(name);redraw()end,
    loadProfile=function(name)app.loadProfile(name);redraw()end,
    deleteProfile=function(name)app.deleteProfile(name);redraw()end,
    setAutoProfile=function(name)app.setAutoProfile(name);redraw()end,
    clearAutoProfile=function()app.clearAutoProfile();redraw()end,
    rejoinServer=function()app.requestReconnect(true)end,
    saveAppearance=function()
        for key,configKey in pairs(flagKeys) do if key~='AO_UI_Theme' and key~='AO_UI_Transparency' then app.config[configKey]=uiFlags[key] end end
    end,
})
app.Root=ui.Root;app.ui=ui
app.applyPerformance()
render=function()if ui and app.alive then syncUI();ui.Repaint();ui.Refresh()end end
redraw()
setStatus('Ready — Native UI / independent mode controls')
monitorConnection()
task.delay(3,app.realm.monitor)
task.delay(1,app.frenzy.monitor)
app.refreshDungeonCollection()
if autoLoaded then app.restoreSavedModes() end

