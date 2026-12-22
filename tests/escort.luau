local E=require("../scripts/lib/vimil_escort")
local T=require("../scripts/lib/vimil_training")
local lead={x=0,y=0,z=4,h=0}
local w={riding="lead",me="me"}
local planes={}
local speed,air,driver=0,false,"passenger"
local issued,deleted,moved=0,0,0
local api={distance=T.distance,valid=function(h) return h~=nil end,
    same=function(h) return planes[h]~=nil end,occupied=function() return false end,
    find=function(p)
        for h,at in planes do if T.distance(p,at)<12 then return h end end
    end,
    position=function(h) return if h=="lead" then lead else planes[h] end}
function api.call(n,sig,h,...)
    if n=="ENTITY::GET_ENTITY_MODEL" then return "0x6C0088BE0B1440A1" end
    if n=="VEHICLE::GET_DRIVER_OF_VEHICLE" then return if h=="lead" then driver else nil end
    if n=="ENTITY::IS_ENTITY_IN_AIR" then return air end
    if n=="ENTITY::GET_ENTITY_SPEED" then return speed end
    if n=="ENTITY::GET_ENTITY_VELOCITY" then return 0,speed,0 end
    if n=="ENTITY::GET_ENTITY_ROTATION" then return 0,0,lead.h end
    if n=="STREAMING::HAS_MODEL_LOADED" then return true end
    if n=="VISE::_CREATE_VEHICLE" then
        local x,y,z=...
        issued+=1
        planes[string.format("jet%013d",issued)]={x=x,y=y,z=z}
        return 1
    end
    if n=="ENTITY::SET_ENTITY_VELOCITY" then
        assert(planes[h])
        moved+=1
    end
    if n=="VEHICLE::DELETE_VEHICLE" then
        local id=buffer.tostring(h)
        assert(planes[id])
        planes[id]=nil
        deleted+=1
    end
end
api.log=function() end
-- The CLI module has its own globals. Supply the logger through the adapter.
local e=E.new(w,api,function() end)
speed=50
e:tick(0.1)
assert(issued==0)
driver="me"
speed=0
e:tick(0.1)
assert(issued==0)
speed=25
for _=1,6 do e:tick(0.1) end
assert(issued==2 and e.count==2 and moved>0)
local a,b=planes[e.wings[1].h],planes[e.wings[2].h]
assert(a.x<0 and b.x>0 and a.y<0 and b.y<0 and a.z>lead.z)
air=true
lead.h=math.pi/2
local left,right=E.slot(lead,-1,90),E.slot(lead,1,90)
assert(left.x>0 and right.x>0 and left.y<0 and right.y>0)
e:tick(0.1)
air=false
for _=1,25 do e:tick(0.1) end
assert(deleted==2 and not e.active)
speed=0 e:tick(0.1)
speed=30
for _=1,6 do e:tick(0.1) end
w.riding=nil
e:tick(0.1)
assert(issued==4 and deleted==4)
print("PASS: pilot-only takeoff, rear-left and rear-right slots, turn, landing, second flight and exit")
