local L=require("../scripts/lib/vimil_lift")
local C=require("../scripts/lib/vimil_column")
local T=require("../scripts/lib/vimil_training")
local S=require("../scripts/lib/vimil_service")
local w={me="me",riding="fork",people={},pos={x=0,y=0,z=4,h=0}}
local pos,models,seats={}, {}, {}
local function add(h,model,x,y,z)
    pos[h]={x=x,y=y,z=z,h=0}
    models[h]=model
    seats[h]={}
    return h
end
local stairs=add(string.rep("s",16),"stairs",0,3,4)
add("fork",L.model,0,0,4)
seats.fork[-1]="me"
local n,shots,attacks,drives,created=0,0,0,0,0
local kind,hit=3,true
local wide,matched=false,false
local collision,frozen=true,false
local hostile=false
local function valid(h) return pos[h]~=nil end
local function call(name,sig,h,...)
    local a,b,c,d,e=...
    if name=="SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE" then
        matched=math.abs(h-0.75)<0.01 and math.abs(d-7)<0.01 and math.abs(b-4.25)<0.01
        return 1
    end
    if name=="SHAPETEST::GET_SHAPE_TEST_RESULT" then
        if hit and (not wide or matched) then buffer.writei32(a,0,1) buffer.writestring(d,0,stairs) end
        return 2
    end
    if name=="ENTITY::GET_ENTITY_TYPE" then return kind end
    if name=="ENTITY::GET_ENTITY_MODEL" then return models[h] end
    if name=="ENTITY::GET_ENTITY_SPEED" or name=="VEHICLE::GET_VEHICLE_NUMBER_OF_PASSENGERS" then return 0 end
    if name=="ENTITY::GET_ENTITY_ROTATION" then return 0,0,0 end
    if name=="ENTITY::SET_ENTITY_COORDS_NO_OFFSET" then pos[h]={x=a,y=b,z=c,h=0} end
    if name=="ENTITY::FREEZE_ENTITY_POSITION" and h==stairs then frozen=a end
    if name=="ENTITY::SET_ENTITY_COLLISION" and h==stairs then collision=a end
    if name=="VEHICLE::GET_DRIVER_OF_VEHICLE" then return seats[h][-1] end
    if name=="VEHICLE::GET_PED_IN_VEHICLE_SEAT" then return seats[h][a] end
    if name=="STREAMING::HAS_MODEL_LOADED" then return true end
    if name=="VISE::_CREATE_VEHICLE" then
        created+=1
        add(string.format("%016d",created),h,a,b,c)
        return 1
    end
    if name=="PED::SET_PED_INTO_VEHICLE" then seats[a][b]=h end
    if name=="PED::IS_PED_IN_COMBAT" then return hostile end
    if name=="TASK::TASK_VEHICLE_SHOOT_AT_PED" then shots+=1 end
    if name=="TASK::TASK_VEHICLE_DRIVE_TO_COORD" then drives+=1 end
    if name=="TASK::TASK_COMBAT_PED" then attacks+=1 end
    if name=="VEHICLE::DELETE_VEHICLE" then pos[buffer.tostring(h)]=nil end
end
local function noop() end
local api={call=call,position=function(h) return pos[h] end,valid=valid,
    same=function(h,m) return valid(h) and models[h]==m end,
    point=T.point,distance=T.distance,occupied=function() return false end,
    ground=function() return 4,true end,find=function(p,u)
        for h,v in pos do if models[h]==u.model and T.distance(p,v)<3 then return h end end
    end,protect=noop,crew={tick=noop,cleanup=function()
        for h in pos do if string.sub(h,1,3)=="npc" then pos[h]=nil end end
    end,spawn_async=function(_,o,cb)
        n+=1
        cb(add("npc"..n,o.model,o.x,o.y,o.z))
    end}}
local l=L.new(w,api,noop)
local input={pad_is_down=function(k) return k=="DPAD_UP" end,is_down=noop}
hit=false l:tick(0.1,input,true,false) assert(not l.load)
hit=true kind=2 seats[stairs][-1]=add("driver","ped",0,0,4)
l:tick(0.1,input,true,false) assert(not l.load)
kind=3 seats[stairs][-1]=nil
wide=true
l:tick(0.1,input,true,false)
assert(not l.load)
models[stairs]="0x5FEEDF1C7720A0B6"
l:tick(0.1,input,true,false)
assert(l.load and matched)
l:drop()
wide=false
print("PASS: Mile Zero outer rail at 6.5 m, unrelated distant cargo ignored")
l:tick(0.1,input,true,false)
assert(l.load and frozen and not collision)
pos.fork.x=15 pos.fork.h=math.pi/2
l:tick(1,input,false,false)
assert(math.abs(pos[stairs].x-12)<0.01 and pos[stairs].z>5)
l:tick(0.1,input,true,false) assert(not l.load and collision and not frozen)
l:tick(0.1,input,true,false) w.riding=nil l:tick(0.1,input,false,false)
assert(not l.load and collision and not frozen)
print("PASS: load detection, occupied vehicle exclusion, lift, rotation, placement and driver exit")
local r=S.load(nil)
r.path="Soldier" r.cert.basic=true
assert(S.jobLock(r,"convoy",S.fleet[1]) and not S.jobLock(r,"convoy",S.fleet[2]))
assert(not S.jobLock(r,"escort",S.fleet[1]) and not S.jobLock(r,"drill",S.fleet[1]))
local c=C.new(w,api,noop)
w.riding=add("lead","bison",0,0,4)
seats.lead[-1]=w.me
local cop=add("police","officer",30,0,4)
for _,id in {"drill","escort","convoy"} do
    pos.lead.y=0
    local j=T.start(id,w.pos,360)
    assert(c:start(id,"lead"))
    local function step(times)
        local s
        for _=1,times do
            s={driver=true,pos=pos.lead,speed=0}
            assert(not c:tick(0.25,j,s))
        end
        return s
    end
    assert(step(1).columnWait)
    assert(not step(20).columnWait)
    assert(c.units[1].ready and c.units[2].ready)
    assert((c.units[1].model==S.fleet[2].model)==(id=="escort"))
    c:observe(cop) assert(not c.targets[cop])
    pos.lead.y=100
    local s=step(4)
    assert(s.columnWait and drives>0)
    s.pos=j.route[1].point
    for _=1,20 do T.step(j,s,0.25) end
    assert(j.stage==1)
    pos.lead.y=0
    if id=="drill" then
        hostile=true c:observe(cop) hostile=false
        assert(c.targets[cop])
    else
        j.stage=2
    end
    local before=shots
    step(25)
    assert(#c.units==4 and c.units[3].ready and c.units[4].ready)
    assert(shots>before and attacks>0)
    local truck=c.units[1].h
    local rear=c.units[2].h
    pos[truck]=nil
    assert(c:tick(0.1,j,{})~=nil)
    c:clear()
    assert(not c.active and not valid(rear) and valid(cop) and valid("lead"))
end
print("PASS: formation, cargo role, checkpoint hold, hostile police, ambush, ground and air response, vehicle loss and cleanup")
