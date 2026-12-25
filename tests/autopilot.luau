local A=require("../scripts/lib/vimil_autopilot")
local w={me="me",riding="plane"}
local p={x=0,y=0,z=180,h=0}
local air,obstacle,pin,broken=false,false,nil,false
local vx,vy,vz,roll,commands=0,0,0,0,0
local initialPitch,initialBank,initialYaw=0,1,0
local finalPitch,finalYaw=0,0
local cameras,views=0,0
local gear=3
local function native(n,sig,h,...)
    if n=="VEHICLE::GET_LANDING_GEAR_STATE" then return gear end
    if n=="CAMERA::GET_FINAL_RENDERED_CAM_COORD" then return p.x+1,p.y-3,p.z+2 end
    if n=="CAMERA::GET_FINAL_RENDERED_CAM_ROT" then return -0.1,0.4,1.1 end
    if n=="CAMERA::GET_FINAL_RENDERED_CAM_FOV" then return 24 end
    if n=="CAMERA::CREATE_CAMERA_WITH_PARAMS" then
        local x,y,z,a,b,c,f=...
        assert(x==p.x+1 and y==p.y-3 and z==p.z+2 and a==-0.1 and b==0.4 and c==1.1 and f==24)
        cameras+=1 return 10
    end
    if n=="CAMERA::SET_CAM_COORD" then
        local x,y,z=...
        assert(x==p.x+1 and y==p.y-3 and z==p.z+2)
    end
    if n=="CAMERA::SET_CAM_ROT" then
        local a,b,c=...
        assert(a==-0.1 and b==0.4 and c==1.1)
        views+=1
    end
    if n=="CAMERA::DESTROY_CAM" then cameras-=1 end
    if n=="VEHICLE::GET_DRIVER_OF_VEHICLE" then return "me" end
    if n=="ENTITY::IS_ENTITY_IN_AIR" then return air end
    if n=="ENTITY::GET_ENTITY_MODEL" then return "0x6C0088BE0B1440A1" end
    if n=="ENTITY::GET_ENTITY_SPEED" then return 80 end
    if n=="ENTITY::GET_ENTITY_ROTATION" then return initialPitch,initialBank,initialYaw end
    if n=="ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND" then return p.z end
    if n=="MAP::IS_WAYPOINT_ACTIVE" then return pin~=nil end
    if n=="MAP::_GET_WAYPOINT_COORDS" then return pin.x,pin.y,0 end
    if n=="SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE" then return if broken then 0 else 1 end
    if n=="SHAPETEST::GET_SHAPE_TEST_RESULT" then
        buffer.writei32((...),0,if obstacle then 1 else 0)
        return 2
    end
    if n=="ENTITY::SET_ENTITY_ROTATION" then finalPitch,roll,finalYaw=... end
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

local function flick(g,x,y)
    return A.flick(g,x,y or 0,1/30)
end
for _,side in {-1,1} do
    local g={}
    flick(g,0)
    for i=1,120 do assert(not flick(g,side)) end
    assert(not flick(g,side*0.36) and not flick(g,side))
    assert(not flick(g,0) and flick(g,side)==side)
    for i=1,80 do assert(not flick(g,side)) end
    flick(g,0) flick(g,side) flick(g,0)
    assert(not flick(g,-side))
    flick(g,0)
    for i=1,18 do flick(g,0) end
    assert(not flick(g,-side))
    assert(not flick(g,0,0.8) and not flick(g,side))
end
local x,double,held=0,false,false
local input={pad_axis=function(k) return if k=="LX" then x else 0 end,pad_is_down=function(k) return (k=="RB" and double) or (k=="A" and held) end}
local function stick(v,busy)
    x=v
    a:rollTick(1/30,input,busy,false)
    a:chase(1/30,input,busy)
end
air=true p.z=150
for _,state in {0,1,2,4} do
    gear=state
    for _,rb in {false,true} do
        double=rb
        stick(0) stick(1) stick(0) stick(1)
        assert(not a.roll and cameras==0)
    end
end
gear=3 double=false
print("PASS: gear down or in transit blocks roll and corkscrew")
w.jet={large=true}
stick(0) stick(1) stick(0) stick(1)
assert(not a.roll)
double=true
stick(0) stick(-1) stick(0) stick(-1)
assert(not a.roll)
double=false w.jet=nil
print("PASS: large aircraft reject both roll gestures")
stick(0) stick(1) stick(0) stick(1)
assert(a.roll and a.roll.side==1)
for i=1,80 do stick(1) end
assert(not a.roll and math.abs(roll-initialBank-2*math.pi)<0.01 and math.abs(vz)<0.01)
stick(0) stick(-1) stick(0,true) stick(-1)
assert(not a.roll)
double=true
stick(0) stick(-1) stick(0) stick(-1)
assert(a.roll and a.roll.turns==2 and a.roll.side==-1)
for i=1,100 do stick(0) end
assert(not a.roll and math.abs(roll-initialBank+4*math.pi)<0.01)
p.z=15
stick(0) stick(-1) stick(0) stick(-1)
assert(not a.roll)
print("PASS: left and right rolls, centre reset, long hold, diagonal, timeout, menu, altitude and double corkscrew")

