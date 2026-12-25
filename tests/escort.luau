local E=require("../scripts/lib/vimil_escort")
local T=require("../scripts/lib/vimil_training")
local lead={x=0,y=0,z=140,h=0}
local height,vz,shots=140,0,0
local firing=false
local mark="target"
local protections={}
local gear,tilt=3,0
local motion,rotation,tilts={},{},{}
local target={x=0,y=500,z=140}
local w={riding="lead",me="me"}
local planes,seats={},{}
local pilots,orders=0,0
local crew={}
function crew:spawn_async(opts,fn)
    pilots+=1
    fn("pilot"..pilots)
end
function crew:tick() end
function crew:cleanup() table.clear(seats) end
local speed,air,driver=0,false,"passenger"
local issued,deleted,moved=0,0,0
local api={crew=crew,
    protect=function(h,allow,group) assert(group==100) protections[h]=not allow return true end,
    shooting=function() return firing end,target=function() return mark end,distance=T.distance,valid=function(h) return h~=nil end,
    same=function(h) return planes[h]~=nil end,occupied=function() return false end,
    find=function(p)
        for h,at in planes do if T.distance(p,at)<12 then return h end end
    end,
    position=function(h) return if h=="lead" then lead elseif h=="target" then target else planes[h] end}
function api.call(n,sig,h,...)
    if n=="VEHICLE::GET_LANDING_GEAR_STATE" then return gear end
    if n=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return 100 end
    if n=="ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND" then return height end
    if n=="ENTITY::SET_ENTITY_ROTATION" then local x,y,z=... rotation[h]=z tilts[h]=x end
    if n=="TASK::TASK_VEHICLE_SHOOT_AT_COORD" then shots+=1 end
    if n=="ENTITY::GET_ENTITY_MODEL" then return "0x6C0088BE0B1440A1" end
    if n=="VEHICLE::GET_DRIVER_OF_VEHICLE" then return if h=="lead" then driver else seats[h] end
    if n=="PED::SET_PED_INTO_VEHICLE" then
        local jet,seat=...
        assert(seat==-1 and planes[jet])
        seats[jet]=h
    end
    if n=="TASK::TASK_PLANE_MISSION" then
        assert(seats[(...)]==h)
        orders+=1
    end
    if n=="ENTITY::IS_ENTITY_IN_AIR" then return air end
    if n=="ENTITY::GET_ENTITY_SPEED" then return speed end
    if n=="ENTITY::GET_ENTITY_VELOCITY" then return 0,speed,vz end
    if n=="ENTITY::GET_ENTITY_ROTATION" then return tilt,0,lead.h end
    if n=="STREAMING::HAS_MODEL_LOADED" then return true end
    if n=="VISE::_CREATE_VEHICLE" then
        local x,y,z=...
        issued+=1
        planes[string.format("jet%013d",issued)]={x=x,y=y,z=z}
        return 1
    end
    if n=="ENTITY::SET_ENTITY_COORDS_NO_OFFSET" then
        local x,y,z=...
        planes[h]={x=x,y=y,z=z}
    end
    if n=="ENTITY::SET_ENTITY_VELOCITY" then
        assert(planes[h])
        moved+=1
        motion[h]={...}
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
speed=90
for _=1,30 do e:tick(0.1) end
assert(issued==0 and pilots==0)
air=true
for _=1,12 do e:tick(0.1) end
assert(issued==0 and pilots==0)
for _=1,10 do e:tick(0.1) end
assert(pilots==2 and orders==2 and seats[e.wings[1].h]~=seats[e.wings[2].h])
assert(issued==2 and e.count==2 and moved>0)
local a,b=planes[e.wings[1].h],planes[e.wings[2].h]
assert(a.x<0 and b.x>0 and a.y<0 and b.y<0 and a.z>lead.z)
local lh,rh=e.wings[1].h,e.wings[2].h
assert(protections[lh] and protections[rh] and protections.lead and protections.me)
assert(not E.clearLane(a,{x= -a.x*3,y= -a.y*3,z=lead.z},lead))
planes[lh].y-=650
e:tick(0.1)
assert(T.distance(planes[lh],E.slot(lead,-1,speed))<1)
firing=true
mark=lh
for _=1,10 do e:tick(0.1) end
assert(shots==0)
mark="target"
for _=1,10 do e:tick(0.1) end
assert(shots>0)
firing=false
for _=1,35 do e:tick(0.1) end
lead.h=math.pi/2
local left,right=E.slot(lead,-1,90),E.slot(lead,1,90)
assert(left.x>0 and right.x>0 and left.y<0 and right.y>0)
e:tick(0.1)
assert(math.abs(rotation[lh])<0.01)
for _=1,5 do e:tick(0.1) end
assert(rotation[lh]>0 and rotation[lh]<math.pi/2)
lead.h=0
height=21
for i=1,12 do e:tick(0.1) end
assert(not e.depart and e.count==2)
for _,sign in {1,-1} do
    tilt=sign*0.45 lead.pitch=math.deg(tilt) vz=sign*20
    for _=1,4 do e:tick(0.1) end
    assert(math.abs(tilts[lh])<0.001 and math.abs(tilts[rh])<0.001)
    e:tick(0.1)
    assert(tilts[lh]*sign>0 and math.abs(tilts[rh])<0.001)
    e:tick(0.1)
    assert(tilts[rh]*sign>0 and motion[lh][3]*sign>0 and not e.depart)
    tilt=0 lead.pitch=0 vz=0
    for _=1,22 do e:tick(0.1) end
end
height=7
e:tick(0.1)
assert(motion[lh][3]>0 and not e.depart)
gear=0 height=66
e:tick(0.1)
assert(not e.depart)
height=42 vz=-12
e:tick(0.1)
print("PASS: low pass, delayed climb and dive on both wings, terrain protection and gear gate")
assert(e.depart and motion[lh][3]>0 and motion[rh][3]>0)
air=false
for _=1,20 do e:tick(0.1) end
assert(deleted==0 and motion[lh][1]<0 and motion[rh][1]>0)
for _=1,65 do e:tick(0.1) end
assert(not protections.me and not protections.lead)
height=140 vz=0
assert(deleted==2 and not e.active)
speed=0 e:tick(0.1)
speed=55 air=true height=18
for _=1,24 do e:tick(0.1) end
assert(issued==2 and not e.active)
gear=3
for _=1,22 do e:tick(0.1) end
w.riding=nil
for _=1,85 do e:tick(0.1) end
assert(issued==4 and deleted==4)
print("PASS: delayed turns, crew filters, friendly exclusions, target support, climbing split and cleanup")
print("PASS: no ground spawn, sustained flight, two seated pilots with flight orders, rear-left and rear-right slots, turn, landing, second flight and exit")

height=140
local original=api.call
api.call=function(n,...)
    if n=="ENTITY::GET_ENTITY_MODEL" then return "0xC4B9356855245200" end
    return original(n,...)
end
api.occupied=function(ignore,at)
    return ignore~="lead" or T.distance(at,lead)<50
end
w.riding="lead"
local big=E.new(w,api,function() end)
for _=1,30 do big:tick(0.1) end
assert(big.count==2 and big.large)
big:clear()
assert(E.large("0x719E595BD68E4625") and E.large("0x36D5B35F2DB4DECF") and not E.large("0x6C0088BE0B1440A1"))
print("PASS: Bottcher 015A blocked inner slots, both pilots seated in wide formation")
