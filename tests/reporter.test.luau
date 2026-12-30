local count = 0
local function check(ok, message) assert(ok,message); count+=1; print('PASS',message) end
local env = {Get6V3Run={},Kurinian={RaceList={'Human','Rabbit','Human','Ghoul','Draco'}}}
local function getgenv() return env end
local function node(kind,name,parent,initial)
 local n={Name=name,Value=initial,Children={}}
 if parent then parent.Children[name]=n end
 function n:FindFirstChild(key) return self.Children[key] end
 function n:FindFirstChildOfClass(key) for _,v in pairs(self.Children) do if v.Kind==key then return v end end end
 n.Kind=kind
 function n:IsA(class) return class==kind or class=='ValueBase' and (kind=='StringValue' or kind=='BoolValue' or kind=='NumberValue') end
 return n
end
local player=node('Player','LocalPlayer'); player.UserId=777; player.Name='Vape_Test'; player.DisplayName='Vape Test'
function player:GetNetworkPing() return .042 end
local data=node('Folder','Data',player)
local raceValue=node('StringValue','Race',data,'Human')
node('BoolValue','Evolved',raceValue,false)
node('NumberValue','Beli',data,100000)
node('NumberValue','Fragments',data,500)
node('NumberValue','Level',data,1000)
node('StringValue','DevilFruit',data,'Buddha-Buddha')
local stats=node('Folder','Stats',data)
local melee=node('Folder','Melee',stats);node('NumberValue','Level',melee,1000)
player.Character=node('Model','Vape_Test')
local hum=node('Humanoid','Humanoid',player.Character); hum.Health=100;hum.MaxHealth=200
local game={PlaceId=4442272183,JobId='test-job'}
local payload,requests,wire={},0,nil
local httpService={GenerateGUID=function() return 'test-run' end,JSONEncode=function(_,p) payload=p;return 'serialized' end,JSONDecode=function(_,body) return body end}
function game:GetService(name) return name=='Players' and {LocalPlayer=player} or httpService end
local loops={}
local task={spawn=function(fn) table.insert(loops,fn) end}
local aliases={Rabbit='Mink',Human='Human',Ghoul='Ghoul',Draco='Draco'}
env.Get6V3Progress={Normalize=function(name) return aliases[name] end,Owned={Ghoul=true},Levels={Human=3},
 Locked='Human',Phase='Upgrade V2',Status='Picking flowers',TargetBeli=500000,TargetFragments=0,
 HasFlower=function(index) return index==1 end}

__REPORTER__

local notifications=0
local pending=false
local retry=false
local telemetryBody={ok=true}
env.request=function(options)
 requests+=1;wire=options
 if options.Url:match('/api/webhook$') then
  notifications+=1
  check(payload.race=='Human' and payload.userId==777,'Completion request contains only the expected race and account ID')
  return {StatusCode=200,Body={ok=true,status=retry and 'pending' or 'sent',retryAfter=60}}
 end
 return {StatusCode=200,Body=telemetryBody}
end
local reporter=env.__VapeHubReporter
check(not reporter.PostOnce() and requests==0,'Unconfigured reporter sends nothing')
env.Kurinian.Web={Enabled=true,Url='https://vape-hub-kaitunrace.vercel.app/',Key='vh_test',NotifyV3=true}
check(reporter.PostOnce() and requests==1,'Telemetry uses configured HTTPS endpoint')
check(notifications==0,'Previously verified baseline race does not generate a new completion')
check(payload.races.Human.verified==false and payload.races.Human.level==nil,'Unconfirmed V3 is never treated as complete')
env.Get6V3Progress.Owned.Human=true
check(reporter.NotifyRace('Human') and notifications==1,'New confirmed V3 sends through the relay')
check(reporter.Pending.Human==nil,'Successful notification leaves the queue')
check(reporter.PostOnce() and notifications==1,'Periodic snapshots do not send duplicate success events')
retry=true
reporter.NotifyRace('Human')
check(reporter.Pending.Human~=nil and reporter.Pending.Human.NextAt>os.time(),'Pending delivery honors server retry time')
local previous=notifications
reporter.PostOnce()
check(notifications==previous,'Retry queue does not spam during rate limit cooldown')
retry=false
reporter.Pending.Human.NextAt=0
reporter.PostOnce()
check(reporter.Pending.Human==nil,'Pending notification can recover')
env.Kurinian.Web.NotifyV3=false
previous=notifications
reporter.NotifyRace('Human')
check(notifications==previous,'NotifyV3 false prevents completion posts')
env.Kurinian.Web.NotifyV3=true
telemetryBody.pendingRaces={'Human'}
reporter.PostOnce()
check(notifications==previous+1,'Database pending queue resumes notifications after a server hop')
telemetryBody.pendingRaces=nil
local oldRequests=requests
env.Get6V3Run={}
check(not reporter.PostOnce() and requests==oldRequests,'Old run cannot write after replacement')
print('Lua reporter checks:',count)
