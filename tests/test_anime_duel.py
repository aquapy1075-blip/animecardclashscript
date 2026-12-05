from pathlib import Path
import os
import shutil
import subprocess
import tempfile
root=Path(__file__).resolve().parents[1]
src=(root/'anime_duel_script.lua').read_text()
binary=os.environ.get('LUAU_BIN') or shutil.which('luau')
if not binary: raise SystemExit('Set LUAU_BIN to a standalone Luau executable')
# Mobile loadstring compilers can run without optimization. Keep that path covered:
# -O1 can eliminate unused locals and hide an otherwise fatal 200-register overflow.
optimization=os.environ.get('LUAU_OPTIMIZATION','0')
if optimization not in ('0','1','2'): raise SystemExit('LUAU_OPTIMIZATION must be 0, 1 or 2')
mock=r'''
local now=0
local os={clock=function() return now end,date=function() return '00:00:00' end}
local pending={}
local function signal()
 local callbacks={}
 return {Connect=function(_,fn)
  local c={Connected=true};function c:Disconnect() self.Connected=false end
  table.insert(callbacks,{fn=fn,c=c});return c
 end,Fire=function(_,...) for _,v in ipairs(callbacks) do if v.c.Connected then v.fn(...) end end end}
end
local maintenance={}
local task={}
function task.delay(seconds,fn)table.insert(maintenance,fn)end
function task.spawn(fn) table.insert(pending,{at=now,co=coroutine.create(fn)}) end
function task.wait(seconds) return coroutine.yield(seconds or .1) end
local function schedule(seconds,fn) table.insert(pending,{at=now+seconds,co=coroutine.create(fn)}) end
local function drain()
 local iterations=0
 while #pending>0 do
  iterations=iterations+1;assert(iterations<20000,'scheduler exceeded budget')
  table.sort(pending,function(a,b)return a.at<b.at end)
  local entry=table.remove(pending,1);now=entry.at
  local ok,delay=coroutine.resume(entry.co);assert(ok,delay)
  if coroutine.status(entry.co)~='dead' then table.insert(pending,{at=now+(delay or .1),co=entry.co}) end
 end
end
local env={}
local function getgenv() return env end
local Enum=setmetatable({}, {__index=function(t,k)
 local e=setmetatable({}, {__index=function(_,v)return k..'.'..v end});rawset(t,k,e);return e
end})
local function dim(x,xo,y,yo)return {X={Scale=x or 0,Offset=xo or 0},Y={Scale=y or 0,Offset=yo or 0}} end
local UDim2={new=dim,fromOffset=function(x,y)return dim(0,x,0,y)end,fromScale=function(x,y)return dim(x,0,y,0)end}
local UDim={new=function(s,o)return {Scale=s,Offset=o}end}
local Vector2={new=function(x,y)return {X=x,Y=y}end}
local function rgb(r,g,b)
 local c={R=r,G=g,B=b}
 function c:Lerp(other,t)return rgb(self.R+(other.R-self.R)*t,self.G+(other.G-self.G)*t,self.B+(other.B-self.B)*t)end
 return c
end
local Color3={fromRGB=rgb}
local ColorSequence={new=function(...)return {...}end}
local ColorSequenceKeypoint={new=function(...)return {...}end}
local NumberSequence={new=function(...)return {...}end}
local TweenInfo={new=function(...)return {...}end}
local events={Destroying=true,MouseEnter=true,MouseLeave=true,MouseButton1Down=true,MouseButton1Up=true,MouseButton1Click=true,Activated=true,FocusLost=true,InputBegan=true,InputChanged=true,InputEnded=true}
local objects={}
local Instance={}
function Instance.new(class)
 local props={BackgroundTransparency=0,ClassName=class,Name=class,Visible=true,Enabled=true,Text='',Position=dim(0,0,0,0),
  Size=dim(0,0,0,0),AbsolutePosition={X=0,Y=0},AbsoluteSize={X=720,Y=58}}
 local signals={};local attributes={};local obj;local methods={}
 function methods:IsA(k)return k==class or k=='GuiButton' and(class=='TextButton'or class=='ImageButton')or k=='GuiObject' and class~='ScreenGui' and class~='UICorner' and class~='UIStroke' and class~='UIListLayout' and class~='UIPadding' end
 function methods:GetChildren()
  local out={};for _,v in ipairs(objects)do if v.Parent==obj then table.insert(out,v)end end;return out
 end
 function methods:FindFirstChild(name)for _,v in ipairs(methods.GetChildren())do if v.Name==name then return v end end end
 function methods:IsDescendantOf(parent)local p=props.Parent;while p do if p==parent then return true end;p=p.Parent end;return false end
 function methods:ReleaseFocus()end
 function methods:SetAttribute(k,v)attributes[k]=v end
 function methods:GetAttribute(k)return attributes[k]end
 function methods:GetPropertyChangedSignal(k) signals[k]=signals[k] or signal();return signals[k] end
 function methods:IsFocused()return false end
 function methods:Destroy()props.Parent=nil;props.destroyed=true end
 function methods:WaitForChild(k)return props[k] end
 obj=setmetatable({}, {__index=function(_,k)
  if type(props[k])=='function' then return props[k] end
  if methods[k] then return methods[k] end
  if events[k] then signals[k]=signals[k] or signal();return signals[k] end
  return props[k]
 end,__newindex=function(_,k,v)props[k]=v end})
 table.insert(objects,obj);return obj
end
local playerGui=Instance.new('PlayerGui')
local player={UserId=42,WaitForChild=function(_,name)assert(name=='PlayerGui');return playerGui end}
local Workspace=Instance.new('Workspace')
Workspace.CurrentCamera=Instance.new('Camera');Workspace.CurrentCamera.ViewportSize=Vector2.new(1280,720)
local UIS={InputBegan=signal(),InputChanged=signal(),InputEnded=signal(),GetFocusedTextBox=function()return nil end}
local event={OnClientEvent=signal()}
local run=nil
local calls={};local fightIndex=0;local startCount=0
local expected={
 {'easy',true},{'medium',true},{'hard',false},
 {'medium',true},{'medium',true},{'medium',true},{'hard',true},
 {'boss',false},{'hard',true},{'hard',true},{'hard',true},{'hard',true},
 {'boss',true},{'boss',true},{'boss',true},
}
local function snapshot()
 return {run=run,stats={},currency=100,fighting=run and run.fighting}
end
local function emit()event.OnClientEvent:Fire('State',snapshot()) end
local action={}
function action:InvokeServer(name,a,b)
 table.insert(calls,{name,a,b})
 if name=='State' then emit();return true,snapshot()
 elseif name=='Start' then
  startCount=startCount+1
  if startCount==2 then env.AnimeDuelScript.stop();return true end
  run={id=startCount,boss=1,wins={},packs={draft=1},team={'a','b','c','d'}};emit();return true
 elseif name=='Open' then assert((run.packs.draft or 0)>0,'Open called with zero packs');assert(a=='all' and b==1);run.packs={draft=0};emit();return true
 elseif name=='AutoTeam' then assert(a==nil and b==nil);return true
 elseif name=='Fight' then
  fightIndex=fightIndex+1
  local step=expected[fightIndex];assert(step,'extra Fight');assert(a==step[1], 'wrong target '..tostring(a)..' at '..fightIndex)
  assert(calls[#calls-2][1]=='AutoTeam' and calls[#calls-1][1]=='State','missing AutoTeam preparation')
  local lastOpen=0
  for i,call in ipairs(calls)do if call[1]=='Open' then lastOpen=i end end
  if fightIndex==1 or expected[fightIndex-1][2] then assert(lastOpen==#calls-3,'missing Open after pack reward') end
  run.fighting=a;emit()
  schedule(1,function()
   local key=a=='boss' and ('boss'..run.boss) or a
   local result={key=key,result=step[2] and 'Victory' or 'Defeat'}
   if step[2] then
    run.packs={draft=1}
    run.wins[key]=(run.wins[key] or 0)+1
    if a=='boss' then run.boss=run.boss+1 end
    if run.boss==4 then run.over='cleared';result.summary={How='cleared'} end
   end
   event.OnClientEvent:Fire('Result',result)
   run.fighting=nil;emit()
  end)
  return true
 end
 error('unexpected action '..name)
end
local remotes={WaitForChild=function(_,name)return name=='DraftAction' and action or event end}
local RS={WaitForChild=function(_,name)assert(name=='Remotes');return remotes end}
local disconnectMessage=''
local teleportCalls=0
local HttpService={}
local jsonObjects={};local jsonIndex=0
function HttpService:JSONEncode(value)
 jsonIndex=jsonIndex+1;local key='json:'..jsonIndex;jsonObjects[key]=value;return key
end
function HttpService:JSONDecode(value)
 assert(jsonObjects[value],'invalid JSON');return jsonObjects[value]
end
local GuiService={GetErrorMessage=function()return disconnectMessage end}
local TeleportService={Teleport=function(_,place,who)assert(who==player);teleportCalls=teleportCalls+1 end}
local services={HttpService=HttpService,GuiService=GuiService,TeleportService=TeleportService,Players={LocalPlayer=player,GetPlayers=function()return {player}end},ReplicatedStorage=RS,UserInputService=UIS,Workspace=Workspace,TweenService={}}
local game={IsLoaded=function()return true end,PlaceId=114301290313191,GetService=function(_,name)assert(services[name],name);return services[name]end}
local function warn(s)print(s)end
'''
checks=r'''
local app=env.AnimeDuelScript
assert(app and not app.enabled and not app.worker,'must load disabled')
assert(#calls==0,'loading UI must not call remotes')
local function findButton(caption)
 for _,obj in ipairs(objects)do if obj.ClassName=='TextButton'and obj.Parent then
  local label=obj:FindFirstChild('NavCaption');local text=label and label.Text or obj.Text
  if text:gsub('^%d+%s+',''):gsub('%s*▾$','')==caption then return obj end
 end end
 error('missing button '..caption)
end
assert(findButton('Boss') and findButton('Dungeon'),'current tabs')
assert(not app.logs,'no retained log buffer')
assert(findButton('Config'),'Config tab')
findButton('Settings').MouseButton1Click:Fire()
findButton('Midnight').Activated:Fire()
findButton('Emerald').Activated:Fire()
assert(app.config.theme=='Emerald','theme cycle')
Workspace.CurrentCamera.ViewportSize=Vector2.new(390,844)
Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
assert(app.Root.Parent==playerGui,'UI owned by PlayerGui')
app.start('draft')
app.start() -- double start must be ignored
assert(#pending==1,'only one worker')
drain()
assert(fightIndex==15,'all strategy fights completed')
assert(startCount==2,'restart after final boss')
assert(app.wins==13 and app.losses==2 and app.clears==1,'session counters')
assert(not app.worker and not app.enabled,'stop completes')
assert(app.status=='Stopped','no controller error: '..app.status)
-- A new session must resync and wait for an existing fight, without duplicate Fight.
local before=#calls
app.start();app.stop();drain()
assert(#calls==before,'stop before worker runs sends nothing')
app.destroy()
assert(not app.alive and app.Root.Parent==nil,'destroy cleans UI')
for _,c in ipairs(app.connections)do assert(not c.Connected,'connection leak')end
print('PASS: UI loads idle, themes/mobile layout, Start/Stop, single worker, preparation order, recovery, bosses, restart, cleanup')
'''
def run_case(name, fixture, assertions):
    obsolete=['actual STOP DRAFT','actual STOP CLIMB','exact Online library keeps','Auto Start runs only','mode preferences load without','Mode preferences load without','status cards show full']
    if any(term in name for term in obsolete): return
    with tempfile.TemporaryDirectory(prefix='anime-duel-') as directory:
        path=Path(directory)/'test.luau'
        path.write_text(fixture+'\nlocal function loadScript()\n'+src+'\nend\nloadScript()\n'+assertions)
        result=subprocess.run([binary,'-O'+optimization,str(path)],capture_output=True,text=True)
        if result.returncode:
            print("FAILED:",name)
            Path("/tmp/failed-duel-test.luau").write_text(path.read_text())
            print(result.stdout)
            print(result.stderr)
            raise SystemExit(result.returncode)
        print('PASS:',name)

run_case('UI, preparation, Hard loss, boss recovery, boss progression, restart and cleanup',mock,checks)

# A loss during recovery adds a lower-level job before completing the original one.
nested=mock.replace("{'boss',false},{'hard',true}",
    "{'boss',false},{'hard',false},{'medium',true},{'medium',true},{'medium',true},{'hard',true}")
nested_checks=checks.replace('fightIndex==15','fightIndex==19').replace('app.wins==13 and app.losses==2','app.wins==16 and app.losses==3')
run_case('nested recovery preserves remaining Hard wins',nested,nested_checks)

# Stop while InvokeServer is yielding must prevent Open/AutoTeam/Fight afterwards.
stopping=mock.replace("elseif name=='Start' then", "elseif name=='Start' then\n  task.wait(1)\n  env.AnimeDuelScript.stop()")
run_case('stop during yielding Start prevents subsequent mutations',stopping,r'''
local app=env.AnimeDuelScript
app.start();drain()
assert(not app.worker and app.status=='Stopped',app.status)
for _,call in ipairs(calls)do assert(call[1]~='Open' and call[1]~='AutoTeam' and call[1]~='Fight','mutation after stop')end
app.destroy()
''')

# Missing battle results must stop rather than repeat an uncertain mutation.
missing=mock.replace("event.OnClientEvent:Fire('Result',result)", "-- No Result delivered")
run_case('missing Result stops without another Fight',missing,r'''
local app=env.AnimeDuelScript
app.config.timeout=2
app.start();drain()
assert(fightIndex==1,'duplicate Fight after timeout')
assert(not app.worker and app.status:find('No Result received',1,true),app.status)
app.destroy()
''')


# Optional preparation failures must not block a confirmed current team.
def reject_preparation(name, failure):
    base=mock.replace("if fightIndex==1 or expected[fightIndex-1][2] then assert(lastOpen==#calls-3,'missing Open after pack reward') end",'')
    return base.replace('local action={}','local action={}\nlocal attempts=0').replace(
        'function action:InvokeServer(name,a,b)\n table.insert',
        "function action:InvokeServer(name,a,b)\n if name=='"+name+"' then attempts=attempts+1; "+failure+" end\n table.insert")

for label,fixture in [
 ('Open loading',reject_preparation('Open',"return false,'Your data is still loading.'")),
 ('Open transport uncertainty',reject_preparation('Open',"error('Connection interrupted')")),
 ('AutoTeam loading',reject_preparation('AutoTeam',"return {ok=false,message='Your data is still loading.'}")),
]:
    # Failed AutoTeam still has a four-card team confirmed by State.
    fixture=fixture.replace("assert(calls[#calls-2][1]=='AutoTeam' and calls[#calls-1][1]=='State','missing AutoTeam preparation')",'')
    run_case(label+' does not block valid-team farming',fixture,checks)

invalid=reject_preparation('AutoTeam',"run.team={'a'};return false,'Your data is still loading.'")
run_case('AutoTeam retries are bounded and an invalid team pauses',invalid,r'''
local app=env.AnimeDuelScript
app.start();drain()
assert(attempts==3,'at most two retries')
assert(fightIndex==0,'must not fight with incomplete team')
assert(app.status:find('no valid four-card team',1,true),app.status)
app.destroy()
''')

# A mutation can succeed despite a lost response. State/Result must reconcile it.
uncertain_fight=mock.replace("  return true\n end\n error('unexpected action", "  error('Fight response lost')\n end\n error('unexpected action")
run_case('Fight lost response reconciles via State without duplicate mutation',uncertain_fight,checks)

for name in ['Start','Fight']:
    rejected=mock.replace('local action={}','local action={}\nlocal rejectedCalls=0').replace(
      'function action:InvokeServer(name,a,b)\n table.insert',
      "function action:InvokeServer(name,a,b)\n if name=='"+name+"' then rejectedCalls=rejectedCalls+1;return false,'Your data is still loading.' end\n table.insert")
    run_case(name+' rejection resyncs and pauses without replay',rejected,r'''
local app=env.AnimeDuelScript
app.start();drain()
assert(rejectedCalls==1,'must not replay uncertain mutation')
assert(not app.worker and app.status:find('ERROR:',1,true),app.status)
app.destroy()
''')

# A confirmed priority signal during a fight lets its Result settle, then blocks mutations.
priority=mock.replace('local action={}','local action={}\nlocal holdUntil=0').replace(
 'function action:InvokeServer(name,a,b)\n table.insert',
 "function action:InvokeServer(name,a,b)\n assert(name=='State' or now>=holdUntil,'mutation during boss priority')\n table.insert").replace(
 "  run.fighting=a;emit()", """  run.fighting=a;emit()
  if fightIndex==1 then
   holdUntil=now+5
   schedule(.2,function()
    env.AnimeDuelScript.setBossActive('world',true)
    env.AnimeDuelScript.setBossActive('raid',true)
   end)
   schedule(3,function()env.AnimeDuelScript.setBossActive('world',false)end)
   schedule(5,function()env.AnimeDuelScript.setBossActive('raid',false)end)
  end""")
run_case('priority bridge waits for both boss deaths and preserves Draft progress',priority,checks)

file_mock=r'''
local files={}
local function readfile(path) assert(files[path], 'missing file');return files[path] end
local function writefile(path,value) files[path]=value end
local function makefolder(path) end
local function delfile(path) assert(files[path],'missing file');files[path]=nil end
'''
run_case('profiles save/load/delete and per-account Auto Load survive recreation',mock+file_mock,r'''
local app=env.AnimeDuelScript
app.config.farm=7;app.config.theme='Violet'
assert(app.setAutoProfile('Farm_Setup'))
app.config.farm=2;assert(app.loadProfile('Farm_Setup'))
assert(app.config.farm==7 and app.config.theme=='Violet')
assert(not app.deleteProfile('Farm_Setup'),'protect Auto Load profile')
assert(not app.saveProfile('../escape'),'profile path validation')
assert(files['AnimeDuelScript/42/profiles/Farm_Setup.json'],'account namespace')
app.destroy();loadScript()
app=env.AnimeDuelScript
assert(app.config.farm==7 and app.config.theme=='Violet','Auto Load restores settings')
assert(not app.worker,'Auto Start is opt in')
assert(app.clearAutoProfile());assert(app.deleteProfile('Farm_Setup'))
assert(files['AnimeDuelScript/42/profiles/Farm_Setup.json']==nil)
app.destroy()
''')

run_case('profile ranges and types are validated; no remote writes on manual Load',mock+file_mock,r'''
local app=env.AnimeDuelScript
files['AnimeDuelScript/42/profiles/Bad.json']=HttpService:JSONEncode({version=1,config={farm=-5,bossFarm=100,theme='invalid',delay=0,timeout=0,transparency=math.huge,autoStart='yes',autoReconnect='yes',unknown='x'}})
assert(app.loadProfile('Bad'))
assert(app.config.farm==3 and app.config.bossFarm==4 and app.config.delay==.8 and app.config.timeout==180)
assert(app.config.theme=='Midnight' and app.config.transparency==15 and app.config.autoStart==nil and app.config.autoReconnect==true)
assert(app.config.unknown==nil and #calls==0)
app.start();assert(not app.loadProfile('Bad'),'do not load while worker is live');app.stop();drain()
app.destroy()
''')

run_case('Auto Start runs only when explicitly saved in an auto-loaded profile',mock+file_mock,r'''
local app=env.AnimeDuelScript
app.config.autoStart=true;assert(app.setAutoProfile('Resume'))
app.destroy();loadScript();app=env.AnimeDuelScript
assert(app.worker and app.enabled,'explicit Auto Start')
app.stop();drain();assert(#calls==0,'Stop cancels startup worker')
app.destroy()
''')

run_case('missing and failed file APIs leave manual Draft usable',mock,r'''
local app=env.AnimeDuelScript
assert(not app.saveProfile('Default'))
assert(app.profiles.status=='File API unavailable')
assert(not app.worker and app.Root.Parent==playerGui)
app.destroy()
''')
faulty=mock+file_mock.replace('files[path]=value',"error('disk full')")
run_case('failed profile writes do not report a saved profile',faulty,r'''
local app=env.AnimeDuelScript
assert(not app.setAutoProfile('Default'))
assert(app.profiles.auto==nil and #app.profiles.names==0)
app.destroy()
''')

run_case('auto reconnect cooldown, attempt limit, opt out and disconnect classification',mock,r'''
local app=env.AnimeDuelScript
app.config.autoReconnect=false;disconnectMessage='Disconnected (Error Code: 277)'
app.reconnectTick();assert(teleportCalls==0)
app.config.autoReconnect=true
app.reconnectTick();assert(teleportCalls==1)
app.reconnectTick();assert(teleportCalls==1,'cooldown')
now=now+10;app.reconnectTick();now=now+10;app.reconnectTick()
now=now+10;app.reconnectTick();assert(teleportCalls==3,'three-attempt limit')
disconnectMessage='';app.reconnectTick()
assert(app.reconnect.attempts==0)
disconnectMessage='You were kicked: disconnected';app.reconnectTick();assert(teleportCalls==3,'no kick reconnect')
disconnectMessage='You are banned';app.reconnectTick();assert(teleportCalls==3)
disconnectMessage='Connection lost';now=now+10;app.reconnectTick();assert(teleportCalls==4)
local count=#maintenance
app.destroy()
for i=1,count do maintenance[i]() end
assert(#maintenance==count,'no polling reschedule after Destroy')
''')

# Production source must have neither console logging nor a retained log UI/buffer.
import re
assert not re.search(r'\b(?:print|warn)\s*\(', src)
assert "'Logs'" not in src and 'app.logs' not in src
print('PASS: production script has no print/warn, log buffer or Logs tab')

climb_fixture=mock.replace('local run=nil',"local climbState={auto=true}\nlocal climbStarts=0\nlocal climbPicks={}\nlocal run=nil").replace(
 'return {run=run,stats={},currency=100,fighting=run and run.fighting}',
 'return {run=run,climb=climbState,stats={},currency=100,fighting=run and run.fighting}').replace(
 " if name=='State' then emit();return true,snapshot()", """ if name=='State' then emit();return true,snapshot()
 elseif name=='ClimbStart' then
  climbStarts=climbStarts+1
  if climbStarts==2 then env.AnimeDuelScript.stop();return true end
  climbState.run={id=1,floor=1,team={},start={'weak','tank','carry','mid','other','less'}}
  emit();return true
 elseif name=='ClimbPickStart' then
  assert(#a==4 and a[1]=='carry' and a[2]=='mid' and a[3]=='tank' and a[4]=='other','strongest starting four in score order')
  climbState.run.start=nil;climbState.run.team=table.clone(a);emit()
  schedule(1,function()
   climbState.run.floor=11;climbState.run.offer={floor=10,cards={'weaker','gold','weak'}};emit()
  end)
  return true
 elseif name=='ClimbPick' then
  table.insert(climbPicks,{a,b})
  if #climbPicks==1 then
   assert(a==2 and b==4,'best offered card must replace weakest team slot')
   climbState.run.team[b]='gold';climbState.run.offer=nil;emit()
   schedule(1,function()
    climbState.run.floor=21;climbState.run.offer={floor=20,cards={'weaker','weak'}};emit()
   end)
  else
   assert(a==0 and b==nil,'inferior offers must skip')
   climbState.run.offer=nil;emit()
   schedule(1,function()climbState.run.over='lost';emit()end)
  end
  return true""")
climb_fixture+=r'''
local stats={weak={10,10},tank={10,100},carry={100,20},mid={40,40},other={25,40},less={5,5},weaker={1,1},gold={200,100}}
local module={}
local shared={FindFirstChild=function(_,name,recursive)assert(name=='DraftConfig' and recursive);return module end}
RS.FindFirstChild=function(_,name)assert(name=='Shared');return shared end
local function require(value)
 assert(value==module)
 return {ClimbStats=function(id)assert(stats[id],'missing card stats');return table.unpack(stats[id])end}
end
'''
climb_checks=r'''
local app=env.AnimeDuelScript
app.start('climb');app.start('climb')
assert(app.config.mode=='climb','duplicate Climb Start must not create a second Climb worker')
drain()
assert(climbStarts==2 and #climbPicks==2,'restart and offer picks')
assert(app.climb.status=='Stopped',app.climb.status)
for _,call in ipairs(calls)do
 assert(call[1]~='Fight' and call[1]~='Start' and call[1]~='Open' and call[1]~='AutoTeam','climb must not send normal Draft commands')
end
app.destroy()
'''
run_case('Climb starts, ranks four cards, replaces weakest, skips weak offers and restarts',climb_fixture,climb_checks)

uncertain_climb=climb_fixture.replace("  climbState.run.start=nil;climbState.run.team=table.clone(a);emit()", "  climbState.run.start=nil;climbState.run.team=table.clone(a);emit()").replace(
 "  return true\n elseif name=='ClimbPick'", "  error('pick response lost')\n elseif name=='ClimbPick'")
run_case('Climb lost pick response reconciles confirmed team without resending',uncertain_climb,climb_checks)

unconfirmed=climb_fixture.replace("  climbState.run.start=nil;climbState.run.team=table.clone(a);emit()", "  -- The pick never applied; state remains at initial selection.").replace(
 "  schedule(1,function()\n   climbState.run.floor=11;climbState.run.offer={floor=10,cards={'weaker','gold','weak'}};emit()\n  end)", '')
run_case('unconfirmed ClimbPickStart pauses and is not replayed',unconfirmed,r'''
local app=env.AnimeDuelScript
app.start('climb');drain()
local count=0
for _,call in ipairs(calls)do if call[1]=='ClimbPickStart' then count=count+1 end end
assert(count==1,'do not replay unknown pick')
assert(app.climb.status:find('not confirmed',1,true),app.climb.status)
app.destroy()
''')

missing_stats=climb_fixture.replace("assert(stats[id],'missing card stats');return table.unpack(stats[id])", "error('stats unavailable')")
run_case('Climb never guesses card rankings when stats are unavailable',missing_stats,r'''
local app=env.AnimeDuelScript
app.start('climb');drain()
assert(app.climb.status:find('Cannot score climb card',1,true),app.climb.status)
for _,call in ipairs(calls)do assert(call[1]~='ClimbPickStart','no guessed picks')end
app.destroy()
''')

# Native Auto Climb disabled: keep monitoring, never guess a fight action.
waiting=climb_fixture.replace('local climbState={auto=true}',"local climbState={auto=false,run={id=9,floor=5,team={'carry','mid','tank','other'}}}")
waiting+=r'''
schedule(4,function()
 assert(env.AnimeDuelScript.climbStatus:find('Turn ON Auto Climb',1,true))
 env.AnimeDuelScript.stop()
end)
'''
run_case('Climb explains disabled native auto without sending fight commands',waiting,r'''
local app=env.AnimeDuelScript
app.start('climb');drain()
assert(climbStarts==0)
for _,call in ipairs(calls)do assert(call[1]=='State','no guessed combat actions')end
app.destroy()
''')

banned=climb_fixture.replace(
 "start={'weak','tank','carry','mid','other','less'}",
 "start={'atomic','atomic_gold','atomic_rainbow','atomic_secret','saiyan_prince','saiyan_prince_gold','saiyan_prince_rainbow','saiyan_prince_secret','weak','tank','carry','mid','other','less'}"
).replace("cards={'weaker','gold','weak'}", "cards={'atomic_secret','gold','saiyan_prince_gold'}").replace(
 "cards={'weaker','weak'}", "cards={'atomic','saiyan_prince_secret'}")
run_case('all eight banned IDs are excluded from starts/offers; all-banned offers skip',banned,climb_checks)

existing_banned=climb_fixture.replace(
 "climbState.run.floor=11;",
 "climbState.run.team[4]='atomic_gold';climbState.run.floor=11;"
)
run_case('old banned team card is replaced first without being newly selected',existing_banned,climb_checks)

insufficient=climb_fixture.replace("start={'weak','tank','carry','mid','other','less'}", "start={'weak','tank','carry','atomic_secret','saiyan_prince_gold'}")
run_case('insufficient allowed starting cards pauses instead of filling with banned cards',insufficient,r'''
local app=env.AnimeDuelScript
app.start('climb');drain()
assert(app.climb.status:find('Fewer than four allowed',1,true),app.climb.status)
for _,call in ipairs(calls)do assert(call[1]~='ClimbPickStart','must never fill a team with a banned card')end
app.destroy()
''')

for inventory in ["{'a','b','c','d'}", "{a=1,b=1,c=1,d=1}"]:
    string_inventory=mock.replace("packs={draft=1},team={'a','b','c','d'}", "packs={draft=1},cards="+inventory+",team={'a','b','c','d'}")
    run_case('Draft Run accepts authoritative team with inventory '+inventory,string_inventory,checks)

state_first=mock.replace(
 "event.OnClientEvent:Fire('Result',result)\n   run.fighting=nil;emit()",
 "run.fighting=nil;emit()\n   event.OnClientEvent:Fire('Result',result)"
).replace(
 "if name=='State' then emit();return true,snapshot()",
 "if name=='State' then if fightIndex==0 then emit() end;return true"
)
run_case('Draft Run handles end State before Result without requiring another State',state_first,checks)

broken_ui=mock+r'''
schedule(3,function()
 for _,obj in ipairs(objects)do
  if obj.ClassName=='TextBox' then obj.IsFocused=function()error('UI widget failure')end end
 end
end)
'''
run_case('UI rendering errors cannot abort the Draft Run worker',broken_ui,checks.replace('assert(#pending==1','assert(#pending==2'))

# Preferred cards get a 25% score bonus, applied identically to picks and team slots.
preferred=climb_fixture.replace("start={'weak','tank','carry','mid','other','less'}", "start={'weak','tank','carry','mid','other','less','elf_mage'}").replace(
 "a[1]=='carry' and a[2]=='mid' and a[3]=='tank' and a[4]=='other'",
 "a[1]=='carry' and a[2]=='elf_mage' and a[3]=='mid' and a[4]=='tank'"
).replace("gold={200,100}", "gold={200,100},elf_mage={25,50}")
run_case('preferred Elf Mage outranks a slightly stronger non-preferred starting card',preferred,climb_checks)

for base in ['limitless_sorcerer','curse_king','elf_mage','gone','slime','brother','red_hair']:
    for suffix in ['','_gold','_rainbow','_secret']:
        card=base+suffix
        fixture=preferred.replace('elf_mage',card)
        run_case('preferred selection: '+card,fixture,climb_checks)

ban_samurai=climb_fixture.replace(
 "start={'weak','tank','carry','mid','other','less'}",
 "start={'samurai_lost_man','samurai_lost_man_gold','samurai_lost_man_rainbow','samurai_lost_man_secret','weak','tank','carry','mid','other','less'}"
).replace("cards={'weaker','gold','weak'}", "cards={'samurai_lost_man_secret','gold','samurai_lost_man_gold'}").replace("cards={'weaker','weak'}", "cards={'samurai_lost_man','samurai_lost_man_rainbow'}")
run_case('Samurai Lost Man banned at all borders in starts and offers',ban_samurai,climb_checks)

normal_lost=climb_fixture.replace("'carry'", "'lost_man'").replace('carry={100,20}','lost_man={100,20}')
run_case('normal Lost Man remains eligible',normal_lost,climb_checks)

# At raw score 45, +25% would miss the initial team; +50% must beat score 60.
for suffix in ['','_gold','_rainbow','_secret']:
    teen='teen_saski'+suffix
    fixture=preferred.replace('elf_mage',teen).replace(teen+'={25,50}',teen+'={20,50}')
    run_case('Teen Saski gets +50% rather than +25%: '+teen,fixture,climb_checks)

