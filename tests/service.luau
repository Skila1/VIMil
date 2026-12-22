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
r.path="Pilot"
assert(not S.jobLock(r,"circuit",S.fleet[6]))
assert(S.jobLock(r,"intercept",S.fleet[9]))
S.award(r,"circuit","Flight check",S.jobs.circuit.xp,"Pilot",true)
assert(S.tier(r,"Pilot")==3 and not S.fleetLock(r,S.fleet[7]))
for _=1,5 do S.award(r,"airlift","Cargo",260,"Pilot",false) end
assert(S.tier(r,"Pilot")==5 and not S.fleetLock(r,S.fleet[9]))
assert(S.rank(r)==5 and S.progress(r):find("Command exam"))
S.award(r,"command","Exam",100,nil,true)
assert(S.rank(r)>=6)
for _=1,30 do S.award(r,"inspect","Repair",130,"Engineer",false) end
assert(S.rank(r)==10 and #r.history==18 and S.load(r).credits==r.credits)
print("PASS: career transfers, licence gates, live course access, promotion and capped history")
for id,def in S.jobs do
    if T.flight(id) then continue end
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
local function race(id,advanced,early)
    local j=T.start(id,base)
    local flight={driver=true,speed=95,airborne=true,pos=base,assetPos=base}
    local function step() return T.step(j,flight,0.1) end
    assert(step()=="advance")
    for lap=1,2 do
        for _,g in j.route do
            if early==lap then break end
            flight.pos=g.point
            flight.pitch=0
            if g.move=="climb" or g.move=="dive" then
                assert(step()==nil)
                flight.pitch=if g.move=="climb" then 20 else -15
            elseif g.move=="fast" then
                flight.speed=60
                assert(step()==nil)
                flight.speed=95
            end
            assert(step()=="advance",g.label)
        end
        if lap==2 or not advanced or early==1 then break end
        assert(j.choice and j.basicPassed and step()==nil)
        flight.action=true
        assert(step()=="advance" and j.advanced)
        flight.action=false
    end
    flight.pos=base flight.airborne=false flight.speed=0 flight.driver=false
    for _=1,25 do assert(not step()) end
    flight.driver=true
    local result
    for _=1,25 do result=step() if result then break end end
    assert(result==(if early==1 then "failed" else "complete"))
    assert(not not j.advancedPassed==(advanced and not early))
    assert(j.done and step()==nil)
end
race("circuit",false,1)
race("circuit",false,nil)
race("training",true,nil)
race("intercept",true,2)
race("intercept",true,nil)
print("PASS: ground jobs, service shutdown, live flight, jet maneuvers, optional continuation and early landings")
