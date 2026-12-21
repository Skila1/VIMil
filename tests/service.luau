local S=require("../scripts/lib/vimil_service")
local T=require("../scripts/lib/vimil_training")
local r=S.load(nil)
local base={x=0,y=0,z=1,h=0}
assert(S.rank(r)==1 and S.level(r)==1 and S.jobLock(r,"sentry"))
S.award(r,"basic","Basic",100,nil,true)
S.award(r,"basic","Basic",100,nil,true)
assert(r.xp==100 and r.jobs==0 and S.rank(r)==2)
assert(not S.jobLock(r,"sentry") and S.jobLock(r,"convoy"))
for i=1,3 do S.award(r,"sentry","Sentry",125,"Soldier",false) end
assert(S.tier(r,"Soldier")==2 and S.rank(r)==3)
local function simulator(test)
    local f=T.sim(test)
    for i=1,1500 do
        local gate=f.gates[f.stage]
        local throttle=if f.stage==#f.gates and f.speed>42 then -1 else 0
        local function axis(n) return if n>1 then 1 elseif n< -1 then -1 else 0 end
        T.fly(f,1/30,axis(gate[1]-f.x-f.roll*0.12),axis(gate[2]-f.z-f.climb/3),throttle)
        if f.done then break end
    end
    assert(f.passed and f.score==#f.gates)
end
simulator(false)
simulator(true)
local bad=T.sim(true)
for _=1,400 do T.fly(bad,0.1,0,0,0) end
assert(bad.done and not bad.passed)
r.path="Pilot"
assert(S.jobLock(r,"circuit",S.fleet[6]))
S.award(r,"sim","Simulator",150,"Pilot",true)
assert(not S.jobLock(r,"circuit",S.fleet[6]))
S.award(r,"circuit","Flight check",S.jobs.circuit.xp,"Pilot",true)
assert(S.tier(r,"Pilot")==3 and not S.fleetLock(r,S.fleet[7]))
for _=1,5 do S.award(r,"airlift","Cargo",260,"Pilot",false) end
assert(S.tier(r,"Pilot")==5 and not S.fleetLock(r,S.fleet[9]))
assert(S.rank(r)==5 and S.progress(r):find("Command exam"))
S.award(r,"command","Exam",100,nil,true)
assert(S.rank(r)>=6)
for _=1,30 do S.award(r,"inspect","Repair",130,"Engineer",false) end
assert(S.rank(r)==10 and #r.history==18 and S.load(r).credits==r.credits)
print("PASS: career transfers, licence gates, simulator pass/fail, promotion and capped history")
for id,def in S.jobs do
    local j=T.start(id,base,def.time)
    local result
    for i,obj in j.route do
        local m=obj.mode
        local air=m=="air" or m=="hover"
        local snap={pos=obj.point,point=obj.point,driver=true,speed=if m=="air" then 90 else 0,
            airborne=air,team=true,fuel=35}
        for _=1,120 do
            snap.action=m=="meter" and (j.meter or 0)>91
            result=T.step(j,snap,0.1)
            if result then break end
        end
        assert(result==(if i==#j.route then "complete" else "advance"),id.." / "..m)
    end
    assert(j.done and T.step(j,{},1)==nil)
end
local j=T.start("fuel",base)
local s={pos=base,point=base,engine=true}
T.step(j,s,8)
assert(j.stage==1)
s.engine=false
T.step(j,s,4)
local overrun=T.step(j,s,8)
assert(overrun=="failed")
local a=T.start("circuit",base,10)
T.step(a,{pos=a.route[1].point,driver=false,speed=100,airborne=true},1)
assert(a.stage==1 and T.step(a,{},11)=="failed")
print("PASS: all field routes, issued-driver requirement, timeouts, shutdown and fuel overrun")