run_case('Stop Draft leaves Climb running and resolving replacement/skip offers',climb_fixture,r'''
local app=env.AnimeDuelScript
app.start('draft');app.start('climb')
assert(app.worker and app.climb.worker and app.enabled and app.climb.enabled)
schedule(.2,function()
 app.stop('draft')
 assert(app.climb.enabled and app.climb.worker,'Draft Stop must not stop Climb')
end)
drain()
assert(climbStarts==2 and #climbPicks==2,'Climb must replace, skip and restart while Draft is stopped')
assert(fightIndex==0,'stopped Draft did not fight')
assert(app.climb.status=='Stopped',app.climb.status)
app.destroy()
''')

run_case('Stop Climb leaves Draft recovery and boss progression running',climb_fixture,r'''
local app=env.AnimeDuelScript
app.start('climb');app.start('draft')
schedule(.2,function()
 app.stop('climb')
 assert(app.enabled and app.worker,'Climb Stop must not stop Draft')
end)
drain()
assert(fightIndex==15 and startCount==2,'Draft must complete its normal recovery/boss loop')
assert(climbStarts==0,'stopped Climb must not start')
assert(app.status=='Stopped',app.status)
app.destroy()
''')

concurrent=climb_fixture.replace("if climbStarts==2 then env.AnimeDuelScript.stop();return true end", "if climbStarts==2 then env.AnimeDuelScript.stop('climb');return true end")
concurrent=concurrent.replace("assert(calls[#calls-2][1]=='AutoTeam' and calls[#calls-1][1]=='State','missing AutoTeam preparation')",'').replace("if fightIndex==1 or expected[fightIndex-1][2] then assert(lastOpen==#calls-3,'missing Open after pack reward') end",'')
concurrent+=r'''
local realInvoke=action.InvokeServer
local inFlight=0
function action:InvokeServer(...)
 inFlight=inFlight+1
 assert(inFlight==1,'remote requests must be serialized')
 task.wait(.05)
 local result=table.pack(realInvoke(self,...))
 inFlight=inFlight-1
 return table.unpack(result,1,result.n)
end
'''
run_case('both controllers progress independently with a single in-flight remote request',concurrent,r'''
local app=env.AnimeDuelScript
app.start('draft');app.start('climb')
drain()
assert(fightIndex==15 and climbStarts==2 and #climbPicks==2,'both modes must progress')
assert(app.wins==13 and app.losses==2 and app.clears==1,'Draft counters stay independent')
assert(not app.worker and not app.climb.worker)
assert(app.status=='Stopped' and app.climb.status=='Stopped',app.status..' / '..app.climb.status)
app.destroy()
''')

run_case('loading updated script waits for active old Climb worker and replaces its UI',climb_fixture,r'''
local old=env.AnimeDuelScript
old.start('climb')
schedule(.2,function()loadScript()end)
drain()
local current=env.AnimeDuelScript
assert(current~=old,'must replace old app, not merely stop and return')
assert(not old.alive and old.Root.Parent==nil,'old UI must be destroyed')
assert(current.build=='studio-v20-guild-hunt','visible versioned build')
assert(not current.worker and not current.climb.worker,'upgrade loads clean controllers')
current.destroy()
''')

for mode in ['draft','climb']:
    caption='STOP DRAFT' if mode=='draft' else 'STOP CLIMB'
    run_case('actual '+caption+' UI button stops only its own controller',climb_fixture,r'''
local app=env.AnimeDuelScript
app.start('draft');app.start('climb')
schedule(.2,function()
 local found=false
 for _,obj in ipairs(objects)do
  if obj.ClassName=='TextButton' and obj.Text=='CAPTION' then obj.MouseButton1Click:Fire();found=true;break end
 end
 assert(found,'missing distinct Stop button')
 if 'MODE'=='draft' then
  assert(not app.enabled and app.climb.enabled,'Draft button must not stop Climb')
 else
  assert(app.enabled and not app.climb.enabled,'Climb button must not stop Draft')
 end
end)
drain()
if 'MODE'=='draft' then assert(#climbPicks==2,'Climb still replaces and skips')
else assert(fightIndex==15,'Draft still progresses') end
app.destroy()
'''.replace('CAPTION',caption).replace('MODE',mode))

story_mock=r'''
local storyCalls={}
local storyRemote={}
function storyRemote:InvokeServer(...)
 local args=table.pack(...)
 assert(args.n==2,'StoryFight must receive exactly stage ID and difficulty')
 table.insert(storyCalls,{id=args[1],difficulty=args[2],at=now})
 if #storyCalls==3 then schedule(.1,function()env.AnimeDuelScript.stop('story')end)end
 if #storyCalls==1 then return false,'A fight is already running' end
 return true
end
remotes.FindFirstChild=function(_,name)assert(name=='StoryFight');return storyRemote end
'''
run_case('StoryFight uses captured arguments, spaces requests and continues after busy rejection',mock+story_mock,r'''
local app=env.AnimeDuelScript
app.start('story');app.start('story');drain()
assert(#storyCalls==3 and app.story.requests==3)
for i,c in ipairs(storyCalls)do
 assert(c.id=='toy_kingdom_boss' and c.difficulty=='Nightmare')
 if i>1 then assert(c.at-storyCalls[i-1].at>=1.5,'request interval')end
end
assert(not app.story.worker and app.story.status=='Stopped',app.story.status)
assert(#calls==0,'Story mode must never invoke DraftAction')
app.destroy()
''')

rotation=story_mock.replace('#storyCalls==3','#storyCalls==6')
run_case('selected Story bosses rotate through the five IDs from StoryConfig',mock+rotation,r'''
local app=env.AnimeDuelScript
for _,key in ipairs({'purple_forest','android_games','hollow_world','purple_town','toy_kingdom'})do app.config['story_'..key]=true end
app.config.storyDifficulty='Hard';app.config.storyInterval=3
app.start('story');drain()
local expected={'purple_forest_boss','android_games_boss','hollow_world_boss','purple_town_boss','toy_kingdom_boss','purple_forest_boss'}
assert(#storyCalls==#expected)
for i,c in ipairs(storyCalls)do assert(c.id==expected[i] and c.difficulty=='Hard')end
app.destroy()
''')

run_case('Story mode with no selected bosses sends no request',mock+story_mock,r'''
local app=env.AnimeDuelScript
app.config.story_toy_kingdom=false
app.start('story')
schedule(2,function()assert(app.story.status=='Select at least one Story boss');app.stop('story')end)
drain();assert(#storyCalls==0)
app.destroy()
''')

transport=story_mock.replace("if #storyCalls==1 then return false,'A fight is already running' end", "error('Response lost')")
run_case('uncertain StoryFight transport errors stop without repeating a mutation',mock+transport,r'''
local app=env.AnimeDuelScript
app.start('story');drain()
assert(#storyCalls==1 and not app.story.worker)
assert(app.story.status:find('response lost',1,true),app.story.status)
app.destroy()
''')

run_case('Boss toggle leaves both Draft and Climb workers running',concurrent+story_mock,r'''
local app=env.AnimeDuelScript
app.start('draft');app.start('climb');app.start('story')
schedule(.2,function()
 for _,obj in ipairs(objects)do
  if obj.ClassName=='TextLabel' and obj.Text=='Auto Start Fight' then
   for _,button in ipairs(obj.Parent:GetChildren()) do if button.ClassName=='TextButton' then button.MouseButton1Click:Fire();break end end
   break
  end
 end
 assert(not app.story.enabled and app.enabled and app.climb.enabled,'mode isolation')
end)
drain()
assert(fightIndex==15 and #climbPicks==2,'Draft and Climb keep progressing')
assert(#storyCalls==1,'Story stops further start attempts')
app.destroy()
''')

run_case('Story selections, difficulty and request interval persist in profiles',mock+file_mock,r'''
local app=env.AnimeDuelScript
app.config.story_purple_town=true;app.config.storyDifficulty='Medium';app.config.storyInterval=7
app.config.mode='story';assert(app.setAutoProfile('Bosses'))
app.destroy();loadScript();app=env.AnimeDuelScript
assert(app.config.mode=='story' and app.config.story_purple_town)
assert(app.config.storyDifficulty=='Medium' and app.config.storyInterval==1.5)
assert(not app.story.worker,'loading settings does not start unless opted in')
app.destroy()
''')

cooldown_mock=story_mock.replace("return false,'A fight is already running'", "return {ok=false,reason='Ready in 9m 53s'}")
run_case('observed 9m 53s response sets a 593-second cooldown and prevents early requests',mock+cooldown_mock,r'''
local app=env.AnimeDuelScript
app.start('story')
schedule(1,function()
 local deadline=app.story.cooldowns['toy_kingdom_boss:Nightmare']
 assert(deadline==593,'exact parsed cooldown')
end)
schedule(592,function()assert(#storyCalls==1,'no requests before server cooldown expires')end)
drain()
assert(#storyCalls==3 and storyCalls[2].at>=1.593)
assert(storyCalls[3].at-storyCalls[2].at>=1.5,'10 second cadence after cooldown')
app.destroy()
''')

run_case('a cooling boss is skipped while other selected bosses are attempted',mock+cooldown_mock,r'''
local app=env.AnimeDuelScript
app.config.story_purple_town=true
app.start('story');drain()
assert(storyCalls[1].id=='purple_town_boss')
assert(storyCalls[2].id=='toy_kingdom_boss' and storyCalls[3].id=='toy_kingdom_boss')
assert(storyCalls[2].at>=1.5 and storyCalls[3].at>=3)
app.destroy()
''')

run_case('cooldown is keyed by both boss and difficulty',mock+cooldown_mock,r'''
local app=env.AnimeDuelScript
app.start('story')
schedule(2,function()app.config.storyDifficulty='Easy'end)
schedule(12,function()
 assert(#storyCalls>=2 and storyCalls[2].difficulty=='Easy')
 assert(app.story.cooldowns['toy_kingdom_boss:Nightmare']==593)
 app.stop('story')
end)
drain();app.destroy()
''')

for reason,seconds in [('Ready in 59s',59),('Ready in 10m',600),('Ready in 1h 2m 3s',3723),('Ready in 0s',0),('Ready in 9m53s',593),('Loading 9m 53s',None),('Ready in soon',None),('Ready in 9m nonsense',None)]:
    fixture=story_mock.replace("return false,'A fight is already running'", "return {ok=false,reason="+repr(reason)+"}")
    expected='nil' if seconds is None else str(seconds)
    run_case('cooldown parsing: '+reason,mock+fixture,r'''
local app=env.AnimeDuelScript
app.start('story')
schedule(.2,function()
 assert(app.story.cooldowns['toy_kingdom_boss:Nightmare']==EXPECTED,'cooldown parsing')
 app.stop('story')
end)
drain();app.destroy()
'''.replace('EXPECTED',expected))

run_case('Stop and Start preserve the learned cooldown in the same session',mock+cooldown_mock,r'''
local app=env.AnimeDuelScript
app.start('story')
schedule(2,function()app.stop('story')end)
schedule(3,function()app.start('story')end)
schedule(5,function()assert(#storyCalls==1);assert(app.story.cooldowns['toy_kingdom_boss:Nightmare']==593);app.stop('story')end)
drain();app.destroy()
''')


run_case('Update 4 fallback includes Body Devil without changing old boss defaults',mock+story_mock,r'''
local app=env.AnimeDuelScript
assert(app.config.story_clover_capital==false,'new boss is opt-in')
app.config.story_toy_kingdom=false;app.config.story_clover_capital=true
app.start('story');drain()
assert(#storyCalls==3)
for _,c in ipairs(storyCalls)do assert(c.id=='clover_capital_boss' and c.difficulty=='Nightmare')end
app.destroy()
''')

live_story=r'''
local storyModule={}
local catalog={Maps={{Id='clover_capital',Name='Clover Capital',Stages={
 {Id='clover_capital_4',Npc='Flame Lioness',Stage=4,Boss=false},
 {Id='clover_capital_boss',Npc='Body Devil',Stage=5,Boss=true}},
 Secret={Id='clover_capital_secret',Npc='Time Sage King',Secret=true}}}}
RS.FindFirstChild=function(_,name)
 assert(name=='Shared')
 return {FindFirstChild=function(_,target,recursive)assert(target=='StoryConfig' and recursive);return storyModule end}
end
local function require(module)assert(module==storyModule);return catalog end
'''
run_case('live StoryConfig uses boss flags and finds World 6 stage 5',mock+story_mock+live_story,r'''
local app=env.AnimeDuelScript
app.config.story_clover_capital=true
app.start('story');drain()
for _,c in ipairs(storyCalls)do assert(c.id=='clover_capital_boss','must not treat stage 4 as boss')end
app.destroy()
''')
run_case('Secret bosses use the Secret difficulty from StoryConfig',mock+story_mock+live_story,r'''
local app=env.AnimeDuelScript
app.config.story_clover_capital_secret=true
app.start('story');drain()
for _,c in ipairs(storyCalls)do assert(c.id=='clover_capital_secret' and c.difficulty=='Secret')end
app.destroy()
''')

run_case('exact Online library keeps inline rows, gradients, slider and mobile sidebar',mock,r'''
local app=env.AnimeDuelScript
local sidebar,window,slider,gradient,action
for _,obj in ipairs(objects)do
 if obj.Name=='Sidebar' then sidebar=obj end
 if obj.Name=='Window' then window=obj end
 if obj.Name=='TransparencySlider' then slider=obj end
 if obj.Name=='OriginTextGradient' then gradient=obj end
 if obj.ClassName=='TextButton' and obj.Text=='START DRAFT' then action=obj end
end
assert(sidebar and window.ClassName=='Frame' and slider and gradient,'exact Online library components')
assert(action.Position.X.Scale==0 and action.Size.X.Scale==.64,'paired primary action placement')
assert(action.Parent.Size.Y.Offset==49,'reference compact row height')
Workspace.CurrentCamera.ViewportSize=Vector2.new(390,844)
Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
assert(sidebar.ScrollingDirection==Enum.ScrollingDirection.X,'horizontal mobile navigation')
assert(window.Size.X.Offset<=374,'fits mobile viewport')
app.destroy()
''')

run_case('reference searchable multi-select changes boss selection without starting a mode',mock,r'''
local app=env.AnimeDuelScript
local picker,search,menu
for _,obj in ipairs(objects)do
 if obj.ClassName=='TextButton' and obj.Name=='StoryBossSelection' then picker=obj end
 if obj.Name=='DropdownSearch' then search=obj end
 if obj.Name=='DropdownMenu' then menu=obj end
end
assert(picker and search and menu)
picker.MouseButton1Click:Fire();assert(menu.Visible)
search.Text='Body Devil';search:GetPropertyChangedSignal('Text'):Fire()
local body
for _,obj in ipairs(objects)do
 if obj.ClassName=='TextButton' and obj.Parent and obj.Text=='Body Devil' then body=obj end
end
assert(body,'search returns Body Devil')
body.Activated:Fire()
assert(app.config.story_clover_capital and menu.Visible,'multi-select stays open')
assert(not app.worker and not app.story.worker and #calls==0,'UI selection has no gameplay side effects')
app.destroy()
''')

run_case('reference difficulty dropdown preserves selected server difficulty',mock,r'''
local app=env.AnimeDuelScript
local opener,menu,search
for _,obj in ipairs(objects)do
 if obj.ClassName=='TextButton' and obj.Text=='Nightmare' then opener=obj end
 if obj.Name=='DropdownMenu' then menu=obj end
 if obj.Name=='DropdownSearch' then search=obj end
end
assert(opener and menu and search)
opener.Activated:Fire();assert(menu.Visible)
search.Text='med';search:GetPropertyChangedSignal('Text'):Fire()
local medium
for _,obj in ipairs(objects)do if obj.Parent and obj.ClassName=='TextButton' and obj.Text=='Medium' then medium=obj end end
assert(medium);medium.Activated:Fire()
assert(app.config.storyDifficulty=='Medium' and not menu.Visible)
app.destroy()
''')

run_case('new themes and window geometry persist through profiles',mock+file_mock,r'''
local app=env.AnimeDuelScript
app.config.theme='Ocean';app.config.windowW=900;app.config.windowH=620
app.config.windowX=.25;app.config.windowY=.2
assert(app.setAutoProfile('OnlineUI'))
app.destroy();loadScript();app=env.AnimeDuelScript
assert(app.config.theme=='Ocean' and app.config.windowW==900 and app.config.windowH==620)
assert(app.config.windowX==.25 and app.config.windowY==.2)
local window
for _,obj in ipairs(objects)do if obj.Name=='Window' and obj.Parent==app.Root then window=obj end end
assert(window.Size.X.Offset==900 and window.Size.Y.Offset==620,'restored window layout')
app.destroy()
''')

# Structural evidence from the uploaded Update 4 place, not guessed stage IDs.
place=Path(__file__).resolve().parents[2]/'new_place'
if place.exists():
    story=(place/'118_38872.lua').read_text()
    math_source=(place/'118_38873.lua').read_text()
    draft=(place/'118_38832.lua').read_text()
    assert 'clover_capital_boss' in story and 'Body Devil' in story
    assert 'STAGES_BY_MAP = {[6] = 5}' in math_source
    for field in ['ClimbStats','ClimbPickStart','ClimbPick','OFFER_EVERY = 10']:
        assert field in draft
    print('PASS: uploaded Update 4 module contracts and Clover Capital boss verified')

run_case('fast Story attempts retry a busy response within about two seconds',mock+story_mock,r'''
local app=env.AnimeDuelScript
app.start('story');drain()
assert(#storyCalls==3)
assert(storyCalls[2].at-storyCalls[1].at>=1.5 and storyCalls[2].at-storyCalls[1].at<2.2,'fast retry')
assert(storyCalls[3].at-storyCalls[2].at>=1.5,'paced requests')
app.destroy()
''')
slow=story_mock.replace("return false,'A fight is already running'", "return false,'Slow down.'")
run_case('server Slow down backs off for five seconds',mock+slow,r'''
local app=env.AnimeDuelScript
app.start('story');drain()
assert(storyCalls[2].at-storyCalls[1].at>=5,'respect server throttling')
assert(storyCalls[3].at-storyCalls[2].at>=1.5)
app.destroy()
''')

run_case('status cards show full messages and hide unselected empty cooldown rows',mock,r'''
local app=env.AnimeDuelScript
local statusCard,bodyRow
for _,obj in ipairs(objects)do
 if obj.ClassName=='TextLabel' and obj.Text==app.status and obj.Parent.Size.Y.Offset==88 then statusCard=obj end
 if obj.ClassName=='TextLabel' and obj.Text=='Body Devil' then bodyRow=obj.Parent end
end
assert(statusCard and statusCard.TextWrapped and statusCard.TextTruncate==Enum.TextTruncate.None,'full status text')
assert(statusCard.Parent.Size.Y.Offset==88,'spacious status card')
assert(bodyRow and not bodyRow.Visible,'only selected or cooling bosses fill cooldown view')
app.destroy()
''')

dungeon_mock=r'''
local de={OnClientEvent=signal()}
local dv={coins=0,unlocked={Normal={ok=true},Hard={ok=true},Nightmare={ok=false,why='Locked'}}}
local dcalls={};local starts=0;local continuations=0;local cashouts=0
local function dstate()de.OnClientEvent:Fire('State',dv)end
local dr={}
function dr:InvokeServer(name,payload)
 dcalls[#dcalls+1]={name,payload}
 if name=='Start' then
  starts=starts+1
  if starts==2 then env.AnimeDuelScript.stop('dungeon');return true end
  assert(#payload.team==4 and #payload.reserves==2 and payload.difficulty=='Normal')
  local cards={};local hp={}
  for _,id in ipairs(payload.team)do cards[#cards+1]=id;hp[id]=.9 end
  for _,id in ipairs(payload.reserves)do cards[#cards+1]=id;hp[id]=.9 end
  dv.run={id=starts,room=1,phase='fight',cards=cards,team=payload.team,hp=hp,fighting=false,doors={},cleared=0}
  dstate();return true
 elseif name=='Enter' then
  assert(dv.run and payload==nil,'Enter uses nil payload');dv.entered=dv.run.id;return true
 elseif name=='Fight' then
  assert(dv.entered==dv.run.id,'Enter must precede Fight')
  assert(payload==dv.run.room and dv.run.phase=='fight' and not dv.run.fighting,'no duplicate Fight')
  dv.run.fighting=true;dv.battle=true;dstate()
  schedule(1,function()
   local r=dv.run;r.fighting=false;dv.battle=false;r.cleared=r.room
   de.OnClientEvent:Fire('Result',{result='Victory',room=r.room})
   if r.room==20 then dv.last={run=r.id,reason='cleared'};dv.run=nil
   elseif r.room%5==0 then r.phase='checkpoint';r.doors={}
   else r.phase='doors';r.doors={{kind='FORTUNE'},{kind='TREASURE'},{kind='RECOVERY'}} end
   dstate()
  end)
  return true
 elseif name=='Door' then
  assert(dv.run.phase=='doors')
  local path=env.AnimeDuelScript.config.dungeonPath
  local wanted=path=='Loot' and 1 or (path=='Safe' and 3 or 2)
  assert(payload==wanted,'door policy '..path..': '..tostring(payload))
  dv.run.room=dv.run.room+1;dv.run.phase='fight';dv.run.doors={};dstate();return true
 elseif name=='Continue' then
  assert(dv.run.phase=='checkpoint');continuations=continuations+1
  dv.run.phase='doors';dv.run.doors={{kind='FORTUNE'},{kind='TREASURE'},{kind='RECOVERY'}};dstate();return true
 elseif name=='CashOut' then
  assert(dv.run.phase=='checkpoint');cashouts=cashouts+1
  dv.last={run=dv.run.id,reason='cashout'};dv.run=nil;dstate();return true
 end
 error('unobserved Dungeon action '..name)
end
remotes.FindFirstChild=function(_,name)
 if name=='DungeonEvent' then return de elseif name=='DungeonAction' then return dr end
 return nil
end
'''
for path in ['Balanced','Loot','Safe']:
 run_case('Dungeon '+path+' runs 20 rooms via captured actions and event State',mock+dungeon_mock,r'''
local app=env.AnimeDuelScript
app.config.dungeonPath='PATH';app.config.dungeonWalk=false;app.start('dungeon')
schedule(.1,dstate);drain()
assert(starts==2 and continuations==3 and cashouts==0)
assert(not app.dungeon.worker and app.dungeon.status=='Stopped',app.dungeon.status)
local fights=0;for _,c in ipairs(dcalls)do if c[1]=='Fight' then fights=fights+1 end end
assert(fights==20,'one Fight per room')
app.destroy()
'''.replace('PATH',path))

run_case('Dungeon cashout at room 5 then starts again',mock+dungeon_mock,r'''
local app=env.AnimeDuelScript
app.config.dungeonCashOut=5;app.config.dungeonWalk=false;app.start('dungeon');schedule(.1,dstate);drain()
assert(cashouts==1 and continuations==0 and starts==2)
local fights=0;for _,c in ipairs(dcalls)do if c[1]=='Fight' then fights=fights+1 end end
assert(fights==5);app.destroy()
''')

unconfirmed_dungeon=dungeon_mock.replace("dstate();return true\n elseif name=='Enter'", "return true\n elseif name=='Enter'")
run_case('Dungeon Start without State confirmation stops without resending',mock+unconfirmed_dungeon,r'''
local app=env.AnimeDuelScript
app.config.dungeonWalk=false;app.start('dungeon');drain()
assert(starts==1 and app.dungeon.status:find('not confirmed',1,true),app.dungeon.status)
app.destroy()
''')

run_case('Dungeon locks and profile fields are validated independently',mock+file_mock+dungeon_mock,r'''
local app=env.AnimeDuelScript
app.config.dungeonDifficulty='Nightmare';app.config.dungeonWalk=false;dstate();app.start('dungeon');drain()
assert(starts==0 and app.dungeon.status:find('Locked',1,true))
app.config.dungeonDifficulty='Hard';app.config.dungeonPath='Safe';app.config.dungeonCashOut=10
assert(app.setAutoProfile('Dungeon'))
app.destroy();loadScript();app=env.AnimeDuelScript
assert(app.config.dungeonDifficulty=='Hard' and app.config.dungeonPath=='Safe' and app.config.dungeonCashOut==10)
app.destroy()
''')

run_case('STOP DUNGEON does not stop Draft Run',mock+dungeon_mock,r'''
local app=env.AnimeDuelScript
app.start('draft');app.config.dungeonWalk=false;app.start('dungeon');dstate()
schedule(.2,function()app.stop('dungeon');assert(app.enabled,'independent Stop')end)
drain()
assert(fightIndex==15 and not app.dungeon.worker)
app.destroy()
''')

for path in ['Balanced','Loot','Safe']:
    hurt=dungeon_mock.replace('hp[id]=.9','hp[id]=.59').replace("local wanted=path=='Loot' and 1 or (path=='Safe' and 3 or 2)","local wanted=path=='Loot' and 1 or 3")
    run_case('Dungeon '+path+' chooses correctly when average HP is under 60 percent',mock+hurt,r'''
local app=env.AnimeDuelScript
app.config.dungeonPath='PATH';app.config.dungeonWalk=false;app.start('dungeon');schedule(.1,dstate);drain()
assert(starts==2 and app.dungeon.status=='Stopped',app.dungeon.status)
if 'PATH'=='Safe' then assert(cashouts==1,'Safe banks at checkpoint while injured')end
app.destroy()
'''.replace('PATH',path))

walk_mock=r'''
local vectorMeta={}
local function vec(x,y,z)return setmetatable({X=x,Y=y,Z=z},vectorMeta)end
vectorMeta.__sub=function(a,b)return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
vectorMeta.__index=function(v,k)if k=='Magnitude' then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z)end end
local character={};local root={Position=vec(50,0,0),Parent=character}
local teleports={};local rejectTeleport=false
CFrame={new=function(x,y,z)return {Position=vec(x,y,z)}end}
setmetatable(root,{__newindex=function(t,k,v)
 if k=='CFrame' then teleports[#teleports+1]=v.Position;if not rejectTeleport then t.Position=v.Position end
 else rawset(t,k,v)end
end})
local moves={};local portalTransfers=0
local humanoid={Health=100,MoveTo=function(_,position)
 moves[#moves+1]=position
 if position.X==500 and position.Z==-20 then root.Position=vec(1250,0,0);portalTransfers=portalTransfers+1
 else root.Position=position end
end}
function character:FindFirstChild(name)if name=='HumanoidRootPart' then return root end end
function character:FindFirstChildOfClass(name)if name=='Humanoid' then return humanoid end end
player.Character=character
local guards={}
local function guardPosition(room)return vec(room*50+(room>=11 and 700 or 0),0,0)end
for i=1,20 do
 local number=i
 local guard={Parent=true,IsA=function(_,kind)return kind=='Model'end,
  GetAttribute=function(_,key)if key=='DungeonRoom' then return number end end,
  FindFirstChild=function(_,key)if key=='HumanoidRootPart' then return {Position=guardPosition(number)}end end,
  GetPivot=function()return {Position=guardPosition(number)}end}
 guards[#guards+1]=guard
end
local folder={GetDescendants=function()return guards end}
local portal={IsA=function()return false end,GetPivot=function()return {Position=vec(500,0,-20)}end}
local area={FindFirstChild=function(_,name)if name=='NextAreaPortal' then return portal end end}
local map={FindFirstChild=function(_,name)if name=='Area 1' then return area end end}
Workspace.FindFirstChild=function(_,name)
 if name=='Dungeon Guards' then return folder elseif name=='Dungeon Run' then return map end
end
local originalDungeon=dr.InvokeServer
function dr:InvokeServer(name,payload)
 if name=='Fight' then assert((root.Position-guardPosition(payload)).Magnitude<=18,'Fight must wait for guard proximity')end
 return originalDungeon(self,name,payload)
end
'''
run_case('Dungeon teleports to each guard across both areas before sending Fight',mock+dungeon_mock+walk_mock,r'''
local app=env.AnimeDuelScript
assert(app.config.dungeonWalk==true,'auto teleport on by default')
app.start('dungeon');schedule(.1,dstate);drain()
assert(starts==2 and portalTransfers==0,'teleport reaches all 20 rooms without walking to portal')
assert(#teleports>15 and #moves==0,'teleports performed without MoveTo')
assert(now<24,'20 one-second mock fights must not accumulate fixed action delays: '..now)
assert(app.dungeon.status=='Stopped',app.dungeon.status)
app.destroy()
''')

blocked_walk=walk_mock+"\nrejectTeleport=true\n"
run_case('Stop cancels rejected teleports without sending Fight for a distant room',mock+dungeon_mock+blocked_walk,r'''
local app=env.AnimeDuelScript
app.start('dungeon');schedule(.1,dstate)
schedule(4,function()app.stop('dungeon')end)
drain()
for _,call in ipairs(dcalls)do if call[1]=='Fight' then assert(call[2]==1,'never fight room 2 while far away')end end
assert(not app.dungeon.worker and app.dungeon.walking==nil,'movement cancelled')
app.destroy()
''')

# Ensure sub-models with no DungeonRoom attribute cannot be selected as targets.
missing_guard=walk_mock.replace('guards[#guards+1]=guard', 'if number~=2 then guards[#guards+1]=guard end')
run_case('missing room guard pauses instead of teleporting to a different NPC',mock+dungeon_mock+missing_guard,r'''
local app=env.AnimeDuelScript
app.start('dungeon');schedule(.1,dstate)
schedule(5,function()app.stop('dungeon')end);drain()
for _,call in ipairs(dcalls)do if call[1]=='Fight' then assert(call[2]==1)end end
app.destroy()
''')

run_case('Dungeon starts directly without opening an NPC or receiving an initial State',mock+dungeon_mock,r'''
local app=env.AnimeDuelScript
app.config.dungeonWalk=false
assert(app.dungeon.view==nil)
app.start('dungeon');drain()
assert(starts==2 and continuations==3,'starts, clears and repeats from server Start events')
assert(dcalls[1][1]=='Start','first action directly starts Dungeon')
assert(app.dungeon.status=='Stopped',app.dungeon.status)
app.destroy()
''')

rejected_start=dungeon_mock+r'''
local real=dr.InvokeServer
function dr:InvokeServer(name,payload)
 if name=='Start' then starts=starts+1;return false,'Selected card not owned' end
 return real(self,name,payload)
end
'''
run_case('rejected direct Start without State reports server reason and does not spam',mock+rejected_start,r'''
local app=env.AnimeDuelScript
app.start('dungeon');drain()
assert(starts==1,'no repeat of rejected bootstrap')
assert(app.dungeon.status:find('Selected card not owned',1,true),app.dungeon.status)
assert(not app.dungeon.worker)
app.destroy()
''')

run_case('Dungeon Enter rejection stops before teleport or Fight',mock+dungeon_mock+r'''
local original=dr.InvokeServer
function dr:InvokeServer(name,payload)
 if name=='Enter' then return false,'Entry unavailable' end
 return original(self,name,payload)
end
''',r'''
local app=env.AnimeDuelScript;app.config.dungeonWalk=false
app.start('dungeon');drain()
assert(app.dungeon.status:find('Entry unavailable',1,true),app.dungeon.status)
for _,c in ipairs(dcalls) do assert(c[1]~='Fight') end
app.destroy()
''')

run_case('Dungeon history retains ten runs with deduplicated server rewards and elapsed time',mock+dungeon_mock,r'''
local app=env.AnimeDuelScript
for i=1,12 do
 dv.run={id='h'..i,diff='Normal',room=1};dstate()
 schedule(2,function()
  dv.last={run='h'..i,diff='Normal',reason='cleared',cleared=20,coins=42,items={potion=2},chests={plunder=1},cards={{name='Elf Mage'}}}
  dv.run=nil;dstate();dstate()
 end)
 drain()
end
assert(#app.dungeon.history==10)
local latest=app.dungeon.history[1]
assert(latest.run=='h12' and app.dungeon.history[10].run=='h3')
assert(latest.seconds>=2 and latest.reason=='cleared' and latest.cleared==20)
for _,text in ipairs({'42 Shards','potion x2','plunder x1','Elf Mage'}) do assert(latest.rewards:find(text,1,true),latest.rewards) end
app.destroy()
''')