p.z=340
double=false
for _,pitch in {0.57,-0.4,1.3,-1.35} do
    initialPitch,initialBank,initialYaw=pitch,-0.62,2.8
    stick(0) stick(1) stick(0) stick(1)
    assert(cameras==1)
    for _=1,60 do p.x+=1 stick(0) end
    assert(cameras==1 and not a.roll)
    for _=1,60 do stick(0) end
    assert(cameras==0 and math.abs(finalPitch-pitch)<0.001 and math.abs(finalYaw-initialYaw)<0.001)
    assert(math.abs(roll-initialBank-2*math.pi)<0.001 and math.abs(vz-80*math.sin(pitch))<0.01)
end
stick(0) stick(-1) stick(0) stick(-1)
assert(cameras==1)
stick(0,true)
assert(not a.roll and cameras==0 and views>300)
print("PASS: preserved camera origin, tilt, FOV and cleanup, roll preserves climb, dive, bank and heading")

held=true
double=false
initialPitch,initialBank,initialYaw=0.26,-0.18,0.9
for i=1,60 do stick(0) end
assert(not a.roll)
stick(1) stick(0) stick(1)
for i=1,1800 do stick(1) end
assert(a.roll and a.roll.extra and cameras==1)
held=false
for i=1,65 do stick(1) end
assert(not a.roll and math.abs(finalPitch-initialPitch)<0.001 and math.abs(roll-initialBank-2*math.pi)<0.01)
for i=1,60 do stick(1) end
assert(not a.roll and cameras==0)
print("PASS: hold A alone ignored, sustained 60 second roll, release restores entry angle without retrigger")

held=true
stick(0) stick(-1) stick(0) stick(-1)
assert(a.roll)
gear=2
for _=1,70 do stick(0) end
assert(not a.roll)
gear=3 held=false
for _=1,60 do stick(0) end
assert(cameras==0)
print("PASS: gear deployment finishes current roll and prevents repeats")
local viewYaw,viewPitch,viewBank
local range=12
local function flycam(name,sig,h,...)
    if name=="CAMERA::GET_FINAL_RENDERED_CAM_COORD" then return p.x,p.y-range,p.z+4 end
    if name=="CAMERA::GET_FINAL_RENDERED_CAM_ROT" then return 0.25,-0.18,math.rad(123) end
    if name=="CAMERA::CREATE_CAMERA_WITH_PARAMS" then cameras+=1 return 11 end
    if name=="CAMERA::SET_CAM_ROT" then viewPitch,viewBank,viewYaw=... return end
    if name=="CAMERA::SET_CAM_COORD" then
        local x,y,z=...
        assert(math.abs((x-p.x)^2+(y-p.y)^2+(z-p.z)^2-range^2-16)<0.001)
        return
    end
    return native(name,sig,h,...)
end
w.jet={jet=true}
for _,distance in {12,32,60} do
range=distance
p.z=3400 p.pitch=19.6 p.h=math.rad(90.2) w.pos=p
local high=A.new(w,flycam,function() return p end,function() end)
for i=1,45 do high:chase(1/30,input,false) end
assert(high.camera and math.abs(viewYaw-p.h)<0.002 and math.abs(viewBank)<0.001)
local rear={pad_is_down=function(k) return k=="R3" end}
for _=1,30 do high:chase(1/30,rear,false) end
assert(math.abs(viewYaw-p.h-math.pi)<0.002)
high:chase(1/30,input,false)
assert(math.abs(viewYaw-p.h)<0.002)
p.pitch=-78 p.h=math.rad(71)
for i=1,45 do high:chase(1/30,input,false) end
assert(math.abs(viewYaw-p.h)<0.002 and math.abs(viewPitch-math.rad(p.pitch)+0.11)<0.002)
p.z=1050
for i=1,65 do high:chase(1/30,input,false) end
assert(not high.camera and cameras==0)
end
print("PASS: native near, medium and far zoom through turns and dives")
print("PASS: high-altitude camera recovers the recorded 33-degree offset, follows a steep dive and releases")
