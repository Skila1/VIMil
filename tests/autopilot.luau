local A=require("../scripts/lib/vimil_autopilot")
local w={me="me",riding="plane"}
local p={x=0,y=0,z=180,h=0}
local air,obstacle,pin,broken=false,false,nil,false
local vx,vy,vz,roll,commands=0,0,0,0,0
local function native(n,sig,h,...)
    if n=="VEHICLE::GET_DRIVER_OF_VEHICLE" then return "me" end
    if n=="ENTITY::IS_ENTITY_IN_AIR" then return air end
    if n=="ENTITY::GET_ENTITY_MODEL" then return "0x6C0088BE0B1440A1" end
    if n=="ENTITY::GET_ENTITY_SPEED" then return 80 end
    if n=="ENTITY::GET_ENTITY_ROTATION" then return 0,1,0 end
    if n=="ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND" then return p.z end
    if n=="MAP::IS_WAYPOINT_ACTIVE" then return pin~=nil end
    if n=="MAP::_GET_WAYPOINT_COORDS" then return pin.x,pin.y,0 end
    if n=="SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE" then return if broken then 0 else 1 end
    if n=="SHAPETEST::GET_SHAPE_TEST_RESULT" then
        buffer.writei32((...),0,if obstacle then 1 else 0)
        return 2
    end
    if n=="ENTITY::SET_ENTITY_ROTATION" then local _,r=... roll=r end
    if n=="ENTITY::SET_ENTITY_VELOCITY" then
        vx,vy,vz=...
        commands+=1
    end
end
local a=A.new(w,native,function() return p end,function() end)
a:tick(0.05,true,false)
assert(not a.plane and commands==0)
air=true
a:tick(0.05,true,false)
for _=1,25 do a:tick(0.05,false,false) end
assert(a.status=="LEVEL HOLD" and roll==0 and vy>70 and vz==0)
pin={x=1200,y=0}
for _=1,20 do a:tick(0.05,false,false) end
assert(a.pin and vx>10)
p.x=1150
a:tick(0.05,false,false)
assert(a.status=="ORBIT")
obstacle=true
for _=1,10 do a:tick(0.05,false,false) end
assert(a.status=="AVOID / CLIMB" and vz>15)
local n=commands
a:tick(0.05,false,true)
assert(not a.plane and commands==n)
pin=nil obstacle=false
p.z=40
a:tick(0.05,true,false)
assert(vz>0)
a:tick(0.05,true,false)
assert(not a.plane)
broken=true
a:tick(0.05,true,false)
for _=1,30 do a:tick(0.05,false,false) end
assert(not a.plane)
broken=false
a:tick(0.05,true,false)
air=false
a:tick(0.05,false,false)
assert(not a.plane)
print("PASS: autopilot level hold, GPS turn, orbit, obstacle and ground climbs, manual override, scan failure and touchdown")