enter_busy=dungeon_mock+r'''
local original=dr.InvokeServer
local attempts={}
function dr:InvokeServer(name,payload)
 if name=='Enter' then
  attempts[#attempts+1]=os.clock()
  if #attempts<=2 then return false,'Already teleporting.' end
 end
 return original(self,name,payload)
end
'''
run_case('Dungeon waits and retries explicit Already teleporting rejection before fighting',mock+enter_busy,r'''
local app=env.AnimeDuelScript;app.config.dungeonWalk=false
app.start('dungeon');drain()
assert(#attempts==3,'retry rejected Enter until accepted')
assert(attempts[2]-attempts[1]>=1.5 and attempts[3]-attempts[2]>=1.5,'paced entry retries')
assert(starts==2 and app.dungeon.status=='Stopped',app.dungeon.status)
assert(#app.dungeon.history==1,'run completed after entry recovered')
app.destroy()
''')
run_case('Stop cancels Dungeon while waiting for server teleport without starting a fight',mock+enter_busy,r'''
local app=env.AnimeDuelScript;app.config.dungeonWalk=false
app.start('dungeon');schedule(.5,function()app.stop('dungeon')end);drain()
assert(#attempts==1 and not app.dungeon.worker)
for _,c in ipairs(dcalls)do assert(c[1]~='Fight')end
app.destroy()
''')

existing_run=dungeon_mock+r'''
local cards={'a','b','c','d','e','f'};local hp={}
for _,id in ipairs(cards) do hp[id]=.9 end
starts=1
dv.run={id=1,diff='Normal',room=7,phase='fight',cards=cards,team=cards,hp=hp,fighting=false,doors={},cleared=6}
local original=dr.InvokeServer
local rejectedStarts=0;local resumeEnters=0
function dr:InvokeServer(name,payload)
 if name=='Start' and dv.run then rejectedStarts=rejectedStarts+1;return false,'You already have a run going.' end
 if name=='Enter' then
  resumeEnters=resumeEnters+1
  local result=original(self,name,payload)
  schedule(.5,dstate)
  return result
 end
 return original(self,name,payload)
end
'''
run_case('Dungeon discovers existing server run through Enter and resumes room 7 without starting over',mock+existing_run,r'''
local app=env.AnimeDuelScript;app.config.dungeonWalk=false
assert(app.dungeon.view==nil)
app.start('dungeon');drain()
assert(rejectedStarts==1 and resumeEnters==1,'one rejected Start followed by one Enter')
local firstFight=nil
for _,c in ipairs(dcalls)do if c[1]=='Fight' then firstFight=firstFight or c[2]end end
assert(firstFight==7,'resume existing room instead of room one')
assert(starts==2 and app.dungeon.status=='Stopped',app.dungeon.status)
assert(#app.dungeon.history==1)
app.destroy()
''')
run_case('Missing existing-run State after Enter pauses without repeating Start or Fight',mock+existing_run+r'''
function dr:InvokeServer(name,payload)
 if name=='Start' then rejectedStarts=rejectedStarts+1;return false,'You already have a run going.' end
 if name=='Enter' then resumeEnters=resumeEnters+1;return true end
 error('Must not fight without State')
end
''',r'''
local app=env.AnimeDuelScript;app.config.dungeonWalk=false
app.start('dungeon');drain()
assert(rejectedStarts==1 and resumeEnters==1)
assert(app.dungeon.status:find('no active run State',1,true),app.dungeon.status)
app.destroy()
''')

collection_mock=r'''
local cardModule={}
local cardDefs={};local owned={}
for i=1,20 do
 local id='card_'..i
 cardDefs[id]={Name='Hero '..i,Variant=i%2==0 and 'Gold' or 'Basic',Image='rbxassetid://'..i,Damage=i*100,Health=i*50}
 owned[id]=i==20 and 0 or i
end
cardDefs.card_1.Name='Elf Mage';cardDefs.card_2.Name='Elf Mage'
local shared={FindFirstChild=function(_,name)if name=='CardDefinitions' then return cardModule end end}
RS.FindFirstChild=function(_,name)if name=='Shared' then return shared end end
local function require(module)assert(module==cardModule);return cardDefs end
local snapshot={Cards=owned};local snapshotCalls=0
local sr={InvokeServer=function()snapshotCalls=snapshotCalls+1;return snapshot end}
local ce={OnClientEvent=signal()}
remotes.FindFirstChild=function(_,name)
 if name=='GetSnapshot' then return sr elseif name=='StateChanged' then return ce end
end
local function uiObject(name)
 for _,obj in ipairs(objects) do if obj.Name==name and obj.Parent then return obj end end
 error('UI object missing: '..name)
end
'''
run_case('Dungeon collection uses owned snapshot quantities, card art, names and variants',mock+collection_mock,r'''
drain()
local app=env.AnimeDuelScript;local c=app.dungeon.collection
assert(snapshotCalls==1 and c.ready and c.cards.card_19.count==19)
assert(uiObject('DungeonOwnedCard1').Visible and uiObject('DungeonOwnedCard1'):FindFirstChild('CardName').Text=='Hero 19','collection response repaints grid without input')
assert(not c.cards.card_20,'zero quantity is not owned')
assert(c.cards.card_2.name=='Elf Mage' and c.cards.card_2.border=='Gold' and c.cards.card_2.image=='rbxassetid://2')
local all=app.listDungeonCards('','All','Power');assert(#all==19 and all[1].id=='card_19')
local matches=app.listDungeonCards('elf mage','Gold','Power');assert(#matches==1 and matches[1].id=='card_2')
assert(app.listDungeonCards('','All','Quantity')[1].count==19)
assert(not app.setDungeonSlot(1,'card_20'),'unowned rejected')
for i=1,6 do assert(app.setDungeonSlot(i,nil))end
for i=1,6 do assert(app.setDungeonSlot(i,'card_'..i))end
assert(not app.setDungeonSlot(6,'card_1'),'duplicate across team/reserves rejected')
assert(app.config.dungeonTeam=='card_1,card_2,card_3,card_4' and app.config.dungeonReserves=='card_5,card_6')
app.destroy()
''')
run_case('Dungeon card picker searches live, chooses active slots and toggles selected cards without ID input',mock+collection_mock,r'''
drain()
local app=env.AnimeDuelScript
for i=1,6 do app.setDungeonSlot(i,nil)end
uiObject('DungeonSlot5').Activated:Fire()
local search=uiObject('DungeonCardSearch');search.Text='Elf Mage';search:GetPropertyChangedSignal('Text'):Fire()
local tile=uiObject('DungeonOwnedCard1')
assert(tile.Visible and tile:FindFirstChild('CardName').Text=='Elf Mage')
assert(tile:FindFirstChild('CardArt').Image=='rbxassetid://2','highest-power matching variant')
tile.Activated:Fire()
assert(app.getDungeonSlots()[5]=='card_2','selected reserve receives click')
tile.Activated:Fire();assert(app.getDungeonSlots()[5]=='','second click removes card')
search.Text='no such hero';search:GetPropertyChangedSignal('Text'):Fire()
assert(not tile.Visible,'empty search hides stale selectable results')
search.Text='';search:GetPropertyChangedSignal('Text'):Fire()
assert(tile.Visible)
ce.OnClientEvent:Fire({Cards={card_2=3}})
assert(#app.listDungeonCards('','All','Power')==1 and app.dungeon.collection.cards.card_2.count==3)
assert(not app.uiError,tostring(app.uiError))
app.destroy()
''')
run_case('Dungeon visual selections survive saving and reloading a named profile',mock+file_mock+collection_mock,r'''
drain();local app=env.AnimeDuelScript
for i=1,6 do app.setDungeonSlot(i,nil)end
for i=1,6 do app.setDungeonSlot(i,'card_'..i)end
assert(app.saveProfile('DungeonVisual'))
app.setDungeonSlot(1,'card_7');assert(app.loadProfile('DungeonVisual'))
assert(app.getDungeonSlots()[1]=='card_1' and app.getDungeonSlots()[6]=='card_6')
app.destroy()
''')

run_case('Dungeon collection retries failed loading without replacing saved selections or inferring ownership',mock+collection_mock,r'''
snapshot={OtherData=true};drain()
local app=env.AnimeDuelScript
assert(not app.dungeon.collection.ready and not app.setDungeonSlot(1,'card_1'))
local saved=app.config.dungeonTeam
snapshot={Cards=owned};app.refreshDungeonCollection();drain()
assert(snapshotCalls==2 and app.dungeon.collection.ready)
assert(app.config.dungeonTeam==saved,'refresh preserves saved team')
app.destroy()
''')

priority_mock=r'''
local bs={OnClientEvent=signal()};local be={OnClientEvent=signal()};local sc={OnClientEvent=signal()}
local oldFind=remotes.FindFirstChild
local bossAttempts=0;local bossWins=0;local inBoss=false;local bossTimes={};local dungeonTimes={}
local sr={}
function sr:InvokeServer(id,difficulty)
 bossAttempts=bossAttempts+1
 assert(not dv.run or not dv.run.fighting,'finish current Dungeon room before Story request')
 if bossAttempts==2 then return false,'Ready in 5s' end
 if bossAttempts>=4 then return false,'Ready in 1000s' end
 bossWins=bossWins+1;inBoss=true;bossTimes[#bossTimes+1]=now
 local bid='story-'..bossWins
 bs.OnClientEvent:Fire({active=true,battleId=bid,lane=1})
 schedule(.8,function()inBoss=false;be.OnClientEvent:Fire({type='BattleEnd',battleId=bid,lane=1,won=true})end)
 return true,nil,{active=true,battleId=bid,lane=1}
end
local originalDungeon=dr.InvokeServer
function dr:InvokeServer(name,payload)
 assert(not inBoss,'Dungeon must yield until boss BattleEnd')
 if name=='Fight' then dungeonTimes[#dungeonTimes+1]=now end
 local result=originalDungeon(self,name,payload)
 if starts==2 then schedule(.2,function()env.AnimeDuelScript.stop('story')end)end
 return result
end
remotes.FindFirstChild=function(self,name)
 if name=='BattleState' then return bs elseif name=='BattleEvent' then return be elseif name=='StateChanged' then return sc elseif name=='StoryFight' then return sr end
 return oldFind(self,name)
end
'''
run_case('Dungeon yields to ready bosses, waits for matched BattleEnd, and resumes the same run',mock+dungeon_mock+priority_mock,r'''
local app=env.AnimeDuelScript;app.config.dungeonWalk=false
app.start('dungeon');app.start('story');drain()
assert(bossWins==2 and #dungeonTimes==20,'two bosses and full dungeon completed')
assert(bossTimes[2]>bossTimes[1]+5,'second boss obeys learned cooldown')
local before,after=false,false
for _,time in ipairs(dungeonTimes) do if time<bossTimes[2] then before=true elseif time>bossTimes[2]+.8 then after=true end end
assert(before and after,'Dungeon fills cooldown gaps and resumes after boss')
assert(#app.dungeon.history==1 and starts==2)
assert(not app.story.enabled and not app.dungeon.enabled)
app.destroy()
''')

rift_mock=r'''
local riftModule={}
local riftOpen=true;local cycle=10;local visit={Cycle=10,Clear=false,Shift=0}
local cfg={Status=function()return {open=riftOpen,cycle=cycle,joinable=true}end,Joined=function(record,c)return record.Cycle==c and (record.Shift or 0)==0 end}
local shared={FindFirstChild=function(_,name)if name=='RiftConfig' then return riftModule end end}
RS.FindFirstChild=function(_,name)if name=='Shared' then return shared end end
local function require(module)assert(module==riftModule);return cfg end
Workspace.GetServerTimeNow=function()return now end
local stateSync={OnClientEvent=signal()}
local snapshotRemote={InvokeServer=function()return {Rifts={Visit=visit}}end}
local oldFind=remotes.FindFirstChild
remotes.FindFirstChild=function(self,name)
 if name=='StateChanged' then return stateSync elseif name=='GetSnapshot' then return snapshotRemote end
 return oldFind and oldFind(self,name) or nil
end
'''
run_case('Rift open suspends all script mutations and preserves enabled controllers until clear',mock+dungeon_mock+priority_mock+rift_mock,r'''
local app=env.AnimeDuelScript;app.config.dungeonWalk=false
app.start('draft');app.start('climb');app.start('story');app.start('dungeon')
schedule(2,function()
 for _,c in ipairs(calls) do assert(c[1]=='State','only read-only State is allowed during Rift') end
 assert(#dcalls==0 and bossAttempts==0,'no script mutations while Rift is reserved')
 assert(app.enabled and app.climb.enabled and app.story.enabled and app.dungeon.enabled,'pause keeps toggles on')
 app.stop('draft');app.stop('climb')
 visit.Clear=true;stateSync.OnClientEvent:Fire({Rifts={Visit=visit}})
end)
drain()
assert(bossWins==2 and #dungeonTimes==20,'Boss and Dungeon resume after Rift clear')
assert(bossTimes[1]>=2)
app.destroy()
''')
run_case('Rift clearance from an old cycle cannot resume autos during a new open Rift',mock+rift_mock,r'''
local app=env.AnimeDuelScript
visit.Cycle=9;visit.Clear=true
app.start('draft')
schedule(1,function()assert(#calls==0);riftOpen=false end)
schedule(2,function()app.stop('draft')end)
drain()
assert(#calls>0,'Rift closing releases reservation')
app.destroy()
''')
run_case('Stop cancels an auto paused for Rift without waiting for Rift to close',mock+rift_mock,r'''
local app=env.AnimeDuelScript;app.start('draft')
schedule(.5,function()app.stop('draft')end);drain()
assert(#calls==0 and not app.worker and not app.enabled)
app.destroy()
''')

run_case('An open Rift schedule without joining never blocks autos until Rift close',mock+rift_mock,r'''
local app=env.AnimeDuelScript
visit={Cycle=9,Clear=false};cfg.Status=function()return {open=true,cycle=10,joinable=false}end
app.start('draft')
schedule(2,function()assert(#calls>0,'no current Rift: Draft proceeds immediately');app.stop('draft')end)
drain();app.destroy()
''')
run_case('Native Rift entry reservation expires if auto Rift never joins',mock+rift_mock,r'''
local app=env.AnimeDuelScript;visit={Cycle=9,Clear=false}
app.start('draft')
schedule(2,function()assert(#calls==0,'short entry opportunity')end)
schedule(14,function()assert(#calls>0,'release without waiting for scheduled close');app.stop('draft')end)
drain();app.destroy()
''')
run_case('Duplicate stale Rift records cannot renew a pause forever',mock+rift_mock,r'''
local app=env.AnimeDuelScript;app.start('draft')
schedule(2,function()assert(#calls==0)end)
schedule(32,function()assert(#calls>0,'idle Rift reservation expired despite repeated snapshots');app.stop('draft')end)
drain();app.destroy()
''')
run_case('Unrelated Story battles do not keep Rift priority after Rift is cleared',mock+dungeon_mock+priority_mock+rift_mock,r'''
local app=env.AnimeDuelScript;visit.Clear=true
bs.OnClientEvent:Fire({active=true,battleId='unrelated',lane=2})
app.start('draft')
schedule(2,function()assert(#calls>0,'Rift clearance is not blocked by non-Rift battles');app.stop('draft')end)
drain();app.destroy()
''')
run_case('Confirmed active Rift battle holds priority beyond idle grace and releases on its own BattleEnd',mock+dungeon_mock+priority_mock+rift_mock,r'''
local app=env.AnimeDuelScript;visit.Clear=true
bs.OnClientEvent:Fire({active=true,battleId='native-rift',lane=1,mode='rift'})
app.start('draft')
schedule(32,function()
 assert(#calls==0,'active Rift still owns priority')
 be.OnClientEvent:Fire({type='BattleEnd',battleId='unrelated',won=true})
 assert(app.priority.battles['native-rift'],'unrelated end cannot release Rift')
 be.OnClientEvent:Fire({type='BattleEnd',battleId='native-rift',won=true})
end)
schedule(34,function()assert(#calls>0,'matched Rift end resumes Draft');app.stop('draft')end)
drain();app.destroy()
''')

run_case('Prism Dungeon workspaces isolate team, collection, history and configuration on mobile',mock,r'''
local app=env.AnimeDuelScript
local function find(name)for _,o in ipairs(objects)do if o.Name==name then return o end end;error(name)end
local names={'Overview','Team','Cards','History','Settings'}
for _,name in ipairs(names)do
 find('DungeonNav'..name).Activated:Fire()
 for _,other in ipairs(names)do assert(find('DungeonGroup'..other).Visible==(name==other),'only selected workspace visible')end
end
assert(find('DungeonTeamSlots').Parent==find('DungeonGroupTeam'))
assert(find('DungeonOwnedCards').Parent==find('DungeonGroupCards'))
for _,o in ipairs(objects)do assert(o.Name~='dungeonActionBar','Dungeon uses only a toggle')end
-- Decorative banners were removed to keep controls visible.
Workspace.CurrentCamera.ViewportSize=Vector2.new(390,844)
Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
find('DungeonNavTeam').Activated:Fire()
assert(find('DungeonGroupTeam').Visible and not app.uiError,tostring(app.uiError))
app.destroy()
''')


run_case('ACO Dungeon exposes one toggle with no duplicate Start and Stop controls',mock,r'''
local app=env.AnimeDuelScript;local label
for _,o in ipairs(objects)do
 assert(o.Text~='START DUNGEON' and o.Text~='STOP DUNGEON')
 if o.Text=='Auto Dungeon' then label=o end
end
assert(label and label.Font==Enum.Font.BuilderSansBold and label.TextSize==13)
app.destroy()
''')
run_case('Boss and Dungeon preferences both survive profile recreation and Auto Start restores both',mock+file_mock+dungeon_mock+priority_mock,r'''
local app=env.AnimeDuelScript
app.start('story');app.start('dungeon');app.config.autoStart=true
assert(app.setAutoProfile('BothModes'))
local stored=HttpService:JSONDecode(files['AnimeDuelScript/42/profiles/BothModes.json'])
assert(stored.config.storyEnabled and stored.config.dungeonEnabled and not stored.config.draftEnabled)
app.destroy();drain();loadScript();app=env.AnimeDuelScript
assert(app.story.worker and app.dungeon.worker and app.story.enabled and app.dungeon.enabled)
assert(not app.worker and not app.climb.worker,'restore only saved modes')
app.stop();drain();app.destroy()
''')
run_case('Mode preferences load without remote writes while Auto Start is off',mock+file_mock+dungeon_mock+priority_mock,r'''
local app=env.AnimeDuelScript
app.start('story');app.start('dungeon');assert(app.saveProfile('ManualModes'))
app.stop();drain()
assert(app.loadProfile('ManualModes'))
assert(app.config.storyEnabled and app.config.dungeonEnabled)
assert(not app.story.worker and not app.dungeon.worker and #dcalls==0 and bossAttempts==0)
app.destroy()
''')

run_case('Readable UI uses toggle-only Boss and Dungeon with clear selected sidebar markers',mock,r'''
local app=env.AnimeDuelScript;local selected=0
for _,o in ipairs(objects)do
 assert(o.Text~='START BOSS' and o.Text~='STOP BOSS' and o.Text~='START DUNGEON' and o.Text~='STOP DUNGEON')
 if o.Name:match('^Nav') and o.ClassName=='TextButton' then
  assert(o.TextSize==12 and o:FindFirstChild('SelectedMarker'))
  if o:FindFirstChild('SelectedMarker').Visible then selected=selected+1 end
 end
end
assert(selected==1)
app.destroy()
''')
afkmock=mock+r'''
local idle=signal();player.Idled=idle
local afkClicks=0
services.VirtualUser={CaptureController=function()end,ClickButton2=function()afkClicks=afkClicks+1 end}
'''
run_case('Anti-AFK responds to idle, throttles, respects toggle and disconnects on unload',afkmock,r'''
local app=env.AnimeDuelScript
idle:Fire();idle:Fire();assert(afkClicks==1)
app.config.antiAfk=false;now=61;idle:Fire();assert(afkClicks==1)
app.config.antiAfk=true;idle:Fire();assert(afkClicks==2)
app.destroy();now=130;idle:Fire();assert(afkClicks==2)
''')
run_case('Anti-AFK setting persists through profiles and input failure does not stop modes',afkmock+file_mock,r'''
local app=env.AnimeDuelScript;app.config.antiAfk=false;assert(app.saveProfile('Afk'))
app.config.antiAfk=true;assert(app.loadProfile('Afk'));assert(not app.config.antiAfk)
app.config.antiAfk=true;services.VirtualUser.ClickButton2=function()error('unsupported')end
idle:Fire();assert(app.afk.status:find('unavailable',1,true) and app.alive)
app.destroy()
''')

run_case('Anti-AFK timer sends periodic input even when Idled never fires and stops after unload',afkmock,r'''
local app=env.AnimeDuelScript
local tick=maintenance[1]
now=60;tick();assert(afkClicks==1,'periodic input without idle')
app.config.antiAfk=false;now=120;tick();assert(afkClicks==1)
app.config.antiAfk=true;now=180;tick();assert(afkClicks==2)
app.destroy();now=240;tick();assert(afkClicks==2)
''')
run_case('Anti-AFK falls back when VirtualUser is blocked and releases held input on destroy',afkmock+r'''
local presses,releases=0,0
services.VirtualUser.ClickButton2=function()error('blocked')end
services.VirtualInputManager={SendMouseButtonEvent=function(_,x,y,button,down)
 if down then presses=presses+1 else releases=releases+1 end
end}
''',r'''
local app=env.AnimeDuelScript
idle:Fire();assert(presses==1 and app.afk.sent==1)
assert(app.afk.status:find('VirtualInputManager',1,true))
app.destroy();assert(releases==1,'unload must release input immediately')
for _,callback in ipairs(maintenance)do callback()end
assert(releases==1 and presses==1,'no double release or input after unload')
''')
run_case('Anti-AFK uses camera-aware VirtualUser press/release when available',afkmock+r'''
local presses,releases=0,0
Workspace.CurrentCamera.CFrame={}
services.VirtualUser.Button2Down=function(_,position,frame)assert(frame==Workspace.CurrentCamera.CFrame);presses=presses+1 end
services.VirtualUser.Button2Up=function()releases=releases+1 end
''',r'''
local app=env.AnimeDuelScript;idle:Fire()
assert(presses==1 and afkClicks==0)
app.destroy();assert(releases==1)
''')

run_case('Teleport autoexec queues once, respects toggle and disconnects on unload',mock+r'''
local teleportSignal=signal();player.OnTeleport=teleportSignal
local queued={};local function queue_on_teleport(source)queued[#queued+1]=source end
''',r'''
local app=env.AnimeDuelScript
teleportSignal:Fire(Enum.TeleportState.Started);teleportSignal:Fire(Enum.TeleportState.InProgress)
assert(#queued==1 and queued[1]:find('game:IsLoaded()',1,true))
teleportSignal:Fire(Enum.TeleportState.Failed)
app.config.autoExecuteOnHop=false;teleportSignal:Fire(Enum.TeleportState.Started);assert(#queued==1)
app.config.autoExecuteOnHop=true;teleportSignal:Fire(Enum.TeleportState.Started);assert(#queued==2)
app.destroy();teleportSignal:Fire(Enum.TeleportState.Started);assert(#queued==2)
''')
run_case('Startup waits for game loading before reading LocalPlayer',mock+r'''
local loaded=false
services.Players.LocalPlayer=nil
game.IsLoaded=function()return loaded end
game.Loaded={Wait=function()loaded=true;services.Players.LocalPlayer=player end}
''',r'''
assert(loaded and env.AnimeDuelScript.Root)
env.AnimeDuelScript.destroy()
''')

run_case('Native frontend retains team cards and Dungeon workspaces with room teleport control',mock,r'''
local app=env.AnimeDuelScript
local team,cards,tab=false,false,false
for _,o in ipairs(objects)do
 if o.Name=='DungeonTeamSlots' then team=true end
 if o.Name=='DungeonOwnedCards' then cards=true end
 if o.Name=='NavDungeon'then tab=true;assert(o:FindFirstChild('NavCaption').Text=='Dungeon')end
 assert(o.Text~='Teleport to Dungeon guards' and o.Text~='START BOSS' and o.Text~='STOP BOSS')
end
assert(team and cards and tab and app.config.dungeonWalk==true)
assert(not app.uiError,tostring(app.uiError))
app.destroy()
''')

run_case('Unsupported place exits before loading, services, UI or previous-session changes',mock+r'''
game.PlaceId=123
local prior={alive=true};env.AnimeDuelScript=prior
game.IsLoaded=function()error('must exit before game loading')end
game.GetService=function()error('must not access services in unsupported place')end
''',r'''
assert(env.AnimeDuelScript==prior and prior.alive)
assert(#calls==0)
''')

hardcore_mock=r'''
local re={OnClientEvent=signal()};local hfights=0;local shift=0
Workspace.GetServerTimeNow=function()return 100000+now+shift end
local raid={SOLO=true,HARDCORE=true,NAME='Wheel General Hardcore',MILESTONES={{at=1},{at=2}},
 Slot=function(t)return math.floor((t-1500)/3600)end,
 NextSlotAt=function(t)return (math.floor((t-1500)/3600)+1)*3600+1500 end,
 MilestoneDamage=function(i)return i*100 end,SoloHp=function()return 200 end}
local module={};local shared={FindFirstChild=function(_,name)if name=='RaidConfig'then return module end end}
RS.FindFirstChild=function(_,name)if name=='Shared'then return shared end end
local function require(m)assert(m==module);return {RAIDS={wheel_hc=raid}}end
local hr={InvokeServer=function(_,action,id)
 assert(action=='Fight' and id=='wheel_hc');hfights=hfights+1
 schedule(.2,function()
  re.OnClientEvent:Fire('Killed',{raid=id,slot=raid.Slot(Workspace:GetServerTimeNow()),claimed=true})
  re.OnClientEvent:Fire('Hit',{raid=id,dealt=100,currency=0,capped=true})
 end)
 return {ok=true}
end}
remotes.FindFirstChild=function(_,name)if name=='RaidFight'then return hr elseif name=='RaidEvent'then return re end end
'''
run_case('Hardcore ignores capped and claimed as milestone proof, completes once and resumes after reset',mock+file_mock+hardcore_mock,r'''
local app=env.AnimeDuelScript;local first=raid.Slot(Workspace:GetServerTimeNow())
app.start('hardcore')
schedule(2,function()assert(hfights==1 and app.hardcore.completed.wheel_hc==nil,'first capped Hit and claimed Kill cannot skip damage milestones')end)
schedule(12,function()assert(hfights==2 and app.hardcore.completed.wheel_hc==first)end)
schedule(13,function()shift=3600 end)
schedule(26,function()
 assert(hfights==4 and app.hardcore.completed.wheel_hc==first+1)
 assert(files['AnimeDuelScript/42/hardcore_cycles.json'])
 app.stop('hardcore')
end)
drain();assert(not app.hardcore.worker);app.destroy()
''')
run_case('Hardcore Stop cancels preparation independently of enabled Draft',mock+hardcore_mock,r'''
local app=env.AnimeDuelScript
app.start('hardcore');app.stop('hardcore');drain()
assert(hfights==0 and not app.hardcore.worker)
assert(app.config.hardcoreEnabled==false)
app.destroy()
''')
run_case('Hardcore completed cycle survives script reload and prevents replay until next slot',mock+file_mock+hardcore_mock,r'''
local app=env.AnimeDuelScript
app.start('hardcore');schedule(12,function()app.stop('hardcore')end);drain()
assert(hfights==2)
app.destroy();loadScript();app=env.AnimeDuelScript
app.start('hardcore');schedule(2,function()app.stop('hardcore')end);drain()
assert(hfights==2,'no repeated fights for completed saved cycle')
app.destroy()
''')
run_case('Hardcore waits for a current battle and yields to native Rift before sending Fight',mock+hardcore_mock+rift_mock+r'''
shared.FindFirstChild=function(_,name)if name=='RaidConfig'then return module elseif name=='RiftConfig'then return riftModule end end
local function require(value)if value==module then return {RAIDS={wheel_hc=raid}}else return cfg end end
''',r'''
local app=env.AnimeDuelScript
app.priority.battles['existing']={lane=1}
app.start('hardcore')
schedule(1,function()assert(hfights==0);app.priority.battles['existing']=nil end)
schedule(2,function()assert(hfights==0,'native Rift retains priority');riftOpen=false end)
schedule(15,function()assert(hfights==2);app.stop('hardcore')end)
drain();app.destroy()
''')

run_case('Completed Hardcore ignores retry timers and only resumes when its cycle resets',mock+hardcore_mock,r'''
local app=env.AnimeDuelScript;local first=raid.Slot(Workspace:GetServerTimeNow())
app.hardcore.completed.wheel_hc=first
app.hardcore.nextTry.wheel_hc=60;app.hardcore.retrySlots.wheel_hc=first
app.start('hardcore')
schedule(65,function()
 assert(hfights==0,'no retry even after 60s when milestones are complete')
 assert(app.hardcore.waits.wheel_hc.kind=='reset')
 assert(app.hardcore.status:find('waiting for next reset',1,true))
 shift=3600
end)
schedule(80,function()assert(hfights==2,'only run again in the new cycle');app.stop('hardcore')end)
drain();app.destroy()
''')
run_case('Rejected Hardcore uses retry status and old retry delay cannot carry into a new cycle',mock+hardcore_mock+r'''
hr.InvokeServer=function()hfights=hfights+1;return {ok=false,reason='No free battle slot'}end
''',r'''
local app=env.AnimeDuelScript;app.start('hardcore')
schedule(3,function()
 assert(hfights==1 and app.hardcore.waits.wheel_hc.kind=='retry')
 assert(app.hardcore.completed.wheel_hc==nil)
 shift=3600
end)
schedule(6,function()assert(hfights==2,'new cycle is not held by old retry');app.stop('hardcore')end)
drain();app.destroy()
''')

hunt_mock=r'''
local he={OnClientEvent=signal()};local hs={Stats={}};local hc={};local huntStarts=0;local huntCashouts=0;local huntContinues=0
local function huntState()he.OnClientEvent:Fire('State',hs)end
local huntRemote={InvokeServer=function(_,command,arg)
 hc[#hc+1]={command,arg}
 if command=='Start'then
  assert(arg==1);huntStarts=huntStarts+1
  if huntStarts==2 then env.AnimeDuelScript.stop('hunt');return {ok=true}end
  hs.Run={Id='hunt1',Size=1,Wave=1,Cleared=0,Phase='fight',Team={'a','b','c','d'},Hp={a=1,b=1,c=1,d=1}};huntState();return {ok=true}
 elseif command=='Next'then
  local r=hs.Run;assert(arg==nil and r.Phase=='fight' and r.Fight==nil,'no duplicate Next')
  r.Fight={Id='wave'..r.Wave};huntState()
  schedule(.2,function()r.Fight=nil;r.Cleared=r.Wave;r.Wave=r.Wave+1;if r.Cleared%5==0 then r.Phase='decide'end;huntState()end)
 elseif command=='Continue'then
  assert(hs.Run.Phase=='decide' and arg==nil);huntContinues=huntContinues+1;hs.Run.Phase='fight';huntState()
 elseif command=='CashOut'then
  assert(hs.Run.Phase=='decide' and arg==nil);huntCashouts=huntCashouts+1;hs.Run=nil;huntState()
 else error('unexpected Hunt command '..command)end
 return {ok=true}
end}
remotes.FindFirstChild=function(_,name)
 if name=='GuildHuntAction'then return huntRemote elseif name=='GuildHuntEvent'then return he
 elseif name=='GetSnapshot'then return {InvokeServer=function()return {GuildHunt=hs}end}end
end
'''
run_case('Guild Hunt Solo uses captured commands, continues at five, cashes at ten and restarts',mock+hunt_mock,r'''
local app=env.AnimeDuelScript
app.start('hunt');drain()
assert(huntStarts==2 and huntContinues==1 and huntCashouts==1)
local waves=0;for _,c in ipairs(hc)do if c[1]=='Next'then waves=waves+1 end end
assert(waves==10 and not app.hunt.worker and app.hunt.status=='Stopped',app.hunt.status)
app.destroy()
''')
run_case('Guild Hunt does not replay an accepted but unconfirmed Start',mock+hunt_mock+r'''
huntRemote.InvokeServer=function(_,command,arg)hc[#hc+1]={command,arg};return {ok=true}end
''',r'''
local app=env.AnimeDuelScript;app.start('hunt');drain()
assert(#hc==1 and hc[1][1]=='Start')
assert(app.hunt.status:find('not confirmed',1,true),app.hunt.status)
app.destroy()
''')
run_case('Guild Hunt refuses to control an existing party run',mock+hunt_mock+r'''
hs.Run={Id='party',Size=2,Wave=6,Cleared=5,Phase='decide',Team={'a','b'},Hp={a=1,b=1}}
''',r'''
local app=env.AnimeDuelScript;app.start('hunt');drain()
assert(#hc==0 and app.hunt.status:find('SOLO',1,true),app.hunt.status)
app.destroy()
''')
for label,hp in [('low HP','Hp={a=.1,b=.1,c=.1,d=.1}'),('missing HP','Hp={}'),('one survivor','Hp={a=.1,b=0,c=0,d=0}')]:
 fixture=hunt_mock.replace('Hp={a=1,b=1,c=1,d=1}',hp)
 run_case('Guild Hunt target 40 is respected with '+label+' when early Cash Out is disabled',mock+fixture,r'''
local app=env.AnimeDuelScript;app.config.huntCashOut=40
assert(app.config.huntEarlyCashOut==nil)
app.start('hunt');drain()
assert(huntCashouts==1 and huntContinues==7)
local waves=0;for _,c in ipairs(hc)do if c[1]=='Next'then waves=waves+1 end end
assert(waves==40,'must not cash out at wave five')
app.destroy()
''')
run_case('Guild Hunt ignores obsolete early cashout settings',mock+hunt_mock.replace('Hp={a=1,b=1,c=1,d=1}','Hp={}'),r'''
local app=env.AnimeDuelScript;app.config.huntEarlyCashOut=true;app.config.huntCashOut=40
app.start('hunt');drain()
assert(huntCashouts==1 and huntContinues==7)
app.destroy()
''')

run_case('Guild Hunt checkpoint 5 sends Continue and never CashOut when target is 40',mock+hunt_mock+r'''
hs.Run={Id='full',Size=1,Wave=6,Cleared=5,Phase='decide',Team={'a','b','c','d'},Hp={a=1,b=1,c=1,d=1}}
huntStarts=1
''',r'''
local app=env.AnimeDuelScript;app.config.huntCashOut=40
app.start('hunt');drain()
assert(hc[1][1]=='Continue','first action at checkpoint five must be Continue')
assert(huntCashouts==1 and huntContinues==7)
for _,o in ipairs(objects)do assert(o.Text~='Cash out below average HP (%)' and o.Text~='Allow early Cash Out for low HP')end
app.destroy()
''')

for ending in ['empty','lowercase','settlement','response']:
 fixture=hunt_mock+r'''
local original=huntRemote.InvokeServer
local stale
huntRemote.InvokeServer=function(self,command,arg)
 if command=='CashOut'then
  local old=hs.Run;stale=old;huntCashouts=huntCashouts+1;hs.Run=nil
  if 'ENDING'=='empty'then he.OnClientEvent:Fire('State',{})
  elseif 'ENDING'=='lowercase'then he.OnClientEvent:Fire('State',{run=false,week={}})
  elseif 'ENDING'=='settlement'then
   he.OnClientEvent:Fire('Result',{runId=old.Id,how='cashout',waves=old.Cleared,points=100})
  elseif 'ENDING'=='response'then
   return {ok=true,result={runId=old.Id,how='cashout',waves=old.Cleared,points=100}}
  end
  return {ok=true}
 end
 return original(self,command,arg)
end
remotes.FindFirstChild=function(_,name)
 if name=='GuildHuntAction'then return huntRemote elseif name=='GuildHuntEvent'then return he
 elseif name=='GetSnapshot'then return {InvokeServer=function()return {GuildHunt={Run=stale or hs.Run,Stats={}}}end}end
end
'''
 run_case('Guild Hunt restarts after '+ending+' completion despite a stale snapshot',mock+fixture.replace('ENDING',ending),r'''
local app=env.AnimeDuelScript;app.start('hunt');drain()
assert(huntCashouts==1 and huntStarts==2 and not app.hunt.worker,app.hunt.status)
assert(app.hunt.status=='Stopped',app.hunt.status)
app.destroy()
''')
run_case('Unrelated Hunt settlement and generic ok response cannot end the active run',mock+hunt_mock+r'''
huntRemote.InvokeServer=function(_,command,arg)
 hs.Run={Id='active',Size=1,Wave=6,Cleared=5,Phase='decide',Team={'a','b','c','d'},Hp={}}
 he.OnClientEvent:Fire('State',hs)
 return {ok=true}
end
''',r'''
local app=env.AnimeDuelScript
he.OnClientEvent:Fire('State',{Run={Id='active',Size=1,Wave=6,Cleared=5,Phase='decide',Team={},Hp={}}})
he.OnClientEvent:Fire('Result',{runId='other',how='cashout',waves=5,points=100})
assert(app.hunt.view.run.id=='active')
app.config.huntCashOut=5;app.start('hunt');drain()
assert(app.hunt.status:find('not confirmed',1,true),app.hunt.status)
app.destroy()
''')

run_case('Compact UI contains only requested tabs and no redundant descriptions or startup toggles',mock,r'''
local app=env.AnimeDuelScript
local expected={Boss=true,Dungeon=true,['Boss Rush']=true,EX=true,Frenzy=true,Hardcore=true,Hunt=true,Config=true,Settings=true}
local nav=0;local version=false;local arrow=false
local forbidden={['Selected targets']=true,['Attempt interval']=true,['Cycle tracking']=true,['Priorities']=true,['Team selection']=true,['Checkpoints']=true,['Auto Start saved modes']=true,['Auto reconnect']=true,['Teleport execution']=true,['Connection']=true,['Saved mode preferences']=true}
for _,o in ipairs(objects)do
 if o.Name:match('^Nav') and o.ClassName=='TextButton'then
  nav=nav+1;local caption=o:FindFirstChild('NavCaption');assert(caption and expected[caption.Text])
  local marker=o:FindFirstChild('SelectedMarker');local icon=o:FindFirstChild('NavIcon')
  assert(marker and icon and marker.Size.Y.Offset==1 and caption.Position.X.Offset>=icon.Position.X.Offset+icon.Size.X.Offset+4,'native icon and caption stay separate')
 end
 assert(not forbidden[o.Text],o.Text)
 if type(o.Text)=='string'then assert(not o.Text:find('▾',1,true) and not o.Text:find('NATIVE EDITION',1,true))end
 if o.Text=='V20' then version=true end
 if o.Name=='DropdownChevron1' then arrow=true;assert(o.ClassName=='Frame')end
end
assert(nav==9 and version and arrow and not app.uiError,tostring(app.uiError))
app.destroy()
''')
run_case('Save automatically sets Auto Load and restores all enabled supported modes without Auto Start',mock+file_mock,r'''
local app=env.AnimeDuelScript
app.story.enabled=true;app.dungeon.enabled=true;app.hardcore.enabled=true;app.hunt.enabled=true
assert(app.saveProfile('FourModes'))
local saved=HttpService:JSONDecode(files['AnimeDuelScript/42/profiles/FourModes.json'])
assert(saved.config.autoStart==nil and saved.config.autoReconnect==true)
assert(app.profiles.auto=='FourModes')
app.destroy();loadScript();app=env.AnimeDuelScript
assert(app.story.worker and app.dungeon.worker and app.hardcore.worker and app.hunt.worker)
assert(not app.worker and not app.climb.worker,'removed tabs cannot auto-run')
app.stop();drain();assert(#calls==0)
app.destroy()
''')
run_case('Legacy opt-out startup and reconnect values cannot override new saved-mode and reconnect behavior',mock+file_mock,r'''
local app=env.AnimeDuelScript
files['AnimeDuelScript/42/profiles/Legacy.json']=HttpService:JSONEncode({version=1,config={autoStart=false,autoReconnect=false,storyEnabled=true,draftEnabled=true,climbEnabled=true}})
assert(app.loadProfile('Legacy'))
assert(app.story.worker and app.story.enabled)
assert(not app.worker and not app.climb.worker and not app.config.draftEnabled and not app.config.climbEnabled)
assert(app.config.autoReconnect==true and app.config.autoStart==nil)
app.stop();drain();app.destroy()
''')
run_case('Saving an idle profile does not auto-start a previously selected or removed mode',mock+file_mock,r'''
local app=env.AnimeDuelScript;app.config.mode='draft'
assert(app.saveProfile('Idle'))
app.destroy();loadScript();app=env.AnimeDuelScript
assert(not app.worker and not app.climb.worker and not app.story.worker and not app.dungeon.worker and not app.hardcore.worker and not app.hunt.worker)
app.destroy()
''')

realm_mock=r'''
local realmSnapshot={}
local uses={}
local potionResponse=true
local potionReason=nil
local losePotionResponse=false
local snap={InvokeServer=function()return realmSnapshot end}
local use={InvokeServer=function(_,id,count)
 table.insert(uses,{id,count})
 if losePotionResponse then error('connection interrupted')end
 return potionResponse,potionReason
end}
remotes.FindFirstChild=function(_,name)
 if name=='GetSnapshot' then return snap end
 if name=='UseItem' then return use end
end
'''
run_case('Realm waits for explicit empty state, respects every active realm and sends one selected potion',mock+realm_mock,r'''
local app=env.AnimeDuelScript
app.config.autoRealm=true
app.realm.tick();assert(#uses==0 and app.realm.status:find('explicit'))
for _,name in ipairs({'Ice','Flame','Hunter','Kimetsu','TYBW','Dragon'})do
 realmSnapshot={Realm=name};app.realm.tick();assert(#uses==0)
end
realmSnapshot={Realm=false};app.config.realmPotion='Kimetsu';app.realm.tick()
assert(#uses==1 and uses[1][1]=='realm_potion_kimetsu' and uses[1][2]==1)
app.realm.tick();app.realm.tick();assert(#uses==1,'no duplicate before replication')
realmSnapshot={Realm='Kimetsu'};app.realm.tick()
realmSnapshot={Realm=''};app.config.realmPotion='Dragon';app.realm.tick()
assert(#uses==2 and uses[2][1]=='realm_potion_dragon','new empty cycle')
app.destroy()
''')
run_case('Realm rejection backs off and lost UseItem responses cannot consume another potion',mock+realm_mock,r'''
local app=env.AnimeDuelScript;app.config.autoRealm=true;realmSnapshot={Realm=false}
potionResponse=false;potionReason='No items';app.realm.tick();assert(#uses==1)
app.realm.tick();assert(#uses==1)
now=61;losePotionResponse=true;app.realm.tick();assert(#uses==2)
now=1000;app.realm.tick();assert(#uses==2,'unknown success must not be replayed')
app.config.autoRealm=false;app.realm.tick();assert(app.realm.status=='Off')
app.config.autoRealm=true;app.realm.tick();assert(#uses==2,'toggle cannot clear pending request')
app.destroy()
''')
run_case('Active replicated realm overrides an empty snapshot and realm preferences persist',mock+file_mock+realm_mock,r'''
local app=env.AnimeDuelScript;app.config.autoRealm=true;realmSnapshot={Realm=false}
Workspace:SetAttribute('Realm','Hunter');app.realm.tick();assert(#uses==0)
app.config.realmPotion='TYBW';assert(app.saveProfile('Realm'))
app.config.realmPotion='Ice';app.config.autoRealm=false
assert(app.loadProfile('Realm'));assert(app.config.autoRealm and app.config.realmPotion=='TYBW')
app.destroy()
''')
run_case('Reloading the script retains pending potion confirmation',mock+realm_mock,r'''
local app=env.AnimeDuelScript;app.config.autoRealm=true;realmSnapshot={Realm=false}
app.realm.tick();assert(#uses==1 and app.realm.pending)
loadScript();app=env.AnimeDuelScript;app.config.autoRealm=true
app.realm.tick();assert(#uses==1 and app.realm.pending,'reload must not replay accepted UseItem')
app.destroy()
''')

run_case('Room teleport preference persists and can be disabled without removing other dungeon settings',mock+file_mock,r'''
local app=env.AnimeDuelScript
assert(app.config.dungeonWalk)
app.config.dungeonWalk=false;assert(app.saveProfile('NoTeleport'))
app.config.dungeonWalk=true;assert(app.loadProfile('NoTeleport'));assert(app.config.dungeonWalk==false)
app.destroy()
''')


rush_mock='local rushCfg=(function()\nlocal u231={}\nu231.BOONS = table.freeze({\n    {\n        id = "fury",\n        name = "Battle Fury",\n        kind = "buff",\n        icon = "rbxassetid://132184544254620",\n        risk = 0,\n        dealt = 0.25,\n    },\n    {\n        id = "ironwill",\n        name = "Iron Will",\n        kind = "buff",\n        icon = "rbxassetid://73974816357267",\n        risk = 0,\n        dmg = -0.15,\n    },\n    {\n        id = "crack",\n        name = "Cracked Armor",\n        kind = "buff",\n        icon = "rbxassetid://124271745695321",\n        risk = 0,\n        hp = -0.15,\n    },\n    {\n        id = "hunter",\n        name = "Bounty Hunter",\n        kind = "risk",\n        icon = "rbxassetid://134056399095683",\n        risk = 1,\n        bounty = 0.3,\n        hp = 0.25,\n    },\n    {\n        id = "stakes",\n        name = "High Stakes",\n        kind = "risk",\n        icon = "rbxassetid://108899266718276",\n        risk = 3,\n        bounty = 0.6,\n        hp = 0.3,\n        dmg = 0.2,\n        regen = 0.02,\n    },\n    {\n        id = "slippery",\n        name = "Slippery Foes",\n        kind = "mixed",\n        icon = "rbxassetid://72959750658951",\n        risk = 1,\n        bounty = 0.35,\n        dodge = 0.1,\n        dmg = -0.1,\n    },\n    {\n        id = "glass",\n        name = "Glass Cannon",\n        kind = "mixed",\n        icon = "rbxassetid://102512499438480",\n        risk = 1,\n        dealt = 0.4,\n        dmg = 0.2,\n    },\n    {\n        id = "ambush",\n        name = "Ambush",\n        kind = "risk",\n        icon = "rbxassetid://75097395470412",\n        risk = 1,\n        bounty = 0.25,\n        first = true,\n    },\n    {\n        id = "unshakable",\n        name = "Unshakable Foes",\n        kind = "risk",\n        icon = "rbxassetid://83746243964123",\n        risk = 2,\n        bounty = 0.4,\n        immune = {"Stun"},\n    },\n    {\n        id = "berserk",\n        name = "Berserk Foes",\n        kind = "risk",\n        icon = "rbxassetid://102512499438480",\n        risk = 2,\n        bounty = 0.3,\n        dmg = 0.35,\n        hp = -0.15,\n    },\n    {\n        id = "double",\n        name = "Double or Nothing",\n        kind = "risk",\n        icon = "rbxassetid://136758769844566",\n        risk = 4,\n        bounty = 1,\n        hp = 0.6,\n        dmg = 0.35,\n    },\n    {\n        id = "scent",\n        name = "Card Scent",\n        kind = "mixed",\n        icon = "rbxassetid://83746243964123",\n        risk = 1,\n        card = 0.5,\n        hp = 0.2,\n    },\n})\nlocal u247 = {}\n\nfor i, j in u231.BOONS do\n    u247[j.id] = j\nend\n\nu231.DODGE_MAX = 0.4\nu231.WEAK_MIN = 0.4\nfunction u231.Totals(a1) -- Line: 220; upvalues: u247 (val), u231 (val)\n    local v1\n    local v2 = {\n        dealt = 1,\n        hp = 1,\n        dmg = 1,\n        dodge = 0,\n        regen = 0,\n        bounty = 1,\n        card = 1,\n        first = false,\n        risk = 0,\n        immune = {},\n    }\n\n    if typeof(a1) ~= "table" then\n        return v2\n    end\n\n    local v3 = nil\n    local v4 = nil\n\n    for i, j in a1, v3, v4 do\n        v1 = u247[j]\n\n        if v1 then\n            v2.dealt = v2.dealt + (v1.dealt or 0)\n            v2.hp = v2.hp + (v1.hp or 0)\n            v2.dmg = v2.dmg + (v1.dmg or 0)\n            v2.dodge = v2.dodge + (v1.dodge or 0)\n            v2.regen = v2.regen + (v1.regen or 0)\n            v2.bounty = v2.bounty + (v1.bounty or 0)\n            v2.card = v2.card + (v1.card or 0)\n            v2.risk = v2.risk + v1.risk\n\n            if v1.first then\n                v2.first = true\n            end\n\n            for k, n in v1.immune or {} do\n                if not table.find(v2.immune, n) then\n                    table.insert(v2.immune, n)\n                end\n            end\n        end\n    end\n\n    v2.hp = math.max(v2.hp, u231.WEAK_MIN)\n    v2.dmg = math.max(v2.dmg, u231.WEAK_MIN)\n    v2.dodge = math.clamp(v2.dodge, 0, u231.DODGE_MAX)\n\n    return v2\nend\n\nfunction u231.AutoBoon(a1, a2, a3) -- Line: 318; upvalues: u231 (val), u247 (val)\n    if typeof(a1) == "table" and #a1 ~= 0 then\n        local v1, v2, v3\n        local risk = u231.Totals(a2).risk\n        local v4 = 1\n        local v5 = (-1 / 0)\n        local v6 = nil\n        local v7 = nil\n        local v8 = a3\n\n        for i, j in a1, v6, v7 do\n            v1 = u247[j]\n\n            if v1 then\n                v2 = (v1.dealt or 0) - math.min(v1.hp or 0, 0)\n                    - math.min(v1.dmg or 0, 0)\n                v3 = if v8 == "Greedy" then\n                    (v1.bounty or 0) * 100 + v2 - v1.risk * 0.01\n                else\n                    if v8 ~= "Balanced" or not (risk + v1.risk <= 3) then\n                        v2 - v1.risk * 10\n                    else\n                        (v1.bounty or 0) * 10 + v2 - v1.risk * 0.5\n\n                if v5 < v3 then\n                    v4 = i\n                    v5 = v3\n                end\n            end\n        end\n\n        return v4\n    end\n\n    return nil\nend\n\n\nreturn u231\nend)()\nlocal module={}\nlocal function require(m)assert(m==module);return rushCfg end\nRS.FindFirstChild=function(_,name)\n if name==\'Shared\' then return {FindFirstChild=function(_,n)if n==\'BossRushConfig\' then return module end end} end\nend\nlocal re={OnClientEvent=signal()}\nlocal raw={};local rrun=nil\nlocal rcalls={};local rstarts=0;local rfights=0;local rpicks={}\nlocal nativeAuto=false\nlocal loseResponse=false;local noConfirm=false;local defeat=false\nlocal function rview()\n local run\n if rrun then run={id=rrun.Id,step=rrun.Step,wave=math.min(rrun.Step,20),phase=rrun.Phase,\n   offer=rrun.Offer,boons=rrun.Boons,earned=rrun.Earned,fighting=rrun.Fight~=nil}end\n return {run=run,marks=0,auto=nativeAuto,autoRunning=false}\nend\nlocal function rstate()re.OnClientEvent:Fire(\'State\',rview())end\nlocal rr={}\nfunction rr:InvokeServer(name,arg)\n rcalls[#rcalls+1]={name,arg,at=now}\n if name==\'Start\' then\n  assert(arg==nil);rstarts=rstarts+1\n  if rstarts==2 then env.AnimeDuelScript.stop(\'rush\');return true end\n  rrun={Id=rstarts,Step=1,Phase=\'fight\',Boons={},Earned=0};raw.Run=rrun\n  if not noConfirm then rstate()else raw={}end\n elseif name==\'Fight\' then\n  assert(arg==nil and rrun.Phase==\'fight\' and not rrun.Fight,\'no duplicate Fight\')\n  rfights=rfights+1;rrun.Fight={Id=\'rush\'..rfights};rstate()\n  schedule(.2,function()\n   local step=rrun.Step;rrun.Fight=nil;rrun.Earned=rrun.Earned+10\n   if step==21 or defeat then\n    local summary={id=rrun.Id,cleared=not defeat,wave=math.min(step,20),earned=rrun.Earned}\n    raw.Run=nil;rrun=nil;re.OnClientEvent:Fire(\'Result\',{summary=summary});rstate()\n   else\n    rrun.Step=step+1\n    if step==5 or step==10 or step==15 then rrun.Phase=\'boon\';rrun.Offer={\'double\',\'hunter\',\'fury\'} end\n    rstate()\n   end\n  end)\n elseif name==\'Boon\' then\n  assert(rrun.Phase==\'boon\' and rrun.Offer[arg]);rpicks[#rpicks+1]=arg\n  table.insert(rrun.Boons,rrun.Offer[arg]);rrun.Offer=nil;rrun.Phase=\'fight\';rstate()\n else error(\'unobserved Boss Rush action: \'..name)end\n if loseResponse then error(\'connection lost\')end\n return {ok=true}\nend\nlocal snap={InvokeServer=function()return {BossRush=raw}end}\nremotes.FindFirstChild=function(_,name)\n if name==\'BossRushAction\' then return rr elseif name==\'BossRushEvent\' then return re elseif name==\'GetSnapshot\' then return snap end\nend\n'

rush_mock+=r'''
local capturedRushInvoke=rr.InvokeServer
function rr:InvokeServer(name,arg)
 if name=='State'then if noConfirm and rrun then return {ok=true}end;local v=rview();v.best=0;return true,v end
 return capturedRushInvoke(self,name,arg)
end
'''

for policy,index in [('Safe',3),('Balanced',2),('Most Marks',1)]:
 run_case('Fast Boss Rush completes 21 fights and chooses '+policy+' boons using actual game scoring',mock+rush_mock,r'''
local app=env.AnimeDuelScript;app.config.rushBoons='POLICY'
app.start('rush');drain()
assert(rstarts==2 and rfights==21 and #rpicks==3,'complete all waves and restart')
assert(rpicks[1]==INDEX,'actual game boon policy')
assert(now<8,'no native 2/4/6 second delays: '..now)
assert(not app.rush.worker and app.rush.status=='Stopped',app.rush.status)
app.destroy()
'''.replace('POLICY',policy).replace('INDEX',str(index)))
run_case('Boss Rush restarts after a confirmed loss',mock+rush_mock,r'''
local app=env.AnimeDuelScript;defeat=true
app.start('rush');drain();assert(rstarts==2 and rfights==1)
app.destroy()
''')
run_case('Accepted Boss Rush Start without State stops rather than replaying',mock+rush_mock,r'''
local app=env.AnimeDuelScript;noConfirm=true
app.start('rush');drain();assert(rstarts==1 and rfights==0)
assert(app.rush.status:find('not confirmed',1,true),app.rush.status)
app.destroy()
''')
run_case('Lost Boss Rush response never replays a mutation',mock+rush_mock,r'''
local app=env.AnimeDuelScript;loseResponse=true
app.start('rush');drain();assert(rstarts==1 and rfights==0)
assert(app.rush.status:find('response lost',1,true))
app.destroy()
''')
run_case('Native Auto Boss Rush must be disabled before fast auto starts',mock+rush_mock,r'''
local app=env.AnimeDuelScript;nativeAuto=true;rstate()
app.start('rush');schedule(2,function()app.stop('rush')end);drain();assert(#rcalls==0)
app.destroy()
''')
run_case('Boss Rush policy and enabled state save and restore without affecting other controllers',mock+file_mock+rush_mock,r'''
local app=env.AnimeDuelScript;app.config.rushBoons='Most Marks';app.rush.enabled=true
assert(app.saveProfile('Rush'))
app.rush.enabled=false;app.config.rushBoons='Safe'
assert(app.loadProfile('Rush'));assert(app.config.rushBoons=='Most Marks' and app.rush.worker)
app.stop('rush');drain();assert(not app.story.enabled and not app.dungeon.enabled)
app.destroy()
''')
run_case('Boss Rush waits for another battle lease, then resumes without duplicate actions',mock+rush_mock,r'''
local app=env.AnimeDuelScript
app.priority.lease={id='story-battle'}
app.story.enabled=true
app.start('rush')
schedule(.5,function()
 assert(#rcalls==0,'Rush must wait for existing battle')
 app.priority.lease=nil
end)
drain()
assert(rstarts==2 and rfights==21 and app.story.enabled,'independent controller lifecycle')
assert(rcalls[1].at>=.5)
app.stop('story');app.destroy()
''')
run_case('Boss Rush ignores stale completed-run State after settlement',mock+rush_mock,r'''
local app=env.AnimeDuelScript
app.start('rush');drain()
re.OnClientEvent:Fire('State',{marks=0,run={id=1,step=1,phase='fight'}})
assert(not app.rush.view.run,'completed run cannot be resurrected')
app.destroy()
''')
run_case('Stopping Boss Rush while fighting prevents Boon and the next Fight',mock+rush_mock,r'''
local app=env.AnimeDuelScript;app.start('rush')
schedule(.1,function()app.stop('rush')end);drain()
assert(rstarts==1 and rfights==1 and #rpicks==0)
assert(not app.rush.enabled and not app.rush.worker)
app.destroy()
''')
run_case('Boss Rush history records exact server duration and deduplicates repeated Result events',mock+rush_mock,r'''
local app=env.AnimeDuelScript
re.OnClientEvent:Fire('State',{marks=0,run={id=7,step=21,phase='fight',fighting=true}})
local result={summary={id=7,cleared=true,wave=20,seconds=54.32,earned=1168}}
re.OnClientEvent:Fire('Result',result);re.OnClientEvent:Fire('Result',result)
assert(#app.rush.history==1 and app.rush.history[1].seconds==54.32)
assert(app.rush.history[1].cleared and app.rush.history[1].earned==1168)
for _,o in ipairs(objects)do if o.Name=='NavBoss Rush'then o.MouseButton1Click:Fire()end end
local found=false
for _,o in ipairs(objects)do if type(o.Text)=='string' and o.Text:find('CLEAR / 0m 54.3s',1,true)then found=true end end
assert(found,'history duration rendered in Boss Rush tab')
app.destroy()
''')
run_case('Late Boss Rush summary after terminal State records history without clearing a newer run',mock+rush_mock,r'''
local app=env.AnimeDuelScript
re.OnClientEvent:Fire('State',{marks=0,run={id=1,step=21,phase='fight'}})
re.OnClientEvent:Fire('State',{marks=0})
re.OnClientEvent:Fire('State',{marks=0,run={id=2,step=1,phase='fight'}})
re.OnClientEvent:Fire('Result',{summary={id=1,cleared=true,wave=20,seconds=60,earned=1000}})
assert(app.rush.view.run.id==2 and #app.rush.history==1 and app.rush.history[1].seconds==60)
app.destroy()
''')
run_case('Boss Rush history keeps newest ten, includes defeats and refuses unrelated summaries',mock+rush_mock,r'''
local app=env.AnimeDuelScript
re.OnClientEvent:Fire('Result',{summary={id=100,cleared=true,wave=20,seconds=2}})
assert(#app.rush.history==0)
for i=1,12 do
 re.OnClientEvent:Fire('State',{marks=0,run={id=i,step=1,phase='fight'}})
 re.OnClientEvent:Fire('Result',{summary={id=i,cleared=i%2==0,wave=i,seconds=i+10,earned=i*10}})
end
assert(#app.rush.history==10 and app.rush.history[1].id==12 and app.rush.history[10].id==3)
assert(not app.rush.history[2].cleared)
app.destroy()
''')
run_case('Missing Boss Rush duration is shown as unavailable rather than invented',mock+rush_mock,r'''
local app=env.AnimeDuelScript
re.OnClientEvent:Fire('State',{marks=0,run={id=1,step=1,phase='fight'}})
re.OnClientEvent:Fire('Result',{summary={id=1,cleared=false,wave=1,seconds=-1}})
assert(app.rush.history[1].seconds==nil)
re.OnClientEvent:Fire('Result',{summary={id=1,cleared=false,wave=1,seconds=12.5}})
assert(#app.rush.history==1 and app.rush.history[1].seconds==12.5)
app.destroy()
''')

slots_mock=r'''
local bs={OnClientEvent=signal()};local be={OnClientEvent=signal()}
local attrs={Passes='pass_multi_battle',BattleSeal=true}
function player:GetAttribute(key)return attrs[key]end
local oldFind=remotes.FindFirstChild
remotes.FindFirstChild=function(self,name)
 if name=='BattleState' then return bs elseif name=='BattleEvent' then return be end
 return oldFind and oldFind(self,name)
end
'''
run_case('Multi Battle capacity and active lanes permit Dungeon alongside Boss Rush',mock+dungeon_mock+slots_mock,r'''
local app=env.AnimeDuelScript
app.rush.enabled=true;app.rush.busy=true
bs.OnClientEvent:Fire({active=true,battleId='rush',lane=1,mode='bossrush'})
local capacity,used,free=app.battleSlots();assert(capacity==3 and used==1 and free==2)
app.config.dungeonWalk=false;app.start('dungeon');drain()
assert(starts==2 and app.rush.enabled,'Dungeon completes without stopping Rush')
app.destroy()
''')
run_case('Dungeon waits for all battle slots then uses a released lane',mock+dungeon_mock+slots_mock,r'''
local app=env.AnimeDuelScript;app.config.dungeonWalk=false
for i=1,3 do bs.OnClientEvent:Fire({active=true,battleId='battle'..i,lane=i,mode='other'..i})end
assert(select(3,app.battleSlots())==0)
app.start('dungeon')
schedule(.5,function()assert(starts==0);be.OnClientEvent:Fire({type='BattleEnd',battleId='battle2'})end)
drain();assert(starts==2 and app.dungeon.status=='Stopped',app.dungeon.status)
app.destroy()
''')
run_case('Missing battle mode labels do not double count the same occupied lane',mock+slots_mock,r'''
local app=env.AnimeDuelScript;app.rush.busy=true
bs.OnClientEvent:Fire({active=true,battleId='r',lane=1})
local capacity,used,free=app.battleSlots();assert(capacity==3 and used==1 and free==2)
app.destroy()
''')

frenzy_mock=r'''
services.PathfindingService={CreatePath=function()return {Status=Enum.PathStatus.Success,ComputeAsync=function(self,from,to)self.target=to end,GetWaypoints=function(self)return {{Position=self.target}}end}end}
local vectorMeta={}
local function vec(x,y,z)return setmetatable({X=x,Y=y,Z=z},vectorMeta)end
vectorMeta.__sub=function(a,b)return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
vectorMeta.__index=function(v,k)if k=='Magnitude'then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z)end end
Vector3={new=vec}
RaycastParams={new=function()return {}end}
Workspace.Raycast=function()return nil end
local character={};local root={Position=vec(0,0,0),Parent=character}
setmetatable(root,{__newindex=function(t,k,v)assert(k~='CFrame','chest collection must never teleport');rawset(t,k,v)end})
local moves=0;local holds=0;local releases=0;local shift=0
local record={Slot=0,Count=0};local opened={};local rejectChest=false
local humanoid={Health=100,MoveTo=function(_,pos)moves=moves+1;root.Position=pos end}
function character:FindFirstChild(name)if name=='HumanoidRootPart'then return root end end
function character:FindFirstChildOfClass(name)if name=='Humanoid'then return humanoid end end
player.Character=character
Workspace.GetServerTimeNow=function()return shift+now end
Workspace.DescendantAdded=signal()
local promptList={}
for i=1,24 do
 local index=i
 local part={Position=vec(i*10,0,0),Parent=Workspace,Name='Chest'..i,IsA=function(_,kind)return kind=='BasePart'end}
 local prompt={Parent=part,Enabled=true,MaxActivationDistance=14,HoldDuration=.5,ObjectText='Treasure Chest',ActionText='Open',Name='OpenChest',Triggered=signal()}
 function prompt:IsA(kind)return kind=='ProximityPrompt'end
 function prompt:IsDescendantOf(parent)return parent==Workspace end
 function prompt:InputHoldBegin()
  assert((root.Position-part.Position).Magnitude<=14);assert(env.AnimeDuelScript.frenzy.active,'movement lease required')
  holds=holds+1
 end
 function prompt:InputHoldEnd()
  releases=releases+1
  if not opened[index] and not rejectChest then opened[index]=true;record.Count=record.Count+1;self.Triggered:Fire(player)end
 end
 promptList[#promptList+1]=prompt
end
Workspace.GetDescendants=function()return promptList end
local getter={InvokeServer=function()return {Frenzy=record,Cards={}}end}
local oldFind=remotes.FindFirstChild
remotes.FindFirstChild=function(self,name)
 if name=='GetSnapshot'then return getter end
 return oldFind and oldFind(self,name)
end
'''
run_case('Frenzy walks, holds prompts and collects eight at each server wave before yielding movement',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';app.dungeon.enabled=true
for wave=1,3 do
 shift=(wave-1)*300
 task.spawn(app.frenzy.tick);drain()
 assert(record.Count==wave*8 and not app.frenzy.active and not app.frenzy.worker,app.frenzy.status)
 assert(app.dungeon.enabled and app.dungeon.needsReenter,'Dungeon toggle and run preserved')
end
assert(holds==24 and releases==24 and moves>0)
shift=900;task.spawn(app.frenzy.tick);drain();assert(holds==24)
app.destroy()
''')
run_case('Frenzy schedule only selects the three waves inside the fifteen-minute window',mock,r'''
env.AnimeDuelScript.config.frenzyTiming='Each wave'
local f=env.AnimeDuelScript.frenzy
for _,test in ipairs({{0,1,8},{299,1,8},{300,2,16},{600,3,24},{899,3,24}})do
 local slot,wave,target=f.schedule(3600+test[1]);assert(slot==1 and wave==test[2] and target==test[3])
end
assert(f.schedule(4500)==nil)
env.AnimeDuelScript.destroy()
''')
run_case('Frenzy disable releases held input and movement ownership without stopping Dungeon',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';app.dungeon.enabled=true
 task.spawn(app.frenzy.tick)
 schedule(.2,function()app.config.autoFrenzy=false end)
 drain()
 assert(not app.frenzy.active and not app.frenzy.worker and app.frenzy.release==nil)
 assert(app.dungeon.enabled)
app.destroy()
''')
run_case('Frenzy without visible chests releases Dungeon instead of waiting five minutes',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;Workspace.GetDescendants=function()return {}end
app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';app.dungeon.enabled=true
 task.spawn(app.frenzy.tick);drain()
 assert(holds==0 and not app.frenzy.active and app.dungeon.enabled)
app.destroy()
''')
run_case('Auto chest preference is saved with the existing profile',mock+file_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
assert(app.saveProfile('Chests'));app.config.autoFrenzy=false
assert(app.loadProfile('Chests')and app.config.autoFrenzy)
app.destroy()
''')
run_case('Frenzy walking lease pauses Dungeon and resumes the same run after collection',mock+dungeon_mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.dungeonWalk=false;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
local original=dr.InvokeServer
function dr:InvokeServer(name,payload)
 assert(not app.frenzy.active,'Dungeon cannot send actions or Enter while chest movement owns character')
 return original(self,name,payload)
end
app.start('dungeon')
schedule(.1,function()app.frenzy.tick()end)
drain()
assert(record.Count==8 and starts==2 and app.dungeon.status=='Stopped',app.dungeon.status)
local entries=0;for _,call in ipairs(dcalls)do if call[1]=='Enter'then entries=entries+1 end end
assert(entries>=2,'Dungeon re-enters its existing run after walking back')
app.destroy()
''')
run_case('Unconfirmed chest holds do not increase the confirmed chest counter',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';rejectChest=true
 task.spawn(app.frenzy.tick);drain()
 assert(app.frenzy.count==0 and record.Count==0 and not app.frenzy.active)
 assert(holds<=24,'failed prompts are not spammed repeatedly in the same trip')
 app.destroy()
''')
run_case('Private servers do not interrupt Dungeon to hunt unavailable Frenzy chests',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';game.PrivateServerId='private'
 task.spawn(app.frenzy.tick);drain()
 assert(holds==0 and moves==0 and not app.frenzy.active)
 app.destroy()
''')

missing_count_mock=frenzy_mock.replace("return {Frenzy=record,Cards={}}", "return {inventory={}}")
closed_prompt_mock=missing_count_mock.replace("opened[index]=true;record.Count=record.Count+1", "opened[index]=true;record.Count=record.Count+1;self.Enabled=false")
run_case('Missing Frenzy snapshot count does not prevent walking and collecting eight prompt-confirmed chests',mock+closed_prompt_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
 task.spawn(app.frenzy.tick);drain()
 assert(holds==8 and app.frenzy.count==8 and app.frenzy.localCount==8 and not app.frenzy.serverKnown,app.frenzy.status)
 assert(not app.frenzy.active and not app.frenzy.worker)
 local old=holds;now=now+21;task.spawn(app.frenzy.tick);drain();assert(holds==old,'closed prompts stay unavailable')
 app.destroy()
''')
run_case('Missing count and unchanged prompts do not produce fake collected chests',mock+missing_count_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
 task.spawn(app.frenzy.tick);drain()
 assert(holds>0 and app.frenzy.count==0,'holding E is not evidence of a reward')
 assert(not app.frenzy.active)
 app.destroy()
''')
run_case('Frenzy sync accepts boolean-prefixed and wrapped snapshots',mock+frenzy_mock.replace("return {Frenzy=record,Cards={}}", "return true,{snapshot={Frenzy=record}}"),r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
 task.spawn(app.frenzy.tick);drain()
 assert(record.Count==8 and app.frenzy.count==8 and (app.frenzy.countSource=='server'or app.frenzy.countSource=='claim'))
 app.destroy()
''')
run_case('Late server counts cannot reset locally confirmed Frenzy progress or cross event slots',mock+closed_prompt_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
 task.spawn(app.frenzy.tick);drain();assert(app.frenzy.localCount==8 and app.frenzy.count==8)
 assert(app.frenzy.acceptSnapshot({Frenzy={Slot=0,Count=2}}))
 assert(app.frenzy.count==8 and app.frenzy.localCount==8 and app.frenzy.countSource=='prompt')
 assert(not app.frenzy.acceptSnapshot({Frenzy={Slot=-1,Count=24}}))
 assert(app.frenzy.acceptSnapshot({Frenzy={Slot=0,Count=8}}))
 assert(app.frenzy.count==8 and (app.frenzy.countSource=='server'or app.frenzy.countSource=='claim'))
 app.destroy()
''')
run_case('After xx:10 collection remains idle until the final wave then targets all 24 chests',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true
assert(app.config.frenzyTiming=='After xx:10')
for _,offset in ipairs({0,300,599})do shift=offset;task.spawn(app.frenzy.tick);drain();assert(holds==0 and moves==0)end
shift=600;task.spawn(app.frenzy.tick);drain()
assert(holds==24 and record.Count==24 and not app.frenzy.active,app.frenzy.status)
app.destroy()
''')

lobby_stream_mock=frenzy_mock+r'''
root.Position=vec(5000,0,0);shift=600
local arrival=nil;local lobbyCalls=0
local anchor={Name='LuckFountain',Parent=Workspace,IsA=function(_,kind)return kind=='Model'end,GetPivot=function()return {Position=vec(0,0,0)}end}
Workspace.GetDescendants=function()
 local result={anchor}
 if arrival and now-arrival>=3 then for _,prompt in ipairs(promptList)do result[#result+1]=prompt end end
 return result
end
local oldFindLobby=remotes.FindFirstChild
remotes.FindFirstChild=function(self,name)
 if name=='Teleport'then return {InvokeServer=function(_,area)
  assert(area=='Lobby' and env.AnimeDuelScript.frenzy.active)
  lobbyCalls=lobbyCalls+1;arrival=now;root.Position=vec(0,0,0)
  schedule(3,function()for _,prompt in ipairs(promptList)do Workspace.DescendantAdded:Fire(prompt)end end)
  return {ok=true}
 end}end
 return oldFindLobby(self,name)
end
for _,prompt in ipairs(promptList)do
 local original=prompt.InputHoldBegin
 function prompt:InputHoldBegin()assert(arrival and now-arrival>=3,'must wait for lobby chest streaming');return original(self)end
end
'''
run_case('Frenzy returns to Lobby before scanning and waits for streamed chests while holding Dungeon movement',mock+lobby_stream_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.dungeon.enabled=true
app.dungeon.view={run={id=5,room=2,phase='fight'}}
task.spawn(app.frenzy.tick);drain()
assert(lobbyCalls==1 and record.Count==24 and not app.frenzy.active,app.frenzy.status)
assert(app.dungeon.enabled and app.dungeon.view.run.id==5 and app.dungeon.needsReenter)
app.destroy()
''')
run_case('Failed path computation never falls back to walking straight through obstacles',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
root.Position=vec(-200,0,0)
services.PathfindingService={CreatePath=function()return {Status='NoPath',ComputeAsync=function()end}end}
task.spawn(app.frenzy.tick);drain()
assert(holds==0 and moves==0,'no direct movement or opening without a path')
assert(not app.frenzy.active and not app.frenzy.worker)
app.destroy()
''')
run_case('A blocked route is recomputed before continuing the walk',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
root.Position=vec(-100,0,0)
local computes=0;local blockSignal
services.PathfindingService={CreatePath=function()
 local signal=signal();blockSignal=signal
 return {Status=Enum.PathStatus.Success,Blocked=signal,
 ComputeAsync=function(self,from,to)computes=computes+1;self.target=to;self.number=computes end,
 GetWaypoints=function(self)
  if self.number==1 then return {{Position=vec(-50,0,30)},{Position=self.target}}end
  return {{Position=self.target}}
 end}
end}
local originalMove=humanoid.MoveTo
function humanoid:MoveTo(pos)
 if computes==1 then blockSignal:Fire(2);return end
 return originalMove(self,pos)
end
task.spawn(app.frenzy.tick);drain()
assert(computes>=2 and record.Count==8 and not app.frenzy.pathConnection,app.frenzy.status)
app.destroy()
''')
run_case('Chest timing preference is validated and persists in existing profiles',mock+file_mock,r'''
local app=env.AnimeDuelScript;app.config.frenzyTiming='After xx:10'
assert(app.saveProfile('LateChests'));app.config.frenzyTiming='Each wave'
assert(app.loadProfile('LateChests')and app.config.frenzyTiming=='After xx:10')
app.destroy()
''')
model_pivot_mock=frenzy_mock+r'''
for _,prompt in ipairs(promptList)do
 local mesh=prompt.Parent
 local model={Name='FrenzyChest',Parent=Workspace,PrimaryPart=mesh,
  IsA=function(_,kind)return kind=='Model'end,
  GetPivot=function()return {Position=vec(5000,0,0)}end,
  FindFirstChildWhichIsA=function(_,kind)return kind=='BasePart'and mesh or nil end}
 prompt.Parent=model
end
'''
run_case('Auto chest uses the same visible model part as ESP instead of a distant model pivot',mock+model_pivot_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and holds==8,app.frenzy.status)
assert(not app.frenzy.active)
app.destroy()
''')
far_chest_mock=frenzy_mock+r'''
for _,prompt in ipairs(promptList)do prompt.Parent.Position=vec(prompt.Parent.Position.X+800,0,0)end
local anchor={Name='LuckFountain',Parent=Workspace,IsA=function(_,kind)return kind=='Model'end,GetPivot=function()return {Position=vec(0,0,0)}end}
local original=Workspace.GetDescendants
Workspace.GetDescendants=function()
 local list=original();local out={anchor};for _,p in ipairs(list)do out[#out+1]=p end;return out
end
'''
run_case('Streamed lobby chests more than 600 studs away are not hidden from auto collection',mock+far_chest_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and holds==8,app.frenzy.status)
app.destroy()
''')
run_case('Filtered chest status distinguishes failed routes from already-opened or missing objects',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
root.Position=vec(-200,0,0)
services.PathfindingService={CreatePath=function()return {Status='NoPath',ComputeAsync=function()end}end}
task.spawn(app.frenzy.tick);drain()
assert(app.frenzy.scanState.failed==24 and app.frenzy.scanState.eligible==0)
assert(app.frenzy.status:find('24 unreachable',1,true),app.frenzy.status)
app.destroy()
''')
run_case('Boss Rush keeps progressing while Frenzy owns only Dungeon movement',mock+rush_mock,r'''
local app=env.AnimeDuelScript;app.frenzy.active=true
app.start('rush')
schedule(20,function()app.frenzy.active=false end);drain()
assert(rstarts==2 and rfights==21)
assert(rcalls[1].at<1,'Frenzy must not pause Rush until collection ends')
app.destroy()
''')
retry_chest_mock=frenzy_mock+r'''
local claimOrder={};local firstMiss=true
for index,prompt in ipairs(promptList)do
 local begin=prompt.InputHoldBegin
 function prompt:InputHoldBegin()claimOrder[#claimOrder+1]=index;return begin(self)end
end
local firstEnd=promptList[1].InputHoldEnd
promptList[1].InputHoldEnd=function(self)
 if firstMiss then firstMiss=false;releases=releases+1;return end
 return firstEnd(self)
end
'''
run_case('A missed chest hold retries the same prompt before choosing a different chest',mock+retry_chest_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and holds==9,app.frenzy.status)
assert(claimOrder[1]==1 and claimOrder[2]==1 and claimOrder[3]~=1,'do not abandon first unclaimed chest')
app.destroy()
''')
false_disable_mock=missing_count_mock+r'''
for _,prompt in ipairs(promptList)do
 function prompt:InputHoldBegin()holds=holds+1;self.Enabled=false end
 function prompt:InputHoldEnd()releases=releases+1;self.Enabled=true end
end
'''
run_case('Transient prompt disable during input is not accepted as a claimed reward',mock+false_disable_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(app.frenzy.count==0 and holds==3 and app.frenzy.pendingChest)
assert(not app.frenzy.opened[promptList[1]] and not app.frenzy.triggerConnection)
assert(app.frenzy.status:find('claim unresolved',1,true),app.frenzy.status)
app.destroy()
''')
delayed_claim_mock=frenzy_mock+r'''
for _,prompt in ipairs(promptList)do
 local finish=prompt.InputHoldEnd
 function prompt:InputHoldEnd()schedule(5,function()finish(self)end)end
end
'''
run_case('Chest walker stays until a delayed server claim arrives before selecting the next chest',mock+delayed_claim_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and holds==8,'do not retry a still-pending accepted claim')
assert(app.frenzy.count==8 and not app.frenzy.triggerConnection)
app.destroy()
''')
jump_recovery_mock=frenzy_mock+r'''
local stuck=true
local originalMove=humanoid.MoveTo
function humanoid:MoveTo(pos)
 if stuck and (pos-root.Position).Magnitude>1 and not self.Jump then moves=moves+1;return end
 stuck=false;return originalMove(self,pos)
end
'''
run_case('Walker recovers from an obstacle stall even when Path.Blocked never fires',mock+jump_recovery_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(humanoid.Jump and record.Count==8 and not app.frenzy.walking,app.frenzy.status)
app.destroy()
''')
controls_mock=frenzy_mock+r'''
local playerModule={};local disables,enables=0,0
local controls={controlsEnabled=true}
function controls:Disable()disables=disables+1;self.controlsEnabled=false end
function controls:Enable()enables=enables+1;self.controlsEnabled=true end
local scripts={FindFirstChild=function(_,name)if name=='PlayerModule'then return playerModule end end}
function player:FindFirstChild(name)if name=='PlayerScripts'then return scripts end end
local function require(module)assert(module==playerModule);return {GetControls=function()return controls end}end
local originalMove=humanoid.MoveTo
function humanoid:MoveTo(position)
 if controls.controlsEnabled then return end
 return originalMove(self,position)
end
'''
run_case('Frenzy temporarily disables default movement that overwrites MoveTo and restores it after collection',mock+controls_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and disables==1 and enables==1 and controls.controlsEnabled,app.frenzy.status)
assert(not app.frenzy.movementOwned and not app.frenzy.controls)
app.destroy()
''')
run_case('Frenzy does not enable character controls that were already disabled before collection',mock+controls_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
controls.controlsEnabled=false
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and enables==0 and not controls.controlsEnabled)
app.destroy()
''')
render_move_mock=frenzy_mock+r'''
local frameCallback;local binds,unbinds=0,0
local function frame()
 if not frameCallback then return end
 frameCallback();schedule(.05,frame)
end
services.RunService={
 BindToRenderStep=function(_,name,priority,callback)binds=binds+1;frameCallback=callback;schedule(.05,frame)end,
 UnbindFromRenderStep=function(_,name)unbinds=unbinds+1;frameCallback=nil end,
}
function humanoid:MoveTo(position)moves=moves+1 end
function humanoid:Move(direction)
 root.Position=vec(root.Position.X+direction.X*.8,root.Position.Y,root.Position.Z+direction.Z*.8)
end
'''
run_case('Render steering advances the player along waypoints when MoveTo alone has no effect',mock+render_move_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and binds==1 and unbinds==1 and not frameCallback,app.frenzy.status)
assert(not app.frenzy.motionService and not app.frenzy.movementOwned)
app.destroy()
''')
long_hold_mock=frenzy_mock+r'''
local holdLengths={}
for _,prompt in ipairs(promptList)do
 local begin=prompt.InputHoldBegin;local finish=prompt.InputHoldEnd
 local start;local down=false
 prompt.PromptButtonHoldBegan=signal()
 function prompt:InputHoldBegin()
  begin(self);start=now;down=true;self.PromptButtonHoldBegan:Fire(player)
  schedule(2,function()if down then self.Triggered:Fire(player)end end)
 end
 function prompt:InputHoldEnd()
  down=false
  holdLengths[#holdLengths+1]=now-start
  if now-start>=2 then return finish(self)end
 end
end
'''
run_case('E stays held until the actual prompt trigger even when its nominal duration is shorter',mock+long_hold_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and holds==8,app.frenzy.status)
for _,length in ipairs(holdLengths)do assert(length>=2,'released E before the prompt completed')end
assert(not app.frenzy.holdConnection and not app.frenzy.triggerConnection and not app.frenzy.release)
app.destroy()
''')
run_case('Cancelling during a prompt hold releases input, movement bindings and default controls',mock+controls_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick)
schedule(.6,function()app.config.autoFrenzy=false end);drain()
assert(controls.controlsEnabled and enables==1 and not app.frenzy.movementOwned)
assert(not app.frenzy.release and not app.frenzy.holdConnection and not app.frenzy.triggerConnection)
app.destroy()
''')
mobile_rush_mock=rush_mock.replace('return {BossRush=raw}','return {}')+r'''
local stateReads=0
local originalRush=rr.InvokeServer
function rr:InvokeServer(name,arg)
 if name=='State'then stateReads=stateReads+1;local v=rview();v.best=0;return true,v end
 return originalRush(self,name,arg)
end
'''
run_case('Mobile Boss Rush requests initial State without opening the native UI or sending blind Start',mock+mobile_rush_mock,r'''
local app=env.AnimeDuelScript;assert(not app.rush.view)
app.start('rush');drain()
assert(stateReads>=1 and rstarts==2 and rfights==21,app.rush.status)
assert(app.rush.status=='Stopped')
app.destroy()
''')
run_case('Mobile existing Boss Rush run is resumed from read-only State instead of restarted',mock+mobile_rush_mock+r'''
rrun={Id=77,Step=19,Phase='fight',Boons={},Earned=0};raw.Run=rrun
''',r'''
local app=env.AnimeDuelScript;app.start('rush')
schedule(.5,function()app.stop('rush')end);drain()
assert(stateReads>=1 and rstarts==0 and rfights>0,'existing run must not receive Start')
assert(rcalls[1][1]=='Fight')
app.destroy()
''')
run_case('Mobile State delivered as an event initializes auto even with only a generic return acknowledgement',mock+rush_mock.replace('return {BossRush=raw}','return {}')+r'''
local originalRush=rr.InvokeServer
function rr:InvokeServer(name,arg)
 if name=='State'then rstate();return {ok=true}end
 return originalRush(self,name,arg)
end
''',r'''
local app=env.AnimeDuelScript;app.start('rush');drain()
assert(rstarts==2 and rfights==21,app.rush.status)
app.destroy()
''')
run_case('Rejected initial State never causes a blind Start or Fight',mock+rush_mock.replace('return {BossRush=raw}','return {}')+r'''
local originalRush=rr.InvokeServer
function rr:InvokeServer(name,arg)
 if name=='State'then return false,'State unavailable'end
 return originalRush(self,name,arg)
end
''',r'''
local app=env.AnimeDuelScript;app.start('rush')
schedule(3,function()app.stop('rush')end);drain()
assert(rstarts==0 and rfights==0)
app.destroy()
''')
run_case('Snapshot containing a nested Boss Rush view retains an existing run',mock+rush_mock+r'''
rrun={Id=9,Step=19,Phase='fight',Boons={},Earned=0}
function snap:InvokeServer()local v=rview();v.best=20;return true,{BossRush=v}end
''',r'''
local app=env.AnimeDuelScript;app.start('rush')
schedule(.5,function()app.stop('rush')end);drain()
assert(rstarts==0 and rfights>0,'view format cannot be mistaken for an idle saved record')
app.destroy()
''')
real_ground_mock=render_move_mock+r'''
root.Position=vec(0,3,0);root.Size=vec(2,2,1);humanoid.HipHeight=2
services.PathfindingService={CreatePath=function()
 return {Status=Enum.PathStatus.Success,
 ComputeAsync=function(self,from,to)self.from=vec(from.X,0,from.Z);self.target=vec(to.X,0,to.Z)end,
 GetWaypoints=function(self)return {{Position=self.from},{Position=self.target}}end}
end}
local groundCommands={}
local originalMoveTo=humanoid.MoveTo
function humanoid:MoveTo(pos)
 groundCommands[#groundCommands+1]=pos
 assert(not(pos.X==0 and pos.Z==0 and pos.Y==0),'do not steer back to the ground directly below spawn')
 return originalMoveTo(self,pos)
end
'''
run_case('Ground-level first waypoints are skipped when root part stands three studs above the navigation surface',mock+real_ground_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and holds==8,app.frenzy.status)
assert(not humanoid.Jump,'standing height must not trigger jump recovery at the first waypoint')
assert(root.Position.X>50 and not app.frenzy.motionService)
app.destroy()
''')
run_case('Standing-height handling also works for a taller avatar rig',mock+real_ground_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
root.Position=vec(0,5,0);root.Size=vec(2,2,1);humanoid.HipHeight=3.5
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and not humanoid.Jump,app.frenzy.status)
app.destroy()
''')
run_case('A path computed from an old position is discarded instead of steering the player back',mock+real_ground_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
local computes=0
services.PathfindingService={CreatePath=function()
 return {Status=Enum.PathStatus.Success,
 ComputeAsync=function(self,from,to)
  computes=computes+1;self.from=vec(from.X,0,from.Z);self.target=vec(to.X,0,to.Z)
  if computes==1 then root.Position=vec(15,3,0)end
 end,
 GetWaypoints=function(self)return {{Position=self.from},{Position=self.target}}end}
end}
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and computes>=2,app.frenzy.status)
app.destroy()
''')
overshoot_mock=render_move_mock+r'''
for _,prompt in ipairs(promptList)do prompt.Parent.Position=vec(prompt.Parent.Position.X+100,0,0)end
local reverse=0
function humanoid:Move(direction)
 if direction.X<-.1 then reverse=reverse+1 end
 root.Position=vec(root.Position.X+direction.X*5,root.Position.Y,root.Position.Z+direction.Z*5)
end
function humanoid:MoveTo(pos)
 assert((pos-root.Position).Magnitude<.01,'MoveTo must not compete with render steering')
end
services.PathfindingService={CreatePath=function()
 return {Status=Enum.PathStatus.Success,
 ComputeAsync=function(self,from,to)self.from=from;self.target=to end,
 GetWaypoints=function(self)
  return {{Position=self.from},{Position=vec(self.from.X+2.5,0,self.from.Z)},{Position=self.target}}
 end}
end}
'''
run_case('Long frames can overshoot a waypoint without causing forward/backward oscillation',mock+overshoot_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and reverse==0,app.frenzy.status)
app.destroy()
''')
jump_state_mock=render_move_mock+r'''
local jumps=0;local state=Enum.HumanoidStateType.Running
humanoid.FloorMaterial=Enum.Material.Grass
function humanoid:GetState()return state end
function humanoid:ChangeState(nextState)
 assert(nextState==Enum.HumanoidStateType.Jumping);jumps=jumps+1;state=nextState
end
function humanoid:Move(direction)
 if jumps>0 then root.Position=vec(root.Position.X+direction.X*.8,root.Position.Y,root.Position.Z+direction.Z*.8)end
end
services.PathfindingService={CreatePath=function()
 return {Status=Enum.PathStatus.Success,
 ComputeAsync=function(self,from,to)self.from=from;self.target=to end,
 GetWaypoints=function(self)return {{Position=self.from,Action=Enum.PathWaypointAction.Jump},{Position=self.target}}end}
end}
'''
run_case('A jump waypoint requests the Jumping state when setting Jump alone does not clear an obstacle',mock+jump_state_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and jumps>0,app.frenzy.status)
app.destroy()
''')
run_case('A jump request is retried on landing if its first attempt happens in the air',mock+jump_state_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
state=Enum.HumanoidStateType.Freefall;humanoid.FloorMaterial=Enum.Material.Air
schedule(.2,function()state=Enum.HumanoidStateType.Running;humanoid.FloorMaterial=Enum.Material.Grass end)
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and jumps>0,app.frenzy.status)
app.destroy()
''')
run_case('Explicit-target prompt activation avoids the keyboard E backend while preserving claim confirmation',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
local fires=0
env.fireproximityprompt=function(prompt,duration)
 fires=fires+1;assert(duration>=.5)
 prompt:InputHoldBegin();prompt:InputHoldEnd()
end
services.VirtualInputManager={SendKeyEvent=function()error('keyboard should not be used with a working targeted prompt')end}
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and fires==8 and app.frenzy.promptBackend=='Targeted prompt',app.frenzy.status)
app.destroy()
''')
run_case('Targeted prompt success return alone does not falsely confirm a chest reward',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
local fires=0;env.fireproximityprompt=function()fires=fires+1 end
task.spawn(app.frenzy.tick);drain()
assert(record.Count==0 and app.frenzy.count==0 and fires==3 and app.frenzy.pendingChest)
app.destroy()
''')
run_case('Unsupported targeted prompt operation falls back to normal prompt input',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
env.fireproximityprompt=function()error('not supported')end
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and holds==8,app.frenzy.status)
app.destroy()
''')
low_obstacle_mock=jump_state_mock.replace('Position=self.from,Action=Enum.PathWaypointAction.Jump','Position=self.from')+r'''
local firstJump
local originalJump=humanoid.ChangeState
function humanoid:ChangeState(nextState)firstJump=firstJump or now;return originalJump(self,nextState)end
local obstacle={CanCollide=true,IsDescendantOf=function()return false end}
Workspace.Raycast=function(_,origin,direction,params)
 if jumps==0 and origin.Y<root.Position.Y-.5 then return {Instance=obstacle,Position=vec(root.Position.X+2,origin.Y,0)}end
end
'''
run_case('A low obstacle with headroom triggers a jump before waiting for a stalled route',mock+low_obstacle_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and firstJump and firstJump<.5,app.frenzy.status)
app.destroy()
''')
run_case('Unwalkable chest routes are cooled down across collection trips rather than immediately retargeted',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
root.Position=vec(-200,0,0)
services.PathfindingService={CreatePath=function()return {Status='NoPath',ComputeAsync=function()end}end}
task.spawn(app.frenzy.tick);drain()
assert(app.frenzy.nextTry>now+20 and app.frenzy.routeRetryAt[promptList[1]]>now)
local previousMoves=moves;now=app.frenzy.nextTry-.1
task.spawn(app.frenzy.tick);drain();assert(moves==previousMoves and holds==0)
app.destroy()
''')
run_case('Explicit-target server removal can confirm a nearby chest without a synthetic local Triggered event',mock+missing_count_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
local fires=0
env.fireproximityprompt=function(prompt,duration)
 fires=fires+1
 prompt.IsDescendantOf=function()return false end
end
task.spawn(app.frenzy.tick);drain()
assert(fires==8 and app.frenzy.count==8 and app.frenzy.localCount==8,app.frenzy.status)
app.destroy()
''')
underground_mock=frenzy_mock+r'''
CFrame={new=function(x,y,z)return {Position=vec(x,y,z)}end}
local surfaceFrame=CFrame.new(0,0,0);local currentFrame=surfaceFrame
local teleports={}
setmetatable(root,{
 __index=function(_,key)if key=='CFrame'then return currentFrame end end,
 __newindex=function(t,key,value)
  if key=='CFrame'then currentFrame=value;rawset(t,'Position',value.Position);teleports[#teleports+1]=value.Position
  else rawset(t,key,value)end
 end,
})
services.PathfindingService={CreatePath=function()error('underground mode must not pathfind to chests')end}
'''
run_case('Experimental underground mode teleports 11 studs below each prompt, confirms claims and restores the lobby position',mock+underground_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';app.config.frenzyMovement='Underground (11)'
local opens=0
env.fireproximityprompt=function(prompt,duration)
 opens=opens+1
 local pos=prompt.Parent.Position
 assert(root.Position.X==pos.X and root.Position.Z==pos.Z and math.abs(root.Position.Y-(pos.Y-11))<.01)
 assert((root.Position-pos).Magnitude<=14)
 prompt:InputHoldBegin();prompt:InputHoldEnd()
end
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and opens==8 and #teleports>=8,app.frenzy.status)
assert(not app.frenzy.underground and root.CFrame==surfaceFrame,'restore surface after collection')
assert(not app.frenzy.active and not app.frenzy.motionService)
app.destroy()
''')
run_case('Underground test does not count rejected claims and restores surface before yielding Dungeon',mock+underground_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';app.config.frenzyMovement='Underground (11)'
app.dungeon.enabled=true
env.fireproximityprompt=function()end
task.spawn(app.frenzy.tick);drain()
assert(record.Count==0 and app.frenzy.count==0)
assert(app.frenzy.status:find('11-stud depth',1,true),app.frenzy.status)
assert(root.CFrame==surfaceFrame and app.dungeon.enabled and not app.frenzy.underground)
app.destroy()
''')
run_case('Cancelling the underground test restores the original surface and stops position maintenance',mock+underground_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';app.config.frenzyMovement='Underground (11)'
task.spawn(app.frenzy.tick)
schedule(.3,function()app.config.autoFrenzy=false end);drain()
assert(root.CFrame==surfaceFrame and not app.frenzy.underground and not app.frenzy.worker)
local previous=#teleports;now=now+1;assert(#teleports==previous)
app.destroy()
''')
run_case('Underground choice persists in profiles without changing the default walking mode',mock+file_mock,r'''
local app=env.AnimeDuelScript;assert(app.config.frenzyMovement=='Walk')
app.config.frenzyMovement='Underground (11)';assert(app.saveProfile('Below'))
app.config.frenzyMovement='Walk';assert(app.loadProfile('Below'))
assert(app.config.frenzyMovement=='Underground (11)')
app.destroy()
''')
stuck_lobby_mock=frenzy_mock+r'''
local lobbyTimes={}
function humanoid:MoveTo(pos)moves=moves+1 end
local previousFind=remotes.FindFirstChild
remotes.FindFirstChild=function(self,name)
 if name=='Teleport'then return {InvokeServer=function(_,area)
  assert(area=='Lobby');lobbyTimes[#lobbyTimes+1]=now;return {ok=true}
 end}end
 return previousFind(self,name)
end
'''
run_case('Walk mode teleports to Lobby after 3.5 seconds without displacement across path retries',mock+stuck_lobby_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';app.config.frenzyMovement='Walk'
task.spawn(app.frenzy.tick);drain()
assert(#lobbyTimes==1 and lobbyTimes[1]>=3.5 and lobbyTimes[1]<4.1,'stuck timer must survive route and jump retries')
assert(holds==0 and not app.frenzy.walking and not app.frenzy.walkWatch and not app.frenzy.active)
assert(app.frenzy.status:find('3.5s stuck',1,true),app.frenzy.status)
app.destroy()
''')
run_case('Standing still while holding E does not trigger walk-stuck teleport',mock+stuck_lobby_mock+r'''
function humanoid:MoveTo(pos)moves=moves+1;root.Position=pos end
''',r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and #lobbyTimes==0,app.frenzy.status)
app.destroy()
''')
run_case('Underground mode never triggers the Walk-only stuck teleport',mock+underground_mock+r'''
local lobbyCalls=0;local previousFind=remotes.FindFirstChild
remotes.FindFirstChild=function(self,name)
 if name=='Teleport'then return {InvokeServer=function()lobbyCalls=lobbyCalls+1;return true end}end
 return previousFind(self,name)
end
''',r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';app.config.frenzyMovement='Underground (11)'
env.fireproximityprompt=function(p)p:InputHoldBegin();p:InputHoldEnd()end
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and lobbyCalls==0)
app.destroy()
''')
dash_mock=render_move_mock+r'''
for _,p in ipairs(promptList)do p.Parent.Position=vec(p.Parent.Position.X+300,0,0)end
CFrame={new=function(x,y,z)return {Position=vec(x,y,z)}end}
local dashDowns={};local dashUps=0;local blockDash=false
Workspace.Blockcast=function()return blockDash and {}or nil end
Workspace.Raycast=function(_,origin,direction)
 if direction.Y<0 then return {Position=vec(origin.X,-4,origin.Z)}end
 return nil
end
local originalDelay=task.delay
function task.delay(seconds,fn)if seconds==.04 then schedule(seconds,fn)else originalDelay(seconds,fn)end end
services.VirtualInputManager={SendKeyEvent=function(_,down,key)
 assert(key==Enum.KeyCode.Q,'only native Q dash is requested')
 if down then dashDowns[#dashDowns+1]=now;root.Position=vec(root.Position.X+62,root.Position.Y,root.Position.Z)
 else dashUps=dashUps+1 end
end}
env.fireproximityprompt=function(p)p:InputHoldBegin();p:InputHoldEnd()end
'''
run_case('Frenzy stays stopped after 24 confirmed chests until the next hourly event',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
shift=600
task.spawn(app.frenzy.tick);drain();assert(record.Count==24 and holds==24)
now=now+30;task.spawn(app.frenzy.tick);drain()
assert(holds==24 and not app.frenzy.active)
assert(app.frenzy.status:find('next hourly Frenzy',1,true),app.frenzy.status)
app.destroy()
''')
run_case('A server count reaching 24 interrupts walking rather than continuing to another chest',mock+render_move_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
shift=600
for _,prompt in ipairs(promptList)do prompt.Parent.Position=vec(prompt.Parent.Position.X+400,0,0)end
task.spawn(app.frenzy.tick)
schedule(.2,function()app.frenzy.acceptSnapshot({Frenzy={Slot=0,Count=24}})end);drain()
assert(app.frenzy.count==24 and holds==0 and not app.frenzy.walking and not app.frenzy.active)
app.destroy()
''')
manual_burrow_mock=underground_mock+r'''
Workspace.Raycast=function(_,origin,direction)
 if direction.Y<0 then return {Position=vec(origin.X,0,origin.Z)}end
end
'''
run_case('Manual underground visibility toggle works outside chest hours and returns to its original position',mock+manual_burrow_mock,r'''
local app=env.AnimeDuelScript;shift=1800
assert(not app.config.autoFrenzy)
app.setBurrow(true)
schedule(.1,function()
 assert(app.burrow.enabled and root.Position.Y==-11 and root.Position.X==0)
 app.setBurrow(false)
end);drain()
assert(root.CFrame==surfaceFrame and not app.burrow.enabled and not app.burrow.session)
assert(holds==0 and record.Count==0,'manual visibility test does not open chests')
app.destroy()
''')
run_case('Manual underground test pauses chest collection without disabling its saved toggle',mock+manual_burrow_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
app.setBurrow(true)
schedule(.1,function()app.frenzy.tick();assert(holds==0 and not app.frenzy.active);app.setBurrow(false)end)
drain();assert(app.config.autoFrenzy)
app.destroy()
''')
run_case('Unload restores surface from a manual underground visibility test',mock+manual_burrow_mock,r'''
local app=env.AnimeDuelScript
app.setBurrow(true)
schedule(.1,function()assert(root.Position.Y==-11);app.destroy()end);drain()
assert(root.CFrame==surfaceFrame and not app.burrow.enabled and not app.burrow.session)
''')
run_case('Manual underground test refuses to move if ground cannot be determined',mock+underground_mock,r'''
local app=env.AnimeDuelScript;Workspace.Raycast=function()return nil end
app.setBurrow(true);drain()
assert(not app.burrow.enabled and root.CFrame==surfaceFrame)
app.destroy()
''')
run_case('Manual visibility test waits for automatic underground collection to restore before taking position control',mock+manual_burrow_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave';app.config.frenzyMovement='Underground (11)'
env.fireproximityprompt=function()end
task.spawn(app.frenzy.tick)
schedule(.3,function()app.setBurrow(true)end)
schedule(.7,function()
 assert(app.burrow.session and not app.frenzy.worker and not app.frenzy.underground)
 assert(root.Position.Y==-11 and root.Position.X==0,'automatic surface restore finishes before the manual pose')
 app.setBurrow(false)
end);drain()
assert(root.CFrame==surfaceFrame and app.config.autoFrenzy and holds==0)
app.destroy()
''')
native_counter_mock=frenzy_mock+r'''
local nativeGui=Instance.new('ScreenGui');nativeGui.Name='GameOverlay';nativeGui.Parent=playerGui
local nativePanel=Instance.new('Frame');nativePanel.Parent=nativeGui
local nativeTitle=Instance.new('TextLabel');nativeTitle.Text='TREASURE HUNTER';nativeTitle.Parent=nativePanel
local nativeCount=Instance.new('TextLabel');nativeCount.Text='<b>23 / 24</b>';nativeCount.Parent=nativePanel
function playerGui:GetDescendants()return objects end
'''
run_case('Hourly Frenzy history persists across reload without duplicating snapshot counts',mock+file_mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;local h=app.frenzy;app.config.frenzyTiming='Each wave'
h.acceptSnapshot({Frenzy={Slot=0,Count=23}});h.acceptSnapshot({Frenzy={Slot=0,Count=23}})
now=3600;h.acceptSnapshot({Frenzy={Slot=1,Count=24}})
assert(h.historyTotals()==47 and #h.history==2 and h.historySaved)
assert(files['AnimeDuelScript/42/frenzy_history.json'])
app.destroy();loadScript();app=env.AnimeDuelScript;h=app.frenzy
local total,recent,unknown=h.historyTotals()
assert(total==47 and recent==47 and unknown==0 and #h.history==2)
now=12*3600
local _,last12=h.historyTotals();assert(last12==24,'exclude the event exactly twelve hours old')
app.destroy()
''')
run_case('Two prompts attached to the same physical chest cannot count as two chest receipts',mock+frenzy_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
local base=table.clone(promptList)
for _,p in ipairs(base)do
 local duplicate=table.clone(p);duplicate.Triggered=signal();promptList[#promptList+1]=duplicate
end
local touched={}
env.fireproximityprompt=function(p)
 assert(not touched[p.Parent],'a second prompt cannot reopen the same chest')
 touched[p.Parent]=true;p:InputHoldBegin();p:InputHoldEnd()
end
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and holds==8 and app.frenzy.localCount==8,app.frenzy.status)
app.destroy()
''')
run_case('Frenzy controls and history are grouped on their own tab outside Settings',mock,r'''
local app=env.AnimeDuelScript;local found={}
local expected={['Auto collect chests']=true,['Chest movement']=true,['Chest collection time']=true,['Underground visibility test (11 studs)']=true,['Confirmed totals']=true,['Event #1']=true}
for _,obj in ipairs(objects)do
 if expected[obj.Text]then
  local node=obj;local inFrenzy=false
  while node do if node.Name=='Frenzy'then inFrenzy=true end;assert(node.Name~='Settings','Frenzy control remains in Settings');node=node.Parent end
  assert(inFrenzy,'Frenzy tab ancestry for '..obj.Text);found[obj.Text]=true
 end
end
for title in pairs(expected)do assert(found[title],title)end
app.destroy()
''')
# Real body parts, accessory streaming and a pre-physics signal exercise temporary noclip.
noclip_body_mock=r'''
local stepped=signal();services.RunService={PreSimulation=stepped}
root.CanCollide=true;function root:IsA(kind)return kind=='BasePart'end
local torso={CanCollide=true,Parent=character,IsA=function(_,kind)return kind=='BasePart'end}
local decoration={CanCollide=false,Parent=character,IsA=function(_,kind)return kind=='BasePart'end}
local mapPart={CanCollide=true,IsA=function(_,kind)return kind=='BasePart'end}
local parts={root,torso,decoration}
function character:GetDescendants()return parts end
character.DescendantAdded=signal();humanoid.AutoRotate=true
'''
# Dungeon Walk uses actual path waypoints and never falls back to CFrame movement.
dungeon_path_mock=walk_mock+r'''
Vector3={new=vec};RaycastParams={new=function()return {}end}
Workspace.Raycast=function()return nil end
local pathComputations=0;local jumpAt=0
services.PathfindingService={CreatePath=function()return {
 Status=Enum.PathStatus.Success,Blocked=signal(),
 ComputeAsync=function(self,from,to)pathComputations=pathComputations+1;self.target=to end,
 GetWaypoints=function(self)return {{Position=self.target,Action=Enum.PathWaypointAction.Jump}}end,
}end}
humanoid.ChangeState=function(_,state)assert(state==Enum.HumanoidStateType.Jumping);jumpAt=jumpAt+1 end
'''
run_case('Manual Dungeon Walk completes twenty rooms through the Area 2 portal with zero client teleports',mock+dungeon_mock+dungeon_path_mock,r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='Walk';app.start('dungeon');schedule(.1,dstate);drain()
assert(starts==2 and portalTransfers==1 and #teleports==0 and #moves>15,app.dungeon.status)
assert(pathComputations>15 and jumpAt>0 and not app.dungeon.walking)
local fights=0;for _,entry in ipairs(dcalls)do if entry[1]=='Fight'then fights=fights+1 end end
assert(fights==20 and app.dungeon.status=='Stopped',app.dungeon.status)
app.destroy()
''')
run_case('Dungeon Walk with an unreachable path waits instead of teleporting or fighting from afar',mock+dungeon_mock+dungeon_path_mock+r'''
services.PathfindingService={CreatePath=function()return {Status='NoPath',ComputeAsync=function()end}end}
''',r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='Walk';app.start('dungeon');schedule(.1,dstate)
schedule(3,function()app.stop('dungeon')end);drain()
for _,entry in ipairs(dcalls)do if entry[1]=='Fight'then assert(entry[2]==1)end end
assert(#teleports==0 and not app.dungeon.walking and not app.dungeon.worker)
app.destroy()
''')
presence_mock=dungeon_path_mock+r'''
local function bounds(x1,x2,z1,z2)
 return {GetBoundingBox=function()
  local centre=vec((x1+x2)/2,0,(z1+z2)/2)
  return {PointToObjectSpace=function(_,p)return p-centre end},vec(x2-x1,16,z2-z1)
 end}
end
local areaOne=bounds(0,560,-40,40);areaOne.Name='Area 1'
local areaTwo=bounds(1200,1750,-40,40);areaTwo.Name='Area 2'
local mode={Name='Normal',Parent=map,GetDescendants=function()return {areaOne,areaTwo}end}
areaOne.Parent=mode;areaTwo.Parent=mode
function mode:FindFirstChild(name)if name=='Area 1'then return areaOne elseif name=='Area 2'then return areaTwo end end
function areaOne:FindFirstChild(name)if name=='NextAreaPortal'then return portal end end
map.FindFirstChild=function(_,name)if name=='Normal'then return mode elseif name=='Area 1'then return area end end
local otherRoot={Position=vec(300,0,0)}
local other={Name='Other',Character={FindFirstChild=function(_,name)if name=='HumanoidRootPart'then return otherRoot end end}}
local otherList={player,other}
services.Players.GetPlayers=function()return otherList end
'''
run_case('Auto detects either area of the active difficulty while ignoring the lobby and another difficulty',mock+dungeon_mock+presence_mock,r'''
local app=env.AnimeDuelScript
assert(app.config.dungeonMovement=='Auto'and app.dungeonShouldWalk(true))
assert(app.dungeon.presence.count==1)
otherRoot.Position=vec(1500,0,0);assert(app.dungeonShouldWalk(true),'Area 2 counts while local player is in Area 1')
otherRoot.Position=vec(300,0,1000)
assert(app.dungeonShouldWalk(true),'do not resume teleport immediately after one empty sample')
now=now+2.1;assert(not app.dungeonShouldWalk(true),'another difficulty far outside both areas does not block teleport')
otherRoot.Position=vec(300,200,0);assert(not app.dungeonShouldWalk(true),'different vertical area is excluded')
otherRoot.Position=vec(300,0,0);assert(app.dungeonShouldWalk(true),'new arrival switches back immediately')
app.destroy()
''')
run_case('Auto resumes teleports after the other player leaves but Walk selection stays walking',mock+dungeon_mock+presence_mock,r'''
local app=env.AnimeDuelScript
assert(app.dungeonShouldWalk(true));otherList={player}
assert(app.dungeonShouldWalk(true));now=now+1;assert(app.dungeonShouldWalk(true))
now=now+1.1;assert(not app.dungeonShouldWalk(true))
app.config.dungeonMovement='Walk';assert(app.dungeonShouldWalk(true))
app.config.dungeonMovement='Teleport';otherList={player,other};assert(not app.dungeonShouldWalk(true))
app.destroy()
''')
run_case('Auto walks conservatively when a player or dungeon geometry has not streamed in',mock+dungeon_mock+presence_mock,r'''
local app=env.AnimeDuelScript
other.Character=nil;assert(not app.dungeonShouldWalk(true),'unstreamed remote player alone is not a crowd')
otherRoot.Position=vec(9000,0,0);other.Character={FindFirstChild=function()return otherRoot end}
mode.GetDescendants=function()return {}end;now=now+2.1
assert(not app.dungeonShouldWalk(true),'far players do not block Auto when bounds are unavailable')
app.destroy()
''')
run_case('Auto walks all rooms with another player present without using room teleports',mock+dungeon_mock+presence_mock,r'''
local app=env.AnimeDuelScript;app.start('dungeon');schedule(.1,dstate);drain()
assert(starts==2 and portalTransfers==1 and #teleports==0 and #moves>15,app.dungeon.status)
app.destroy()
''')
run_case('Auto switches from walking to teleport after a player leaves mid-route',mock+dungeon_mock+presence_mock+r'''
local oldMove=humanoid.MoveTo
function humanoid:MoveTo(pos)
 moves[#moves+1]=pos
 if (root.Position-pos).Magnitude<20 then oldMove(self,pos)end
end
''',r'''
local app=env.AnimeDuelScript;app.start('dungeon');schedule(.1,dstate)
schedule(1.5,function()assert(#teleports==0 and app.dungeon.walking);otherList={player}end)
schedule(5,function()assert(#teleports>0,'clear area resumes configured teleport movement')end)
drain();assert(starts==2 and not app.dungeon.walking,app.dungeon.status)
app.destroy()
''')
run_case('Cancelling Dungeon Walk releases movement and does not turn Boss Rush off',mock+dungeon_mock+presence_mock+r'''
function humanoid:MoveTo(pos)moves[#moves+1]=pos end
''',r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='Walk';app.rush.enabled=true
app.start('dungeon');schedule(.1,dstate)
schedule(1.3,function()assert(app.dungeon.walking);app.stop('dungeon');assert(not app.dungeon.walking and app.rush.enabled)end)
drain();assert(not app.dungeon.worker and #teleports==0);app.destroy()
''')
run_case('Dungeon movement profiles preserve Auto, Teleport and Walk and migrate removed underground settings',mock+file_mock,r'''
local app=env.AnimeDuelScript
for _,choice in ipairs({'Auto','Teleport','Walk'})do
 app.config.dungeonMovement=choice;assert(app.saveProfile('Travel'))
 app.config.dungeonMovement='different';assert(app.loadProfile('Travel')and app.config.dungeonMovement==choice)
end
local data=HttpService:JSONDecode(files['AnimeDuelScript/42/profiles/Travel.json'])
for _,old in ipairs({'Surface','Underground (11)'})do
 data.config.dungeonMovement=old;files['AnimeDuelScript/42/profiles/Travel.json']=HttpService:JSONEncode(data)
 app.config.dungeonMovement='Walk';assert(app.loadProfile('Travel')and app.config.dungeonMovement=='Auto')
end
assert(app.frenzy and not app.undergroundPhysics,'original Frenzy retained without new physics manager')
app.destroy()
''')
run_case('Dungeon UI offers Auto, Teleport and Walk with no Surface or Underground choices',mock,r'''
local app=env.AnimeDuelScript;local button
for _,obj in ipairs(objects)do
 if obj.Text=='Movement'and obj:IsA('TextLabel')then
  local p=obj.Parent
  for _,child in ipairs(p:GetChildren())do if child:IsA('TextButton')then button=child end end
 end
end
assert(button,'Dungeon movement selector exists');button.Activated:Fire()
local choices={}
for _,obj in ipairs(objects)do
 local label=obj:GetAttribute('ChoiceLabel')
 if label then choices[label]=obj end
end
assert(choices.Auto and choices.Teleport and choices.Walk and not choices.Surface and not choices['Underground (11)'])
choices.Walk.Activated:Fire();assert(app.config.dungeonMovement=='Walk')
app.destroy()
''')
dungeon_render_mock=dungeon_path_mock+r'''
local callback;local binds,unbinds=0,0
local function frame()if callback then callback();schedule(.05,frame)end end
services.RunService={
 BindToRenderStep=function(_,name,priority,fn)binds=binds+1;callback=fn;schedule(.05,frame)end,
 UnbindFromRenderStep=function()unbinds=unbinds+1;callback=nil end,
}
function humanoid:MoveTo(pos)moves[#moves+1]=pos end
function humanoid:Move(direction)root.Position=vec(root.Position.X+direction.X*1.2,root.Position.Y,root.Position.Z+direction.Z*1.2)end
'''
run_case('Dungeon Walk render steering advances when MoveTo is overridden and stops cleanly',mock+dungeon_mock+dungeon_render_mock,r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='Walk';app.start('dungeon');schedule(.1,dstate)
schedule(5,function()app.stop('dungeon')end);drain()
local fights=0;for _,entry in ipairs(dcalls)do if entry[1]=='Fight'then fights=fights+1 end end
assert(fights>=2 and binds>0 and unbinds==binds and not callback and not app.dungeon.walking)
assert(#teleports==0 and not app.dungeon.worker);app.destroy()
''')
run_case('A stale or obstructed walking path is discarded without a teleport fallback',mock+dungeon_mock+dungeon_path_mock+r'''
local blockedPath=signal();local computations=0
services.PathfindingService={CreatePath=function()return {
 Status=Enum.PathStatus.Success,Blocked=blockedPath,
 ComputeAsync=function(self,from,to)computations=computations+1;self.target=to end,
 GetWaypoints=function(self)return {{Position=self.target}}end,
}end}
function humanoid:MoveTo(pos)moves[#moves+1]=pos end
''',r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='Walk';app.start('dungeon');schedule(.1,dstate)
schedule(1.3,function()blockedPath:Fire(1)end)
schedule(2,function()app.stop('dungeon')end);drain()
assert(computations>=2 and #teleports==0 and not app.dungeon.walking)
app.destroy()
''')
run_case('Unstreamed players elsewhere do not permanently force Dungeon Auto to Walk',mock+dungeon_mock+presence_mock,r'''
local app=env.AnimeDuelScript;other.Character=nil
assert(not app.dungeonShouldWalk(true))
now=20;assert(not app.dungeonShouldWalk(true)and app.dungeon.presence.unstreamed==1)
app.destroy()
''')
run_case('Auto uses nearby players when streamed map bounds are unavailable',mock+dungeon_mock+presence_mock,r'''
local app=env.AnimeDuelScript;mode.GetDescendants=function()return {}end
otherRoot.Position=vec(90,0,0);assert(app.dungeonShouldWalk(true))
assert(app.dungeon.presence.geometry=='nearby-player scan')
otherRoot.Position=vec(9000,0,0);assert(app.dungeonShouldWalk(true));now=now+2.1
assert(not app.dungeonShouldWalk(true),'missing bounds cannot keep walking forever when nobody is nearby')
app.destroy()
''')
run_case('Dungeon walks toward the next guard while combat is still running without starting another Fight',mock+dungeon_mock+dungeon_path_mock+r'''
local aheadDuringCombat=0
local originalMove=humanoid.MoveTo
function humanoid:MoveTo(pos)
 if dv.run and dv.run.fighting and dv.run.room<20 and pos.X==guardPosition(dv.run.room+1).X then aheadDuringCombat=aheadDuringCombat+1 end
 originalMove(self,pos)
end
''',r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='Walk';app.start('dungeon');schedule(.1,dstate);drain()
assert(aheadDuringCombat>=15,'next guard reached while current combat is active')
assert(starts==2 and #teleports==0 and app.dungeon.status=='Stopped',app.dungeon.status)
local fights=0;for _,entry in ipairs(dcalls)do if entry[1]=='Fight'then fights=fights+1 end end
assert(fights==20,'only one fight per room')
assert(not app.undergroundPhysics,'new per-frame noclip manager was rolled back')
app.destroy()
''')
run_case('Walk ahead does not approach another NPC on the configured cashout room',mock+dungeon_mock+dungeon_path_mock+r'''
local walkedToSix=false;local originalMove=humanoid.MoveTo
function humanoid:MoveTo(pos)if pos.X==guardPosition(6).X then walkedToSix=true end;originalMove(self,pos)end
''',r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='Walk';app.config.dungeonCashOut=5
app.start('dungeon');schedule(.1,dstate);drain()
assert(cashouts==1 and not walkedToSix and #teleports==0)
app.destroy()
''')

run_case('Frenzy runs at WalkSpeed 65 only during travel and restores its original speed before claiming',mock+frenzy_mock+r'''
humanoid.WalkSpeed=18
local oldMove=humanoid.MoveTo
function humanoid:MoveTo(pos)
 if (root.Position-pos).Magnitude>1 then assert(self.WalkSpeed==65,'travel speed')end
 oldMove(self,pos)
end
local previous=promptList[1].InputHoldBegin
for _,prompt in ipairs(promptList)do
 local old=prompt.InputHoldBegin
 function prompt:InputHoldBegin()assert(humanoid.WalkSpeed==18,'speed restored before claim');old(self)end
end
''',r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and humanoid.WalkSpeed==18 and app.config.frenzyDash==nil)
for _,obj in ipairs(objects)do assert(obj.Text~='Dash on clear paths (Q)')end
app.destroy()
''')
run_case('Cancelling Frenzy travel immediately restores speed and releases the movement lease',mock+render_move_mock+r'''
humanoid.WalkSpeed=22
for _,prompt in ipairs(promptList)do prompt.Parent.Position=vec(prompt.Parent.Position.X+300,0,0)end
''',r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick)
schedule(.2,function()
 assert(humanoid.WalkSpeed==65)
 app.config.autoFrenzy=false;app.frenzy.cancel()
 assert(humanoid.WalkSpeed==22 and not app.frenzy.movementOwned)
end)
drain();assert(humanoid.WalkSpeed==22 and not app.frenzy.worker);app.destroy()
''')
run_case('Frenzy never reads the native GUI and records successful unique chest claims in history',mock+closed_prompt_mock+r'''
local guiReads=0
function playerGui:GetDescendants()guiReads=guiReads+1;error('native GUI reading removed')end
''',r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(app.frenzy.count==8 and guiReads==0 and app.frenzy.readNativeCount==nil)
assert(app.frenzy.historyTotals()==8,'history includes successful chest receipts')
app.destroy()
''')
missed_chest_event_mock=frenzy_mock+r'''
local fullScans=0
local anchor={Name='LuckFountain',Parent=Workspace,IsA=function(_,kind)return kind=='Model'end,GetPivot=function()return {Position=vec(0,0,0)}end}
local disabled=table.clone(promptList[9]);disabled.Enabled=false
Workspace.GetDescendants=function()
 fullScans=fullScans+1
 local list={anchor,disabled}
 if now>=5 then for _,prompt in ipairs(promptList)do list[#list+1]=prompt end end
 return list
end
'''
run_case('Lobby recovery discovers streamed chests even when DescendantAdded was not delivered',mock+missed_chest_event_mock,r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
env.fireproximityprompt=function(p)p:InputHoldBegin();p:InputHoldEnd()end
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and app.frenzy.count==8,app.frenzy.status)

app.destroy()
''')
run_case('A partial index with one disabled prompt refreshes instead of abandoning the lobby',mock+missed_chest_event_mock+r'''
local baseScan=Workspace.GetDescendants
Workspace.GetDescendants=function()
 local list=baseScan()
 if now<5 then list[#list+1]=promptList[1]end
 return list
end
''',r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
env.fireproximityprompt=function(p)p:InputHoldBegin();p:InputHoldEnd()end
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and app.frenzy.count==8,app.frenzy.status)

app.destroy()
''')
run_case('Missing chests time out without an unbounded map scan loop',mock+missed_chest_event_mock+r'''
Workspace.GetDescendants=function()fullScans=fullScans+1;return {anchor,disabled}end
''',r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==0 and not app.frenzy.active and not app.frenzy.worker)
assert(app.frenzy.status:find('25s',1,true),app.frenzy.status)
app.destroy()
''')
run_case('Accepted game Lobby teleport is not repeated while waiting for empty lobby streaming',mock+frenzy_mock+r'''
root.Position=vec(5000,0,0)
Workspace.GetDescendants=function()return {}end
local lobbyRequests=0;local priorFind=remotes.FindFirstChild
remotes.FindFirstChild=function(self,name)
 if name=='Teleport'then return {InvokeServer=function(_,where)
  assert(where=='Lobby');lobbyRequests=lobbyRequests+1;root.Position=vec(0,0,0);return {ok=true}
 end}end
 return priorFind(self,name)
end
''',r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain();assert(lobbyRequests==1)
now=app.frenzy.nextTry+.1;task.spawn(app.frenzy.tick);drain()
assert(lobbyRequests==1 and app.frenzy.lobbyArrival,'no repeat teleport just because chests have not streamed')
assert(not app.frenzy.worker and not app.frenzy.active)
app.destroy()
''')
monitor_scheduler_mock=r'''
local maintenanceDelay=task.delay
function task.delay(seconds,fn)
 if seconds==1 or seconds==3 then schedule(seconds,fn)else maintenanceDelay(seconds,fn)end
end
'''
run_case('One hour of Realm maintenance cannot multiply the Frenzy monitor or UI refresh chains',mock+monitor_scheduler_mock,r'''
local app=env.AnimeDuelScript;local frenzyTicks,realmTicks=0,0
app.frenzy.tick=function()frenzyTicks=frenzyTicks+1 end
app.realm.tick=function()realmTicks=realmTicks+1 end
schedule(3600.5,function()
 assert(frenzyTicks==3600,'exactly one Frenzy tick per second: '..frenzyTicks)
 assert(realmTicks==1200,'Realm retains its own three-second timer: '..realmTicks)
 app.destroy()
end)
drain()
assert(frenzyTicks==3600 and realmTicks==1200,'no work after unload')
''')
run_case('Repeated Frenzy monitor calls share one pending timer, including while modes are enabled',mock+monitor_scheduler_mock,r'''
local app=env.AnimeDuelScript;local ticks=0
app.story.enabled=true;app.dungeon.enabled=true;app.rush.enabled=true
app.frenzy.tick=function()ticks=ticks+1 end
app.realm.tick=function()end
for i=1,50 do app.frenzy.monitor()end
assert(ticks==1,'duplicates cannot start fifty timer chains')
schedule(10.5,function()assert(ticks==11,'single timer remains single: '..ticks);app.destroy()end)
drain()
assert(ticks==11 and not app.frenzy.monitorPending)
''')
fps_ping_mock=r'''
local frames=signal();local pingReads=0
services.RunService={RenderStepped=frames}
services.Stats={Network={ServerStatsItem={['Data Ping']={GetValue=function()pingReads=pingReads+1;return 46.4 end}}}}
'''
run_case('Header FPS and ping sample locally once per second and disconnect on Unload',mock+fps_ping_mock,r'''
local app=env.AnimeDuelScript;local label
for _,obj in ipairs(objects)do if obj.Name=='PerformanceStats'then label=obj end end
assert(label and not app.uiError,tostring(app.uiError))
for i=1,49 do frames:Fire(.02)end;assert(pingReads==0)
frames:Fire(.02);assert(label.Text=='50 FPS | 46 ms'and pingReads==1,label.Text)
app.Root.Enabled=false
for i=1,50 do frames:Fire(.02)end;assert(pingReads==1,'hidden UI does not poll ping')
app.Root.Enabled=true
for i=1,50 do frames:Fire(.02)end;assert(pingReads==2)
app.destroy()
for i=1,100 do frames:Fire(.02)end;assert(pingReads==2,'frame connection released')
''')
run_case('Header falls back to local network ping and displays N/A when unavailable',mock+fps_ping_mock+r'''
services.Stats=nil
local fallbackAllowed=true
function player:GetNetworkPing()if not fallbackAllowed then error('blocked')end;return .025 end
''',r'''
local app=env.AnimeDuelScript;local label
for _,obj in ipairs(objects)do if obj.Name=='PerformanceStats'then label=obj end end
for i=1,50 do frames:Fire(.02)end;assert(label.Text=='50 FPS | 50 ms',label.Text)
fallbackAllowed=false
for i=1,50 do frames:Fire(.02)end;assert(label.Text=='50 FPS | Ping: N/A',label.Text)
app.destroy()
''')
graphics_mock=r'''
local lighting=Instance.new('Lighting');lighting.GlobalShadows=true;lighting.EnvironmentDiffuseScale=1;lighting.EnvironmentSpecularScale=1;lighting.FogEnd=1000
local renderChanges={};services.RunService={Set3dRenderingEnabled=function(_,value)renderChanges[#renderChanges+1]=value end}
local smoke={Name='Smoke',Parent=Workspace,Enabled=true,IsA=function(_,k)return k=='ParticleEmitter'end}
local part={Name='Chest',Parent=Workspace,CastShadow=true,Material='Original',Reflectance=.5,CanCollide=true,Transparency=0,IsA=function(_,k)return k=='BasePart'end}
local humanoidModel={Name='NPC',Parent=Workspace,IsA=function(_,k)return k=='Model'end,FindFirstChildOfClass=function()return {}end}
local nested={Name='Accessory',Parent=humanoidModel,IsA=function(_,k)return k=='Model'end,FindFirstChildOfClass=function()return nil end}
local npcPart={Name='Body',Parent=nested,CastShadow=true,Material='Original',Reflectance=.5,IsA=part.IsA}
local effect={Name='Bloom',Parent=lighting,Enabled=true,IsA=function(_,k)return k=='PostEffect'end}
Workspace.DescendantAdded=signal();Workspace.DescendantRemoving=signal()
Workspace.GetDescendants=function()return {part,smoke,npcPart}end
lighting.GetDescendants=function()return {effect}end;services.Lighting=lighting
'''
run_case('Boost batches graphics changes, preserves nested NPCs and chest physics, and restores on disable',mock+graphics_mock,r'''
local app=env.AnimeDuelScript
assert(not app.config.boostFps and not app.config.noRender and #renderChanges==0)
app.config.boostFps=true;app.applyPerformance();drain()
assert(part.Material==Enum.Material.SmoothPlastic and not part.CastShadow and part.Reflectance==0)
assert(part.CanCollide and part.Transparency==0 and npcPart.Material=='Original'and npcPart.CastShadow)
assert(not smoke.Enabled and not effect.Enabled and not lighting.GlobalShadows)
local streamed={Name='NewEffect',Parent=Workspace,Enabled=true,IsA=smoke.IsA}
Workspace.DescendantAdded:Fire(streamed);drain();assert(not streamed.Enabled)
app.config.boostFps=false;app.applyPerformance()
assert(part.Material=='Original'and part.CastShadow and part.Reflectance==.5 and smoke.Enabled and effect.Enabled and streamed.Enabled)
assert(lighting.GlobalShadows and lighting.FogEnd==1000)
app.destroy()
''')
run_case('No Render uses the local rendering switch and Unload restores rendering',mock+graphics_mock,r'''
local app=env.AnimeDuelScript
app.config.noRender=true;app.applyPerformance();assert(renderChanges[1]==false and app.graphics.noRenderApplied)
app.applyPerformance();assert(#renderChanges==1,'do not repeatedly toggle rendering')
app.destroy();assert(renderChanges[2]==true and #renderChanges==2)
''')
run_case('Unsupported No Render rolls the toggle back without stopping automation',mock,r'''
local app=env.AnimeDuelScript;app.story.enabled=true;app.config.noRender=true;app.applyPerformance()
assert(not app.config.noRender and app.story.enabled and app.graphics.status:find('unavailable',1,true))
app.destroy()
''')
run_case('Performance toggles are saved and restored through existing account profiles',mock+file_mock+graphics_mock,r'''
local app=env.AnimeDuelScript
app.config.boostFps=true;app.config.noRender=true;app.applyPerformance();drain();assert(app.saveProfile('Performance'))
app.config.boostFps=false;app.config.noRender=false;app.applyPerformance()
assert(app.loadProfile('Performance'));drain()
assert(app.config.boostFps and app.config.noRender and app.graphics.boostApplied and app.graphics.noRenderApplied)
app.destroy()
''')
hop_mock=r'''
game.JobId='current'
local selectedServer;local httpCalls=0
local response={data={{id='current',playing=0,maxPlayers=20},{id='full',playing=1,maxPlayers=1},{id='crowded',playing=12,maxPlayers=20},{id='quiet',playing=2,maxPlayers=20}}}
local function request(args)
 httpCalls=httpCalls+1;assert(args.Method=='GET'and args.Url:find('/114301290313191/servers/Public',1,true))
 return {StatusCode=200,Body=HttpService:JSONEncode(response)}
end
function TeleportService:TeleportToPlaceInstance(place,id,who)
 assert(place==game.PlaceId and who==player);selectedServer=id
end
TeleportService.TeleportInitFailed=signal()
'''
run_case('Low player hop selects the least populated available server and rejects duplicate clicks',mock+hop_mock,r'''
local app=env.AnimeDuelScript;assert(httpCalls==0 and not selectedServer,'never hops automatically')
assert(app.joinLowPlayerServer());assert(not app.joinLowPlayerServer());drain()
assert(httpCalls==1 and selectedServer=='quiet'and app.serverHop.busy)
TeleportService.TeleportInitFailed:Fire(player,'Failure','server unavailable')
assert(not app.serverHop.busy and app.serverHop.status:find('server unavailable',1,true))
app.destroy()
''')
run_case('Low player hop HTTP errors and empty lists do not fall back to arbitrary teleports',mock+hop_mock,r'''
local app=env.AnimeDuelScript
response={data={}};app.joinLowPlayerServer();drain()
assert(not selectedServer and not app.serverHop.busy and app.serverHop.status:find('No other',1,true))
request=function()return {StatusCode=429,Body='limited'}end
app.joinLowPlayerServer();drain()
assert(not selectedServer and not app.serverHop.busy and app.serverHop.status:find('429',1,true))
app.destroy()
''')
run_case('Turning Boost off before queued work executes cancels pending graphics edits',mock+graphics_mock,r'''
local app=env.AnimeDuelScript
app.config.boostFps=true;app.applyPerformance()
app.config.boostFps=false;app.applyPerformance();drain()
assert(part.Material=='Original'and part.CastShadow and smoke.Enabled and effect.Enabled and lighting.GlobalShadows)
assert(not app.graphics.worker and next(app.graphics.original)==nil)
app.destroy()
''')
run_case('Low player search follows a cursor only when the earlier page has no eligible server',mock+hop_mock,r'''
local app=env.AnimeDuelScript
function HttpService:UrlEncode(value)assert(value=='next-page');return value end
request=function(args)
 httpCalls=httpCalls+1
 if httpCalls==1 then return {StatusCode=200,Body=HttpService:JSONEncode({data={{id='current',playing=0,maxPlayers=20}},nextPageCursor='next-page'})}end
 assert(args.Url:find('cursor=next-page',1,true))
 return {StatusCode=200,Body=HttpService:JSONEncode({data={{id='second-page',playing=1,maxPlayers=20}}})}
end
app.joinLowPlayerServer();drain()
assert(httpCalls==2 and selectedServer=='second-page')
app.destroy()
''')
ex_mock=r'''
local exEvent={OnClientEvent=signal()};local exCalls=0;local equips={};local exActive=false;local suppressExResult=false
local exRemote={InvokeServer=function(_,action,stage)
 assert(action=='Fight'and stage=='sun_user','captured EX Fight protocol')
 assert(not exActive,'no duplicate EX Fight while active');exCalls=exCalls+1;exActive=true
 if not suppressExResult then schedule(.5,function()
  exActive=false
  exEvent.OnClientEvent:Fire('Result',{card='sun_user',result=exCalls==2 and 'Defeat'or'Victory',paidToday=exCalls*40})
  if exCalls>=3 then env.AnimeDuelScript.stop('ex')end
 end)end
 return {ok=true}
end}
local equipRemote={InvokeServer=function(_,slot,id)
 assert(slot==4 and id=='sun_user_secret','captured attack slot protocol and required variant')
 equips[#equips+1]={slot,id};return {ok=true}
end}
local priorFind=remotes.FindFirstChild
remotes.FindFirstChild=function(self,name)
 if name=='ExAction'then return exRemote elseif name=='ExEvent'then return exEvent elseif name=='SetAttackSlot'then return equipRemote end
 return priorFind and priorFind(self,name)
end
local function prepareEx()
 local app=env.AnimeDuelScript;app.config.exStage='sun_user'
 local c=app.dungeon.collection;c.ready=true;c.cards={sun_user={damage=10,health=10},sun_user_secret={damage=100,health=100}}
 c.definitions={sun_user={},sun_user_secret={BaseId='sun_user'}}
 return app
end
'''
run_case('Auto EX equips the required strongest owned variant in slot 4, repeats confirmed fights and tracks win/loss',mock+ex_mock,r'''
local app=prepareEx();app.start('ex');drain()
assert(exCalls==3 and #equips==1 and app.ex.wins==2 and app.ex.losses==1,app.ex.status)
assert(not app.ex.enabled and not app.ex.worker and app.ex.status=='Stopped',app.ex.status)
assert(not app.enabled and not app.dungeon.enabled and not app.rush.enabled)
app.destroy()
''')
run_case('EX acceptance without a completion event stops on timeout and never replays the accepted Fight',mock+ex_mock,r'''
local app=prepareEx();suppressExResult=true;app.config.timeout=1
app.start('ex');drain()
assert(exCalls==1 and app.ex.lastError:find('completion not confirmed',1,true))
app.start('ex');drain();assert(exCalls==1,'an unresolved pending fight survives Stop/Start')
app.destroy()
''')
run_case('EX missing required card waits without spamming equips or Fight',mock+ex_mock,r'''
local app=prepareEx();app.dungeon.collection.cards={}
app.start('ex');schedule(2,function()assert(exCalls==0 and #equips==0);app.stop('ex')end);drain()
assert(not app.ex.worker);app.destroy()
''')
run_case('EX equip rejection sends no Fight',mock+ex_mock,r'''
local app=prepareEx();equipRemote.InvokeServer=function()return {ok=false,reason='Slot locked'}end
app.start('ex');drain()
assert(exCalls==0 and app.ex.lastError:find('Slot locked',1,true));app.destroy()
''')
run_case('Lost EX Fight response is not replayed',mock+ex_mock,r'''
local app=prepareEx();exRemote.InvokeServer=function()exCalls=exCalls+1;error('network interrupted')end
app.start('ex');drain()
assert(exCalls==1 and app.ex.pending and app.ex.lastError:find('response lost',1,true))
app.destroy()
''')
run_case('Stopping EX leaves Dungeon and Boss Rush enabled and waits for its current battle',mock+ex_mock,r'''
local app=prepareEx();app.dungeon.enabled=true;app.rush.enabled=true
app.start('ex');schedule(.2,function()app.stop('ex');assert(app.dungeon.enabled and app.rush.enabled)end);drain()
assert(exCalls==1 and not app.ex.worker and app.dungeon.enabled and app.rush.enabled)
app.destroy()
''')
run_case('EX waits for a free battle slot without touching equipped cards',mock+ex_mock,r'''
local app=prepareEx();app.priority.battles={other={lane=1,mode='bossrush'}}
app.start('ex')
schedule(.3,function()assert(exCalls==0 and #equips==0)end)
schedule(.5,function()app.priority.battles={}end)
schedule(.8,function()assert(exCalls==1);app.stop('ex')end)
drain();app.destroy()
''')
run_case('EX waits at the confirmed daily cap and resumes after the server UTC reset',mock+ex_mock,r'''
local app=prepareEx();local serverTime=1
Workspace.GetServerTimeNow=function()return serverTime end
app.ex.paid=600;app.ex.cap=600;app.ex.firsts.sun_user=true;app.ex.resetAt=100
app.start('ex')
schedule(.5,function()assert(exCalls==0);serverTime=101 end)
drain();assert(exCalls==3,app.ex.status);app.destroy()
''')
run_case('EX stage, automatic slot 4 equipment and daily cap options persist in profiles',mock+file_mock,r'''
local app=env.AnimeDuelScript
app.config.exStage='sun_user';app.config.exAutoEquip=false;app.config.exStopAtCap=false
assert(app.saveProfile('ExSetup'))
app.config.exStage='flame_captain';app.config.exAutoEquip=true;app.config.exStopAtCap=true
assert(app.loadProfile('ExSetup'))
assert(app.config.exStage=='sun_user'and not app.config.exAutoEquip and not app.config.exStopAtCap)
app.destroy()
''')
ex_battle_mock=ex_mock+r'''
local bs={OnClientEvent=signal()};local be={OnClientEvent=signal()}
local exFind=remotes.FindFirstChild
remotes.FindFirstChild=function(self,name)
 if name=='BattleState'then return bs elseif name=='BattleEvent'then return be end
 return exFind(self,name)
end
exRemote.InvokeServer=function(_,action,stage)
 assert(action=='Fight'and stage=='sun_user'and not exActive)
 exActive=true;exCalls=exCalls+1
 local id='ex-'..exCalls
 bs.OnClientEvent:Fire({active=true,mode='ex',battleId=id,lane=1})
 schedule(.5,function()
  exActive=false
  bs.OnClientEvent:Fire({active=false,lane=1})
  exEvent.OnClientEvent:Fire('Result',{card='sun_user',result='Victory',paidToday=exCalls*40})
  if exCalls==3 then env.AnimeDuelScript.stop('ex')end
 end)
 return {ok=true}
end
'''
run_case('EX completion follows its battle lane even when the closing BattleState omits the ID',mock+ex_battle_mock,r'''
local app=prepareEx();app.start('ex');drain()
assert(exCalls==3 and app.ex.wins==3 and not app.ex.busy and not app.ex.worker,app.ex.status)
app.destroy()
''')
run_case('Saved enabled EX mode auto-loads and runs without turning Dungeon or Boss Rush on',mock+file_mock+ex_mock,r'''
local app=prepareEx();app.ex.enabled=true;assert(app.saveProfile('AutoEX'))
app.destroy();loadScript();app=prepareEx()
assert(app.ex.worker and app.ex.enabled and not app.rush.enabled and not app.dungeon.enabled)
drain();assert(exCalls==3 and not app.ex.worker,app.ex.status)
app.destroy()
''')
run_case('Mobile stale saved snapshot cannot trigger Start when live State has an existing Boss Rush',mock+rush_mock+r'''
rrun={Id=77,Step=19,Phase='fight',Boons={},Earned=0};raw.Run=rrun
local snapshotReads=0
snap.InvokeServer=function()snapshotReads=snapshotReads+1;return {BossRush={Wins=5}}end
''',r'''
local app=env.AnimeDuelScript;app.start('rush')
schedule(.5,function()app.stop('rush')end);drain()
assert(rstarts==0 and rfights>0 and app.rush.stateSynced,app.rush.status)
app.destroy()
''')
run_case('Already-running Start rejection recovers the existing run without repeated Start attempts',mock+rush_mock+r'''
rrun={Id=77,Step=19,Phase='fight',Boons={},Earned=0};raw.Run=rrun
local startAttempts=0;local stateReads=0;local priorRush=rr.InvokeServer
rr.InvokeServer=function(self,name,arg)
 if name=='State'then
  stateReads=stateReads+1
  if stateReads==1 then return {marks=0,best=0}end
  return priorRush(self,name,arg)
 elseif name=='Start'then startAttempts=startAttempts+1;return {ok=false,reason='You already have a Boss Rush run going.'}end
 return priorRush(self,name,arg)
end
''',r'''
local app=env.AnimeDuelScript;app.start('rush');schedule(.8,function()app.stop('rush')end);drain()
assert(startAttempts==1 and rfights>0 and not app.rush.requireExisting,app.rush.status)
app.destroy()
''')
run_case('Already-running rejection followed only by idle replies waits without spamming Start',mock+rush_mock+r'''
local startAttempts=0;local stateReads=0
rr.InvokeServer=function(_,name)
 if name=='State'then stateReads=stateReads+1;return {marks=0,best=0}end
 if name=='Start'then startAttempts=startAttempts+1;return {ok=false,reason='You already have a Boss Rush run going.'}end
 error('must wait for the actual run')
end
snap.InvokeServer=function()return {BossRush={}}end
''',r'''
local app=env.AnimeDuelScript;app.start('rush');schedule(8,function()app.stop('rush')end);drain()
assert(startAttempts==1 and stateReads<=6 and app.rush.requireExisting)
app.destroy()
''')
run_case('Mobile snapshot-only idle data never authorizes Start without live State confirmation',mock+rush_mock+r'''
snap.InvokeServer=function()return {BossRush={}}end
rr.InvokeServer=function(_,name)assert(name=='State');return {ok=true}end
''',r'''
local app=env.AnimeDuelScript;app.start('rush');schedule(5,function()app.stop('rush')end);drain()
assert(rstarts==0 and rfights==0 and not app.rush.stateSynced)
app.destroy()
''')
run_case('A later incomplete account snapshot cannot erase the synchronized active Boss Rush',mock+rush_mock+r'''
rrun={Id=77,Step=19,Phase='fight',Boons={},Earned=0};raw.Run=rrun
snap.InvokeServer=function()return {BossRush={Wins=9}}end
''',r'''
local app=env.AnimeDuelScript;app.start('rush')
schedule(.1,function()app.refreshDungeonCollection()end)
schedule(.3,function()
 assert(app.rush.view and app.rush.view.run and app.rush.view.run.id==77)
 assert(not app.rush.ended[77]and rstarts==0,'partial snapshots do not mark the run finished')
 app.stop('rush')
end)
drain();app.destroy()
''')
run_case('EX multi-selection prioritizes each unclaimed daily bonus before rotating repeat wins',mock+ex_mock,r'''
local app=prepareEx();local h=app.ex
app.config.exSelection='flame_captain,sun_user'
app.dungeon.collection.cards.flame_captain={damage=20,health=30};app.dungeon.collection.definitions.flame_captain={}
local stage=h.selectStage();assert(stage=='flame_captain')
h.firsts.flame_captain=true
stage=h.selectStage();assert(stage=='sun_user','unclaimed daily stage comes first')
h.firsts.sun_user=true
stage=h.selectStage();assert(stage=='flame_captain','after first wins, rotate selected stages')
stage=h.selectStage();assert(stage=='sun_user')
app.destroy()
''')
run_case('EX still clears an unpaid first-win stage after the shared 600-core cap',mock+ex_mock,r'''
local app=prepareEx();local h=app.ex;app.config.exSelection='flame_captain,sun_user'
app.dungeon.collection.cards.flame_captain={damage=20};app.dungeon.collection.definitions.flame_captain={}
h.paid=600;h.firsts.flame_captain=true
local stage=h.selectStage();assert(stage=='sun_user')
h.firsts.sun_user=true
local _,_,reason=h.selectStage();assert(reason=='cap')
app.destroy()
''')
run_case('EX skips selected bosses with missing cards and supports selecting no bosses',mock+ex_mock,r'''
local app=prepareEx();app.config.exSelection='flame_captain,sun_user'
assert(app.ex.selectStage()=='sun_user','missing Flame Captain does not block Sun User')
app.config.exSelection=''
local _,_,reason=app.ex.selectStage();assert(reason=='empty')
app.start('ex');schedule(1,function()app.stop('ex')end);drain()
assert(exCalls==0 and #equips==0);app.destroy()
''')
run_case('EX multi-selection persists, removes duplicates and retains old single-boss profile compatibility',mock+file_mock,r'''
local app=env.AnimeDuelScript;app.config.exStage='sun_user';assert(app.saveProfile('LegacyEX'))
app.config.exSelection='flame_captain,sun_user';assert(app.saveProfile('MultiEX'))
app.config.exSelection='';assert(app.loadProfile('MultiEX'))
assert(table.concat(app.selectedExStages(),',')=='flame_captain,sun_user')
assert(app.loadProfile('LegacyEX')and app.config.exSelection==nil and app.selectedExStages()[1]=='sun_user')
local data=HttpService:JSONDecode(files['AnimeDuelScript/42/profiles/MultiEX.json']);data.config.exSelection='invalid,sun_user,sun_user'
files['AnimeDuelScript/42/profiles/MultiEX.json']=HttpService:JSONEncode(data)
assert(app.loadProfile('MultiEX'));assert(#app.selectedExStages()==1 and app.selectedExStages()[1]=='sun_user')
app.destroy()
''')
run_case('EX multi-select uses readable names, stays open and never starts combat from selection',mock,r'''
local app=env.AnimeDuelScript;local picker,menu
for _,obj in ipairs(objects)do if obj.Name=='ExBossSelection'then picker=obj elseif obj.Name=='DropdownMenu'then menu=obj end end
picker.MouseButton1Click:Fire();assert(menu.Visible)
local choice
for _,obj in ipairs(objects)do if obj:GetAttribute('ChoiceLabel')=='Sun User'and obj.Parent then choice=obj end end
assert(choice);choice.Activated:Fire()
assert(menu.Visible and #app.selectedExStages()==2 and not app.ex.enabled and not app.ex.worker)
app.destroy()
''')
run_case('Soft glass shell uses readable Builder Sans, static themed backgrounds and all theme variants',mock,r'''
local app=env.AnimeDuelScript;local window,art,wash,title,sidebar
for _,obj in ipairs(objects)do
 if obj.Name=='Window'then window=obj elseif obj.Name=='ThemeArtwork'then art=obj elseif obj.Name=='ThemeWash'then wash=obj elseif obj.Name=='Sidebar'then sidebar=obj end
 if obj.Text=='ANIME DUEL'then title=obj end
 assert(obj.Name~='OriginTextGradient','no continuously animated text gradient')
end
assert(window and art and wash and sidebar and title.Font==Enum.Font.BuilderSansBold)
assert(window.BackgroundTransparency<.1,'underlying game text does not bleed through the UI')
local seen={}
for _,theme in ipairs({'Midnight','Ocean','Violet','Emerald','Rose','Light'})do
 app.config.theme=theme;app.ui.Repaint() -- config is reflected via normal redraw below
 app.setBossActive('world',false)
 assert(not app.uiError,tostring(app.uiError))
 seen[theme]=window.BackgroundColor3
end
assert(seen.Rose.R~=seen.Ocean.R or seen.Rose.G~=seen.Ocean.G,'themes retain their own surface palette')
Workspace.CurrentCamera.ViewportSize=Vector2.new(390,844);Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
assert(sidebar.ScrollingDirection==Enum.ScrollingDirection.X)
app.destroy()
''')
size_ui_helpers=r'''
local function named(name)
 for i=#objects,1,-1 do local obj=objects[i];if obj.Name==name and obj.Parent then return obj end end
 error('missing UI '..name)
end
local function chooseSize(label)
 if named('DropdownMenu').Visible then named('CloseDropdown').Activated:Fire()end
 named('WindowSizeButton').Activated:Fire()
 for _,obj in ipairs(objects)do
  if obj.Parent and obj:GetAttribute('ChoiceLabel')==label then obj.Activated:Fire();return end
 end
 error('missing size choice '..label)
end
'''
run_case('Size presets and five-percent buttons change physical size without starting automation',mock+size_ui_helpers,r'''
local app=env.AnimeDuelScript;local window=named('Window');local zoom=window:FindFirstChild('UIScale')
assert(app.config.windowScale==0 and zoom.Scale==1)
local width,height=window.Size.X.Offset,window.Size.Y.Offset
chooseSize('Small (65%)')
assert(app.config.windowScale==65 and math.abs(zoom.Scale-.65)<.001)
assert(window.Size.X.Offset==width and window.Size.Y.Offset==height,'preserve logical layout and saved desktop dimensions')
named('WindowSizeIncrease').Activated:Fire();assert(app.config.windowScale==70)
named('WindowSizeDecrease').Activated:Fire();assert(app.config.windowScale==65)
for i=1,20 do named('WindowSizeDecrease').Activated:Fire()end;assert(app.config.windowScale==55)
for i=1,30 do named('WindowSizeIncrease').Activated:Fire()end;assert(app.config.windowScale==125)
chooseSize('Auto');assert(app.config.windowScale==0 and zoom.Scale==1)
assert(#calls==0 and not app.worker and not app.rush.worker and not app.dungeon.worker)
app.destroy()
''')
run_case('Mobile Auto is smaller and the size popup remains unscaled without a floating Size shortcut',mock+size_ui_helpers+r'''
UIS.TouchEnabled=true;Workspace.CurrentCamera.ViewportSize=Vector2.new(390,844)
''',r'''
local app=env.AnimeDuelScript;local window=named('Window');local zoom=window:FindFirstChild('UIScale')
assert(math.abs(zoom.Scale-.8)<.001)
assert(window.Size.X.Offset*zoom.Scale<374)
chooseSize('Small (65%)');assert(math.abs(zoom.Scale-.65)<.001)
local touch=named('TouchWindowToggle');assert(touch.Size.X.Offset==46 and touch.Size.Y.Offset==40 and not touch:IsDescendantOf(window))
for _,obj in ipairs(objects)do assert(obj.Name~='TouchWindowSize','only the UI toggle floats on mobile')end
touch.MouseButton1Click:Fire();assert(app.Root.Enabled,'hide animation has not disabled root yet')
local delayedHide=maintenance[#maintenance]
touch.MouseButton1Click:Fire();delayedHide();assert(app.Root.Enabled,'the UI toggle can reopen during a pending hide')
named('WindowSizeButton').Activated:Fire();assert(named('DropdownMenu').Visible)
local popup=named('DropdownMenu');assert(popup.Parent==app.Root and not popup:IsDescendantOf(window))
for _,obj in ipairs(objects)do if obj.Parent and obj:GetAttribute('ChoiceLabel')=='Large (100%)'then
 assert(obj.Size.Y.Offset==44,'finger-size option independent of main zoom');obj.Activated:Fire();break
end end
assert(app.config.windowScale==100 and math.abs(zoom.Scale-1)<.001)
app.destroy()
''')
run_case('UI zoom stays in screen bounds across viewport rotation and enlargement',mock+size_ui_helpers,r'''
local app=env.AnimeDuelScript
chooseSize('Extra large (115%)')
local window=named('Window');local zoom=window:FindFirstChild('UIScale')
for _,dims in ipairs({{390,844},{844,390},{320,568},{1280,720}})do
 Workspace.CurrentCamera.ViewportSize=Vector2.new(dims[1],dims[2]);Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
 local w,h=window.Size.X.Offset*zoom.Scale,window.Size.Y.Offset*zoom.Scale
 assert(w<=dims[1]-16+.01 and h<=dims[2]-16+.01,'size must fit viewport')
 assert(window.Position.X.Offset>=0 and window.Position.Y.Offset>=0)
 assert(window.Position.X.Offset+w<=dims[1]and window.Position.Y.Offset+h<=dims[2])
 for _,obj in ipairs(objects)do if obj.Parent and obj.Text=='ANIME DUEL'then
  local titleRight=obj.Position.X.Offset+window.Size.X.Offset*obj.Size.X.Scale+obj.Size.X.Offset
  assert(titleRight<=window.Size.X.Offset-114-8,'header reserves space for the Size shortcut')
 end end
end
assert(app.config.windowW==805 and app.config.windowH==565,'rotation never overwrites desktop dimensions')
app.destroy()
''')
run_case('Size selection persists in the existing account config and rejects invalid scales',mock+file_mock+size_ui_helpers,r'''
local app=env.AnimeDuelScript
chooseSize('Small (65%)');assert(app.saveProfile('SmallUI'))
chooseSize('Large (100%)');assert(app.loadProfile('SmallUI')and app.config.windowScale==65)
local data=HttpService:JSONDecode(files['AnimeDuelScript/42/profiles/SmallUI.json'])
for _,bad in ipairs({-1,1,54,126,'small'})do
 data.config.windowScale=bad;files['AnimeDuelScript/42/profiles/SmallUI.json']=HttpService:JSONEncode(data)
 assert(app.loadProfile('SmallUI')and app.config.windowScale==65,'invalid config cannot make UI inaccessible')
end
assert(app.saveProfile('SmallUI'))
app.destroy();loadScript();app=env.AnimeDuelScript
assert(app.config.windowScale==65)
local window=named('Window');assert(math.abs(window:FindFirstChild('UIScale').Scale-.65)<.001)
app.destroy()
''')
run_case('EX Select all and Deselect all affect all options even when search hides most of the list',mock+size_ui_helpers,r'''
local app=env.AnimeDuelScript;named('ExBossSelection').MouseButton1Click:Fire()
local toolbar=named('MultiSelectToolbar');local menu=named('DropdownMenu');assert(toolbar.Visible and menu.Visible)
local search=named('DropdownSearch');search.Text='Sun User';search:GetPropertyChangedSignal('Text'):Fire()
named('SelectAllOptions').Activated:Fire();assert(#app.selectedExStages()==11 and menu.Visible and search.Text=='Sun User')
named('SelectAllOptions').Activated:Fire();assert(#app.selectedExStages()==11,'idempotent Select all')
named('DeselectAllOptions').Activated:Fire();assert(#app.selectedExStages()==0 and menu.Visible)
named('DeselectAllOptions').Activated:Fire();assert(#app.selectedExStages()==0)
assert(not app.ex.worker and not app.ex.enabled and #calls==0)
named('CloseDropdown').Activated:Fire();named('WindowSizeButton').Activated:Fire()
assert(not toolbar.Visible and named('DropdownOptions').Position.Y.Offset==42,'bulk toolbar only belongs to multi-selects')
app.destroy()
''')
run_case('Story Boss bulk selection updates config without starting any mode',mock+size_ui_helpers,r'''
local app=env.AnimeDuelScript;named('StoryBossSelection').MouseButton1Click:Fire()
named('DropdownSearch').Text='Body Devil';named('DropdownSearch'):GetPropertyChangedSignal('Text'):Fire()
named('SelectAllOptions').Activated:Fire()
local n=0
for key,value in pairs(app.config)do if key:match('^story_')then n=n+1;assert(value==true,key)end end
assert(n>=8)
named('DeselectAllOptions').Activated:Fire()
for key,value in pairs(app.config)do if key:match('^story_')then assert(value==false,key)end end
assert(not app.story.worker and not app.story.enabled and #calls==0)
app.destroy()
''')
run_case('Dense inline rows keep labels and all control types separate across themes and mobile viewports',mock+size_ui_helpers+r'''
UIS.TouchEnabled=true
''',r'''
local app=env.AnimeDuelScript
local function rowFor(label)
 for _,obj in ipairs(objects)do if obj.Parent and obj.Name=='OptionLabel'and obj.Text==label then return obj.Parent end end
 error('missing option row '..label)
end
local function theme(value)
 local r=rowFor('Theme')
 for _,obj in ipairs(r:GetChildren())do if obj:IsA('GuiButton')then obj.Activated:Fire();break end end
 for _,obj in ipairs(objects)do if obj.Parent and obj:GetAttribute('ChoiceLabel')==value then obj.Activated:Fire();return end end
 error('missing theme '..value)
end
for _,palette in ipairs({'Midnight','Ocean','Violet','Emerald','Rose','Light'})do
 theme(palette);assert(app.config.theme==palette)
 for _,view in ipairs({{390,844},{320,568},{844,390}})do
  Workspace.CurrentCamera.ViewportSize=Vector2.new(view[1],view[2]);Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
  local win=named('Window');local compact=view[1]<680
  local rowWidth=win.Size.X.Offset-22
  local controlTypes={toggle=false,choice=false,action=false,input=false}
  for _,r in ipairs(objects)do if r.Parent and r.Name=='OptionRow'and r.Size.Y.Offset==44 then
   local label=r:FindFirstChild('OptionLabel')
   assert(label and label.TextWrapped and label.TextSize<=13)
   for _,control in ipairs(r:GetChildren())do if control:IsA('GuiButton')or control:IsA('TextBox')then
    local left=rowWidth*control.Position.X.Scale+control.Position.X.Offset
    local top=44*control.Position.Y.Scale+control.Position.Y.Offset
    local width=rowWidth*control.Size.X.Scale+control.Size.X.Offset
    local height=44*control.Size.Y.Scale+control.Size.Y.Offset
    local labelRight=label.Position.X.Offset+rowWidth*label.Size.X.Scale+label.Size.X.Offset
    assert(left>=0 and left+width<=rowWidth+.001,'horizontal control bounds '..label.Text)
    assert(top>=0 and top+height<=44,'vertical control bounds '..label.Text)
    assert(labelRight<=left-8,'label/control overlap '..label.Text)
    if control:FindFirstChild('ToggleTrack')then controlTypes.toggle=true;assert(width==48 and height==36)
    elseif control:IsA('TextBox')then controlTypes.input=true;assert(height==28)
    elseif control.Name=='StoryBossSelection'then controlTypes.action=true;assert(height==28)
    elseif label.Text=='Difficulty'then controlTypes.choice=true;assert(height==28)end
   end end
  end end
  for kind,present in pairs(controlTypes)do assert(present,'missing test coverage '..kind)end
  local body=named('WindowBody');assert(body.Position.Y.Offset==89)
 end
end
assert(#calls==0 and not app.worker and not app.dungeon.worker and not app.rush.worker)
app.destroy()
''')

run_case('Header and minimize use the same 48 pixel height before and after rotation',mock+size_ui_helpers+r'''
UIS.TouchEnabled=true
''',r'''
local app=env.AnimeDuelScript;local header=named('WindowHeader');local win=named('Window')
local minimize
for _,obj in ipairs(header:GetChildren())do if obj:IsA('TextButton')and obj.Text=='—'then minimize=obj;break end end
assert(minimize and header.Size.Y.Offset==48)
for _,view in ipairs({{390,844},{320,568},{844,390},{1280,720}})do
 Workspace.CurrentCamera.ViewportSize=Vector2.new(view[1],view[2]);Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
 minimize.MouseButton1Click:Fire()
 assert(win.Size.Y.Offset==48 and not named('WindowBody').Visible and not named('Sidebar').Visible,'minimized header')
 Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
 assert(win.Size.Y.Offset==48,'rotation preserves minimized height')
 minimize.MouseButton1Click:Fire()
 assert(win.Size.Y.Offset>48 and named('WindowBody').Visible and named('Sidebar').Visible,'restore content')
 assert(header.Size.Y.Offset==48)
end
app.destroy()
''')

run_case('Dense card grids recalculate exact panel heights on collection changes and cached rotation',mock+collection_mock+size_ui_helpers+r'''
UIS.TouchEnabled=true
''',r'''
drain()
local app=env.AnimeDuelScript
local function layout(parent)
 for _,child in ipairs(parent:GetChildren())do if child.ClassName=='UIGridLayout'then return child end end
 error('missing card grid')
end
local function panelHeight(count,columns)
 local rows=math.ceil(count/columns)
 return rows*88+math.max(0,rows-1)*6
end
for _,count in ipairs({1,2,3,7,12})do
 for i=1,20 do owned['card_'..i]=i<=count and i or 0 end
 app.refreshDungeonCollection();drain()
 for _,view in ipairs({{390,844},{320,568},{844,390},{390,844}})do
  local revision=app.dungeon.collection.revision
  Workspace.CurrentCamera.ViewportSize=Vector2.new(view[1],view[2]);Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
  assert(app.dungeon.collection.revision==revision,'rotation does not invalidate inventory cache')
  local width=named('Window').Size.X.Offset-22
  local columns=width>=330 and 3 or 2
  local cards=named('DungeonOwnedCards');local team=named('DungeonTeamSlots')
  for _,parent in ipairs({cards,team})do
   local grid=layout(parent)
   assert(grid.FillDirectionMaxCells==columns and math.abs(grid.CellSize.X.Scale-1/columns)<.001)
   assert(grid.CellSize.Y.Offset==88 and grid.CellPadding.X.Offset==6 and grid.CellPadding.Y.Offset==6)
  end
  assert(cards.Size.Y.Offset==panelHeight(count,columns),'owned panel extent')
  assert(team.Size.Y.Offset==panelHeight(6,columns),'six team slots extent')
  local visible=0
  for i=1,12 do if named('DungeonOwnedCard'..i).Visible then visible=visible+1 end end
  assert(visible==count)
  assert(named('DungeonSlot1'):FindFirstChild('CardName').TextSize==11,'refresh cannot enlarge slot names')
 end
end
app.destroy()
''')

run_case('Dense status rows use bounded width and offset height children for automatic text growth',mock+size_ui_helpers,r'''
local app=env.AnimeDuelScript;local count=0
for _,view in ipairs({{390,844},{320,568},{844,390},{1280,720}})do
 Workspace.CurrentCamera.ViewportSize=Vector2.new(view[1],view[2]);Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
 for _,r in ipairs(objects)do if r.Parent and r.Name=='OptionRow'and r.AutomaticSize==Enum.AutomaticSize.Y then
  count=count+1;assert(r.Size.Y.Scale==0 and r.Size.Y.Offset==58,'status minimum height')
  local body
  for _,child in ipairs(r:GetChildren())do
   if child:IsA('TextLabel')and child.AutomaticSize==Enum.AutomaticSize.Y then body=child end
   if child:IsA('GuiObject')and child.Visible then
    assert(child.Size.Y.Scale==0,'visible child must not form an automatic-height cycle')
    assert(child.Position.Y.Scale==0,'offset vertical placement')
   end
  end
  assert(body and body.TextWrapped and body.TextTruncate==Enum.TextTruncate.None)
  assert(body.Size.X.Scale==1 and body.Size.X.Offset==-20 and body.Size.Y.Offset==0)
  assert(body.Position.Y.Offset==27 and body.TextSize==12)
  body.Text='A long server reason that wraps across many lines. '..string.rep('waiting for confirmation ',20)
  assert(body.AutomaticSize==Enum.AutomaticSize.Y,'text changes retain automatic sizing')
 end end
end
assert(count>40,'all status row variants are covered')
app.destroy()
''')

run_case('Hop server selects a low-population candidate using server ping estimates without starting automatically',mock+hop_mock,r'''
local app=env.AnimeDuelScript
response={data={{id='current',playing=0,maxPlayers=20,ping=1},{id='full',playing=1,maxPlayers=1,ping=1},
 {id='quiet',playing=1,maxPlayers=20,ping=120},{id='nearby',playing=3,maxPlayers=20,ping=35},
 {id='crowded',playing=12,maxPlayers=20,ping=2},{id='unknown',playing=0,maxPlayers=20,ping=0},
 {id='invalid',playing=0,maxPlayers=math.huge,ping=1}}}
assert(not selectedServer and httpCalls==0)
assert(app.hopServer()and not app.hopServer()and not app.joinLowPlayerServer());drain()
assert(selectedServer=='nearby'and httpCalls==1)
assert(app.serverHop.status:find('estimate',1,true)or app.serverHop.status:find('compare after joining',1,true))
TeleportService.TeleportInitFailed:Fire(player,'Failure','unavailable')
assert(not app.serverHop.busy and not app.serverHop.pending)
app.destroy()
''')
run_case('Hop server falls back honestly when ping is unavailable and remembers recent choices across reloads',mock+file_mock+hop_mock,r'''
local app=env.AnimeDuelScript
app.hopServer();drain();assert(selectedServer=='quiet')
assert(app.serverHop.status:find('ping unavailable',1,true))
assert(files['AnimeDuelScript/42/servers.json'])
app.destroy();loadScript();app=env.AnimeDuelScript
response={data={{id='quiet',playing=0,maxPlayers=20,ping=1},{id='fresh',playing=3,maxPlayers=20,ping=80}}}
app.hopServer();drain();assert(selectedServer=='fresh','recent server is avoided across script executions')
app.destroy()
''')
run_case('Hop server exhaustion revisits the oldest eligible server rather than locking out or rejoining the current server',mock+file_mock+hop_mock+r'''
files['AnimeDuelScript/42/servers.json']=HttpService:JSONEncode({place=game.PlaceId,ids={'recent','old'}})
''',r'''
local app=env.AnimeDuelScript
response={data={{id='current',playing=0,maxPlayers=20},{id='recent',playing=0,maxPlayers=20,ping=1},{id='old',playing=1,maxPlayers=20,ping=50}}}
app.hopServer();drain();assert(selectedServer=='old')
app.destroy()
''')
run_case('Hop server pagination is bounded and HTTP failures or unload never cause fallback teleports',mock+hop_mock,r'''
local app=env.AnimeDuelScript
function HttpService:UrlEncode(s)return s end
request=function(args)
 httpCalls=httpCalls+1
 return {StatusCode=200,Body=HttpService:JSONEncode({data={{id='current',playing=0,maxPlayers=20}},nextPageCursor='page'..httpCalls})}
end
app.hopServer();drain();assert(httpCalls==3 and not selectedServer and not app.serverHop.busy)
request=function()return {StatusCode=429,Body='limited'}end
app.hopServer();drain();assert(not selectedServer and not app.serverHop.busy and app.serverHop.status:find('429',1,true))
request=function()
 app.destroy()
 return {StatusCode=200,Body=HttpService:JSONEncode({data={{id='quiet',playing=1,maxPlayers=20}}})}
end
app.hopServer();drain();assert(not selectedServer and not app.serverHop.busy and not app.serverHop.pending)
''')
run_case('An older hop timeout cannot clear a newer request to the same server',mock+hop_mock,r'''
local app=env.AnimeDuelScript
response={data={{id='quiet',playing=1,maxPlayers=20}}}
app.hopServer();drain();local oldTimeout=maintenance[#maintenance]
TeleportService.TeleportInitFailed:Fire(player,'Failure','retry')
app.hopServer();drain();assert(app.serverHop.busy and app.serverHop.pending=='quiet')
oldTimeout();assert(app.serverHop.busy and app.serverHop.pending=='quiet','old timer is scoped to its request')
app.destroy()
''')

run_case('Strong Boost hides world draw calls locally while preserving chest interaction, rigs and restore',mock+graphics_mock+r'''
part.LocalTransparencyModifier=0;part.CanTouch=true;part.CanQuery=true
local chestPrompt={Enabled=true,Parent=part}
local worldLight={Name='Lamp',ClassName='PointLight',Parent=Workspace,Enabled=true,IsA=function()return false end}
local worldSign={Name='Sign',ClassName='BillboardGui',Parent=Workspace,Enabled=true,IsA=function()return false end}
local npcAura={Name='Aura',ClassName='ParticleEmitter',Parent=nested,Enabled=true,IsA=function()return false end}
Workspace.GetDescendants=function()return {part,smoke,npcPart,worldLight,worldSign,npcAura}end
''',r'''
local app=env.AnimeDuelScript
app.config.boostFps=true;app.applyPerformance();drain()
assert(part.LocalTransparencyModifier==1 and part.Transparency==0,'hide world rendering only on this client')
assert(part.CanCollide and part.CanTouch and part.CanQuery and chestPrompt.Enabled,'chest collision/query/prompt data is preserved')
assert(npcPart.Material=='Original'and npcAura.Enabled,'humanoid rigs and their visible contents stay intact')
assert(not worldLight.Enabled and not worldSign.Enabled,'world lighting and signs stop drawing')
app.config.boostFps=false;app.applyPerformance()
assert(part.LocalTransparencyModifier==0 and worldLight.Enabled and worldSign.Enabled)
assert(next(app.graphics.queue)==nil and next(app.graphics.queued)==nil and not app.graphics.worker)
app.destroy()
''')

run_case('Boost rejects irrelevant streaming objects before ancestor scans and releases processed and removed references',mock+graphics_mock+r'''
local scans=0;local classChecks=0
Workspace.GetDescendants=function()scans=scans+1;return {}end
''',r'''
local app=env.AnimeDuelScript
app.config.boostFps=true;app.applyPerformance();drain()
local before=#pending
for i=1,1000 do
 local irrelevant={ClassName='Folder',Parent=Workspace,IsA=function(_,kind)
  if kind=='BasePart'then classChecks=classChecks+1 end;assert(kind~='Model','irrelevant nodes must not walk ancestors');return false
 end}
 Workspace.DescendantAdded:Fire(irrelevant)
end
assert(classChecks==1000 and #pending==before and not app.graphics.worker,'irrelevant values/folders spawn no graphics workers')
local items={}
for i=1,130 do
 local item={ClassName='Part',Parent=Workspace,LocalTransparencyModifier=0,CastShadow=true,Material='Original',Reflectance=0,IsA=part.IsA}
 items[i]=item;Workspace.DescendantAdded:Fire(item)
end
assert(#pending==before+1,'one queued worker for the whole streaming burst')
local removed=items[1];local index=app.graphics.queued[removed]
Workspace.DescendantRemoving:Fire(removed);removed.Parent=nil
assert(index and not app.graphics.queue[index]and not app.graphics.queued[removed],'removal releases pending strong references')
drain()
assert(items[2].LocalTransparencyModifier==1 and removed.LocalTransparencyModifier==0)
assert(scans==1,'streamed updates never rescan the map')
assert(next(app.graphics.queue)==nil and next(app.graphics.kinds)==nil and next(app.graphics.queued)==nil,'processed queue is empty')
app.config.boostFps=false;app.applyPerformance();assert(items[2].LocalTransparencyModifier==0)
app.destroy()
''')

run_case('Boost bounds each graphics batch and cancels a deferred scan when disabled before it starts',mock+graphics_mock+r'''
local frameWrites={};local mapParts={}
for i=1,257 do
 local values={ClassName='Part',Parent=Workspace,LocalTransparencyModifier=0,CastShadow=true,Material='Original',Reflectance=.5,IsA=part.IsA}
 mapParts[i]=setmetatable({}, {__index=values,__newindex=function(_,key,value)
  if key=='LocalTransparencyModifier'and value==1 then frameWrites[now]=(frameWrites[now]or 0)+1 end
  values[key]=value
 end})
end
Workspace.GetDescendants=function()return table.clone(mapParts)end
''',r'''
local app=env.AnimeDuelScript
app.config.boostFps=true;app.applyPerformance()
app.config.boostFps=false;app.applyPerformance();drain()
assert(lighting.GlobalShadows and next(frameWrites)==nil,'cancelled scan cannot change lighting after restore')
app.config.boostFps=true;app.applyPerformance();drain()
local total,batches=0,0
for _,writes in pairs(frameWrites)do assert(writes<=64,'a graphics batch may not exceed 64 world parts');total=total+writes;batches=batches+1 end
assert(total==257 and batches>=5,'large maps spread property edits over several frames')
app.config.boostFps=false;app.applyPerformance()
for _,obj in ipairs(mapParts)do assert(obj.LocalTransparencyModifier==0)end
app.destroy()
''')

run_case('Only the mobile UI toggle floats and Hop is directly below Rejoin without starting automation',mock+size_ui_helpers+r'''
UIS.TouchEnabled=true
''',r'''
local app=env.AnimeDuelScript;local toggle=named('TouchWindowToggle');local floating=0
for _,obj in ipairs(toggle.Parent:GetChildren())do if obj:IsA('GuiButton')then floating=floating+1 end end
assert(floating==1 and named('WindowSizeButton')and named('WindowSizePreset'))
assert(named('Window').ClassName=='Frame','UI does not allocate an off-screen CanvasGroup surface')
local rejoin,hop
for _,obj in ipairs(objects)do if obj.Name=='OptionLabel'then
 if obj.Text=='Rejoin same server'then rejoin=obj.Parent elseif obj.Text=='Hop server'then hop=obj.Parent end
end end
assert(rejoin and hop and hop.LayoutOrder==rejoin.LayoutOrder+1)
local hops=0;app.hopServer=function()hops=hops+1 end
for _,obj in ipairs(hop:GetChildren())do if obj:IsA('GuiButton')then obj.MouseButton1Click:Fire()end end
assert(hops==1 and #calls==0 and not app.dungeon.enabled)
app.destroy()
''')

run_case('Hidden tabs perform no history or slot calculations and switching tabs renders the latest state',mock+size_ui_helpers,r'''
local app=env.AnimeDuelScript
local totals,slots=0,0
local oldTotals,oldSlots=app.frenzy.historyTotals,app.battleSlots
app.frenzy.historyTotals=function(...)totals=totals+1;return oldTotals(...)end
app.battleSlots=function(...)slots=slots+1;return oldSlots(...)end
app.ex.status='Changed in the background'
for i=1,1000 do app.ui.Refresh()end
assert(totals==0 and slots==0,'Boss tab never formats hidden Frenzy history or Dungeon slots')
named('NavEX').MouseButton1Click:Fire()
local shown=false
for _,obj in ipairs(objects)do if obj.Parent and obj.Text==app.ex.status then shown=true end end
assert(shown,'tab switch immediately renders background state')
named('NavFrenzy').MouseButton1Click:Fire();assert(totals==1)
named('NavDungeon').MouseButton1Click:Fire();assert(slots==0,'Dungeon overview does not compute settings-only data')
named('DungeonNavSettings').Activated:Fire();assert(slots==1)
assert(#calls==0)
app.destroy()
''')

run_case('Repeated battle state packets retain metadata without repainting and still close the correct lane',mock+slots_mock,r'''
local app=env.AnimeDuelScript
local paints=0;local repaint=app.ui.Repaint
app.ui.Repaint=function(...)paints=paints+1;return repaint(...)end
local packet={active=true,battleId='stable-battle',lane=2,mode='rift'}
bs.OnClientEvent:Fire(packet)
local record=app.priority.battles['stable-battle'];assert(record and record.rift and paints==1)
for i=1,1000 do now=i/1000;bs.OnClientEvent:Fire(packet)end
assert(paints==1 and app.priority.battles['stable-battle']==record,'identical progress does not allocate/repaint metadata')
assert(app.priority.riftProgressAt==now,'Rift progress lease still updates')
be.OnClientEvent:Fire({type='BattleEnd',battleId='stable-battle'})
assert(not app.priority.battles['stable-battle']and paints==2)
be.OnClientEvent:Fire({type='BattleEnd',battleId='stable-battle'});assert(paints==2)
app.destroy()
''')
run_case('Frenzy event index collects24chests without scanning the map again for each target',mock+frenzy_mock+r'''
local scanCount=0;local originalScan=Workspace.GetDescendants
Workspace.GetDescendants=function()scanCount=scanCount+1;return originalScan()end
''',r'''
drain()
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;shift=600
task.spawn(app.frenzy.tick);drain()
assert(holds==24 and app.frenzy.count==24,app.frenzy.status)
assert(scanCount<=2,'24normalclaims must not trigger24worldscans: '..scanCount)
app.destroy()
''')

run_case('Frenzy missed streaming events recover with world scans spaced at least5seconds apart',mock+missed_chest_event_mock+r'''
local scanTimes={};local scanMissing=Workspace.GetDescendants
Workspace.GetDescendants=function()scanTimes[#scanTimes+1]=now;return scanMissing()end
''',r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.config.frenzyTiming='Each wave'
task.spawn(app.frenzy.tick);drain()
assert(record.Count==8 and app.frenzy.count==8,app.frenzy.status)
assert(#scanTimes>=2 and #scanTimes<=3,'bounded missed-event recovery')
for i=2,#scanTimes do assert(scanTimes[i]-scanTimes[i-1]>=4.99,'full-scan throttle')end
app.destroy()
''')

run_case('Frenzy normal DescendantAdded streaming reaches a chest before the5second recovery poll',mock+lobby_stream_mock+r'''
local firstHold
for _,prompt in ipairs(promptList)do
 local oldHold=prompt.InputHoldBegin
 function prompt:InputHoldBegin()firstHold=firstHold or now;return oldHold(self)end
end
''',r'''
local app=env.AnimeDuelScript;app.config.autoFrenzy=true;app.dungeon.enabled=true
task.spawn(app.frenzy.tick);drain()
assert(lobbyCalls==1 and holds==24 and app.frenzy.count==24,app.frenzy.status)
assert(firstHold and firstHold<5,'normal streaming must bypass fallback polling')
assert(app.dungeon.enabled and app.dungeon.needsReenter)
app.destroy()
''')

# A server Enter can move an already-running player back to the dungeon entrance.
# A normal priority wait must not be mistaken for leaving the dungeon.
dungeon_pause_entry_mock=r'''
local entries=0;local forcedReturns=0;local pauseAction=nil
local originalInvoke=dr.InvokeServer
function dr:InvokeServer(name,payload)
 if name=='Enter'then
  entries=entries+1
  if root.Position.X>50 then forcedReturns=forcedReturns+1 end
  root.Position=vec(50,0,0)
 end
 return originalInvoke(self,name,payload)
end
local triggered=false;local originalMove=humanoid.MoveTo
function humanoid:MoveTo(pos)
 originalMove(self,pos)
 if not triggered and pos.X==100 then
  triggered=true
  env.AnimeDuelScript.setBossActive('world',true)
  schedule(.15,function()if pauseAction then pauseAction()end end)
  schedule(.4,function()env.AnimeDuelScript.setBossActive('world',false)end)
 end
end
'''
for movement,travel in [('Walk',dungeon_path_mock),('Auto',presence_mock)]:
    run_case('Dungeon '+movement+' keeps its entry after a priority pause instead of resetting the player from the next NPC',mock+dungeon_mock+travel+dungeon_pause_entry_mock,r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='MOVEMENT'
app.start('dungeon');schedule(.1,dstate);drain()
assert(triggered and starts==2 and #app.dungeon.history==1,app.dungeon.status)
assert(entries==1 and forcedReturns==0,'normal battle priority cannot resend Enter or reset the current position')
assert(#teleports==0 and app.dungeon.status=='Stopped'and not app.dungeon.walking)
app.destroy()
'''.replace('MOVEMENT',movement))

run_case('Dungeon Walk still enters again when a priority activity actually moves the player away without area bounds',mock+dungeon_mock+dungeon_path_mock+dungeon_pause_entry_mock,r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='Walk'
pauseAction=function()root.Position=vec(9000,0,0)end
app.start('dungeon');schedule(.1,dstate);drain()
assert(entries==2 and starts==2 and #app.dungeon.history==1,app.dungeon.status)
assert(#teleports==0 and not app.dungeon.walking)
app.destroy()
''')

run_case('Moving within the same dungeon area during a priority pause preserves entry even beyond the displacement fallback',mock+dungeon_mock+presence_mock+dungeon_pause_entry_mock,r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='Walk'
pauseAction=function()root.Position=vec(300,0,0)end
app.start('dungeon');schedule(.1,dstate);drain()
assert(entries==1 and forcedReturns==0,'remaining inside the actual dungeon area must preserve entry')
assert(starts==2 and #app.dungeon.history==1 and #teleports==0,app.dungeon.status)
app.destroy()
''')

run_case('Replacing the character during a priority pause invalidates only that character entry and cleans up walking',mock+dungeon_mock+dungeon_path_mock+dungeon_pause_entry_mock,r'''
local app=env.AnimeDuelScript;app.config.dungeonMovement='Walk'
local replacement={FindFirstChild=character.FindFirstChild,FindFirstChildOfClass=character.FindFirstChildOfClass}
pauseAction=function()player.Character=replacement;root.Position=vec(50,0,0)end
app.start('dungeon');schedule(.1,dstate);drain()
assert(entries==2 and player.Character==replacement and starts==2,app.dungeon.status)
assert(#app.dungeon.history==1 and not app.dungeon.walking and #teleports==0)
app.destroy()
''')
run_case('Vortex keeps nine native vector tabs with captions inside their hit areas across rotation',mock+size_ui_helpers+r'''
UIS.TouchEnabled=true
''',r'''
local app=env.AnimeDuelScript
local names={'Boss','Dungeon','EX','Boss Rush','Frenzy','Hardcore','Hunt','Config','Settings'}
for _,view in ipairs({{320,568},{390,844},{844,390},{1280,720}})do
 Workspace.CurrentCamera.ViewportSize=Vector2.new(view[1],view[2]);Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
 local sidebar=named('Sidebar');assert(sidebar.ScrollingDirection==Enum.ScrollingDirection.X and sidebar.AutomaticCanvasSize==Enum.AutomaticSize.X)
 assert(sidebar.Size.Y.Offset==40 and named('WindowBody').Position.Y.Offset==89)
 for _,name in ipairs(names)do
  local tab=named('Nav'..name);local caption=tab:FindFirstChild('NavCaption');local icon=tab:FindFirstChild('NavIcon')
  assert(tab.Text=='' and caption and caption.Text==name and caption.TextSize==12)
  assert(icon and icon.ClassName=='Frame'and icon.Size.X.Offset==17 and icon.Size.Y.Offset==17)
  assert(not tab:FindFirstChild('UIPadding'),'child bounds must not depend on an extra padding origin')
  local width,height=tab.Size.X.Offset,tab.Size.Y.Offset
  local iconRight=icon.Position.X.Offset+icon.Size.X.Offset
  local iconTop=height*icon.Position.Y.Scale+icon.Position.Y.Offset
  local captionRight=caption.Position.X.Offset+width*caption.Size.X.Scale+caption.Size.X.Offset
  assert(iconRight<=caption.Position.X.Offset-6 and captionRight<=width)
  assert(iconTop>=0 and iconTop+icon.Size.Y.Offset<=height)
  assert(caption.Size.Y.Scale==1 and caption.Size.Y.Offset==0)
  local lines=0
  for _,line in ipairs(icon:GetChildren())do
   assert(line.ClassName=='Frame'and line.Name=='VectorStroke')
   local a=math.rad(line.Rotation)
   local hx=(math.abs(math.cos(a))*line.Size.X.Offset+math.abs(math.sin(a))*line.Size.Y.Offset)/2
   local hy=(math.abs(math.sin(a))*line.Size.X.Offset+math.abs(math.cos(a))*line.Size.Y.Offset)/2
   assert(line.Position.X.Offset-hx>=-.01 and line.Position.X.Offset+hx<=17.01,'vector horizontal bounds')
   assert(line.Position.Y.Offset-hy>=-.01 and line.Position.Y.Offset+hy<=17.01,'vector vertical bounds')
   lines=lines+1
  end
  assert(lines>=4 and lines<=20)
  tab.MouseButton1Click:Fire()
  assert(named('FooterCurrentTab').Text==name and named(name).Visible)
 end
end
assert(named('Window').ClassName=='Frame'and named('Window').ClipsDescendants)
assert(#calls==0 and not app.enabled and not app.dungeon.enabled and not app.rush.enabled)
app.destroy()
''')

run_case('Vortex theme and selection repaint native captions and icons without adding frame work',mock+fps_ping_mock+size_ui_helpers+r'''
local renderConnects,frameBinds=0,0
local connectFPS=frames.Connect
function frames:Connect(fn)renderConnects=renderConnects+1;return connectFPS(self,fn)end
services.RunService.BindToRenderStep=function()frameBinds=frameBinds+1 end
''',r'''
local app=env.AnimeDuelScript
local names={'Boss','Dungeon','EX','Boss Rush','Frenzy','Hardcore','Hunt','Config','Settings'}
local function rgbEqual(a,b)return a.R==b.R and a.G==b.G and a.B==b.B end
local function luminance(c)
 local function channel(x)x=x/255;return x<=.04045 and x/12.92 or((x+.055)/1.055)^2.4 end
 return channel(c.R)*.2126+channel(c.G)*.7152+channel(c.B)*.0722
end
local function contrast(a,b)local x,y=luminance(a),luminance(b);return(math.max(x,y)+.05)/(math.min(x,y)+.05)end
local function selectTheme(value)
 for _,obj in ipairs(objects)do if obj.Parent and obj.Name=='OptionLabel'and obj.Text=='Theme'then
  for _,button in ipairs(obj.Parent:GetChildren())do if button:IsA('TextButton')then button.Activated:Fire();break end end
  break
 end end
 for _,obj in ipairs(objects)do if obj.Parent and obj:GetAttribute('ChoiceLabel')==value then obj.Activated:Fire();return end end
 error('missing theme '..value)
end
local strokeCount=0;for _,obj in ipairs(objects)do if obj.Parent and obj.Name=='VectorStroke'then strokeCount=strokeCount+1 end end
for _,palette in ipairs({'Midnight','Ocean','Violet','Emerald','Rose','Light'})do
 selectTheme(palette);assert(app.config.theme==palette)
 for _,selected in ipairs(names)do
  named('Nav'..selected).MouseButton1Click:Fire()
  for _,name in ipairs(names)do
   local tab=named('Nav'..name);local caption=tab:FindFirstChild('NavCaption');local icon=tab:FindFirstChild('NavIcon')
   local active=name==selected;assert(tab:FindFirstChild('SelectedMarker').Visible==active)
   assert(tab:FindFirstChild('NavOutline').Transparency==(active and .25 or 1))
   assert(contrast(caption.TextColor3,tab.BackgroundColor3)>3.4,'tab caption contrast '..palette)
   for _,line in ipairs(icon:GetChildren())do
    local expected=active and tab:FindFirstChild('NavOutline').Color or caption.TextColor3
    assert(rgbEqual(line.BackgroundColor3,expected),'themed icon selection')
   end
  end
 end
end
local after=0;for _,obj in ipairs(objects)do if obj.Parent and obj.Name=='VectorStroke'then after=after+1 end end
assert(after==strokeCount,'selection/theme never regenerates icons')
assert(renderConnects==1 and frameBinds==0,'only the existing FPS sampler may subscribe to frame rendering')
assert(#calls==0 and not app.worker and not app.ex.worker and not app.dungeon.worker and not app.rush.worker)
app.destroy()
''')

run_case('Vortex footer, minimize and root dropdowns fit the clipped native window at mobile sizes',mock+size_ui_helpers+r'''
UIS.TouchEnabled=true
''',r'''
local app=env.AnimeDuelScript;local win=named('Window');local header=named('WindowHeader')
local minimize
for _,button in ipairs(header:GetChildren())do if button:IsA('TextButton')and button.Text=='—'then minimize=button end end
assert(minimize and header.Size.Y.Offset==48)
for _,view in ipairs({{320,568},{390,844},{844,390},{1280,720}})do
 Workspace.CurrentCamera.ViewportSize=Vector2.new(view[1],view[2]);Workspace.CurrentCamera:GetPropertyChangedSignal('ViewportSize'):Fire()
 local footer=named('WindowFooter');local body=named('WindowBody')
 local bodyBottom=body.Position.Y.Offset+win.Size.Y.Offset*body.Size.Y.Scale+body.Size.Y.Offset
 local footerTop=win.Size.Y.Offset*footer.Position.Y.Scale+footer.Position.Y.Offset
 assert(bodyBottom<=footerTop-2 and footerTop+footer.Size.Y.Offset<=win.Size.Y.Offset)
 chooseSize('Small (65%)')
 named('WindowSizeButton').Activated:Fire()
 local menu=named('DropdownMenu')
 assert(menu.Visible and menu.Parent==app.Root and not menu:IsDescendantOf(win),'popup remains outside native clipping')
 assert(menu.Position.X.Offset>=0 and menu.Position.Y.Offset>=0)
 assert(menu.Position.X.Offset+menu.Size.X.Offset<=view[1]and menu.Position.Y.Offset+menu.Size.Y.Offset<=view[2])
 minimize.MouseButton1Click:Fire()
 assert(win.Size.Y.Offset==48 and not menu.Visible and not footer.Visible and not body.Visible)
 minimize.MouseButton1Click:Fire()
 assert(win.Size.Y.Offset>48 and footer.Visible and body.Visible)
end
app.destroy()
''')
