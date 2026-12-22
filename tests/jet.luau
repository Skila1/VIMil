local J=require("../scripts/lib/vimil_jet")
local function noop() end
local w={riding="jet",me="me",autopilot={stop=noop}}
local speed,armed,weapon,altitude=125,false,false,280
local engine,fuel=true,100
local vertical=0
local pitch,yaw,peak,vx,vy,cap,lights=0,0,0,0,0,nil,0
local function native(n,s,h,...)
    if n=="VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL" then
        local a,b=...
        buffer.writef32(a,0,100)
        buffer.writef32(b,0,fuel)
    end
    if n=="VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING" then return engine end
    if n=="ENTITY::GET_ENTITY_VELOCITY" then return vx or 75,vy or 100,vertical end
    if n=="VEHICLE::GET_DRIVER_OF_VEHICLE" then return "me" end
    if n=="ENTITY::IS_ENTITY_IN_AIR" then return true end
    if n=="ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND" then return altitude end
    if n=="ENTITY::GET_ENTITY_SPEED" then return speed end
    if n=="WEAPON::GET_CURRENT_PED_VEHICLE_WEAPON" then
        if weapon then buffer.writeu32((...),0,111) end
        return weapon
    end
    if n=="WEAPON::IS_PED_ARMED" then return armed end
    if n=="ENTITY::GET_ENTITY_ROTATION" then return 0,0,0 end
    if n=="ENTITY::SET_ENTITY_ROTATION" then
        local a,_,c=...
        pitch,yaw=a,c
        peak=math.max(peak,pitch)
    end
    if n=="ENTITY::SET_ENTITY_MAX_SPEED" then cap=(...) end
    if n=="ENTITY::SET_ENTITY_VELOCITY" then
        local x,y,z=...
        vx,vy,vertical=x,y,z
        speed=math.sqrt(x*x+y*y+z*z)
    end
    if n=="ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME" then return 1 end
    if n=="ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE" then return 0,-5.4,200 end
    if n=="ENTITY::GET_ENTITY_FORWARD_VECTOR" then return 0,1,0 end
    if n=="GRAPHICS::DRAW_LIGHT_WITH_RANGE" then lights+=1 end
end
local controls={}
local input={pad_is_down=function(k) return controls[k] or false end,
    pad_axis=function(k) return controls[k] or 0 end,
    pad_just_pressed=function(k) return controls.tap==k end}
local yes=function() return true end
local jet=J.new(w,{call=native,isJet=yes,valid=yes,hash=noop,log=noop,position=function() return {h=0,pitch=if altitude==1550 then -29.8 elseif altitude==1456 then -47.6 else 0,x=0,y=0,z=altitude} end},noop)
local function run(keys,frames,menu)
    controls=keys
    for _=1,frames do jet:tick(1/30,input,menu,false) controls.tap=nil end
end
run({A=true,RT=1},60,true)
run({A=true,RT=1},30)
assert(not jet.power)
run({},1)
w.autopilot.roll={}
run({A=true,RT=1},60)
w.autopilot.roll=nil
run({A=true,RT=1},30)
assert(not jet.power)
run({},1)
vx,vy=75,100
run({A=true},45)
run({A=true,RT=0.97},45)
assert(not jet.power)
run({A=true,RT=1},150)
assert(speed>=650 and lights>50 and jet.flame.y<=-6.8 and math.abs(vx/vy-0.75)<0.0001)
local top=speed
run({A=true,RT=1,R3=true,tap="R3"},30)
assert(jet.power and not jet.power.cool and not jet.blockA and speed>=top-0.1)
run({A=true,RT=1},1)
run({A=true,RT=0.5},1)
assert(jet.power and jet.power.cool)
run({A=true},1)
assert(jet.power.cool)
run({R3=true,tap="R3"},28)
assert(jet.power and jet.power.cool)
run({},270)
assert(jet.power.cool and not jet.flame and math.abs(speed-(top-140))<0.1)
run({A=true,RT=1},60)
assert(jet.power and not jet.power.cool and speed>=650)
run({RB=true},15)
assert(jet.stall and jet.power.cool)
run({RT=1},22)
assert(not jet.stall and jet.power.cool)
run({LT=1},130)
assert(not jet.power and cap==130)
print("PASS: ten-second coast at 14 m/s per second, boost restart, vector override and manual brake")
for _,key in {"DPAD_UP","DPAD_DOWN","DPAD_LEFT","DPAD_RIGHT"} do
    peak=0 speed=120 vx,vy,vertical=0,120,0
    run({RB=true,tap=key},if key=="DPAD_RIGHT" then 30 else 80)
    assert(jet.stall and speed==120 and vx==0 and vy==120)
    if key=="DPAD_UP" then assert(peak>math.rad(110)) end
    if key=="DPAD_DOWN" then assert(peak>6.25) end
    if key=="DPAD_LEFT" then assert(math.abs(yaw-math.pi)<0.01) end
    if key=="DPAD_RIGHT" then assert(yaw< -2) end
    run({RT=1},22)
    assert(not jet.stall and speed>95)
    if key=="DPAD_LEFT" then assert(vy< -95) end
end
vx,vy=40,100
run({RB=true,LY=-1},45)
assert(pitch>1.45 and vx==40 and vy==100)
run({RB=true,LY=1},80)
assert(pitch< -1.45 and vx==40 and vy==100)
run({RT=1},22)
vx,vy,vertical=0,120,0
run({RB=true,LX=1},28)
assert(jet.stall and yaw< -1.4)
run({A=true},1)
assert(jet.stall and not jet.power)
run({A=true,RT=1},1)
assert(jet.power and vx>60)
print("PASS: full RT required for boost and vector launch, R3 preserves boost and coast")
run({},140)
for i=1,3 do
    armed,weapon=i==1,i==2
    run({RB=true,tap=if i==3 then "X" else nil},25)
    assert(not jet.stall)
    run({},1)
end
altitude=20
run({A=true,RT=1},50)
assert(not jet.power)
print("PASS: jet boost, cooldown, exhaust, roll priority, all four vector moves, RT/A exits, altitude and weapon gates")

altitude=200
for _,kind in {"engine","fuel","reserve"} do
    engine=true fuel=100 w.asset={h="jet",fuel=25}
    run({},2)
    vx,vy=75,100 speed=125
    run({A=true,RT=1},30)
    assert(jet.power)
    if kind=="fuel" then fuel=0 elseif kind=="engine" then engine=false else w.asset.fuel=0 end
    run({A=true,RT=1},1)
    assert(not jet.power and not jet.flame and jet.restoreAt==130)
    speed=120
    run({},1)
    assert(cap==130)
    run({},1)
    run({A=true,RT=1},18)
    assert(not jet.power)
end
print("PASS: thrust follows existing velocity, aft plume, boost cuts out on engine loss or empty native or mod fuel")

engine=true fuel=100 w.asset=nil w.pos={z=1550}
vx,vy,vertical=0,90,40
altitude=1550
run({},1)
assert(math.abs(math.deg(pitch)+29.8)<1 and vertical>0)
run({},80)
assert(jet.upper and vertical>0)
local heldPitch=pitch
for _,z in {1800,2000,2450,2600,4000,5250} do
    w.pos.z=z altitude=z
    vertical=-90
    run({},4)
    assert(math.abs(pitch-heldPitch)<0.001 and vertical>0)
end
w.pos.z=6250 altitude=6250
run({LY=-1},4)
assert(vertical<=0.001 and pitch<=0)
run({LY=1},10)
assert(vertical<0)
w.pos.z=1240 altitude=1240
run({},1)
assert(not jet.upper)
print("PASS: upper flight rejects forced descent, retains steering and eases out of climb by 6250 m")

-- Recorded handoff: nose -47.6 deg, momentum +31 deg at 431 m/s.
jet:stop()
altitude=1456 w.pos.z=altitude
vx,vy,vertical=0,431*math.cos(math.rad(31)),431*math.sin(math.rad(31))
speed=431
run({},1)
assert(math.abs(math.deg(pitch)+47.6)<1 and vertical>0)
jet:stop()
altitude=680 w.pos.z=altitude
vx,vy,vertical=0,120,0
speed=120
run({A=true,RT=1},90)
assert(jet.upper and jet.power)
local control=jet.upper
altitude=1500 w.pos.z=altitude
run({},5)
assert(jet.power.cool and jet.upper==control)
altitude=900 w.pos.z=altitude
run({},5)
assert(jet.upper==control and jet.power.cool)
print("PASS: live pitch transition and continuous high-speed steering across altitude thresholds")

altitude=55 w.pos.z=55
run({A=true,RT=1},110)
assert(speed>620)
altitude=29 w.pos.z=29
run({},1)
assert(not jet.power and jet.restoreAt and cap>620)
speed=115
run({},1)
assert(not jet.restoreAt and cap==130)
print("PASS: low-flight thrust cutoff avoids abrupt speed clamp")

w.riding="bottcher"
altitude=280 w.pos.z=280
speed=105 vx=0 vy=105 vertical=0
local function big(n,...)
    if n=="VEHICLE::GET_VEHICLE_ESTIMATED_MAX_SPEED" then return 105 end
    return native(n,...)
end
jet=J.new(w,{call=big,isJet=function() return true,true end,valid=yes,hash=noop,log=noop,position=function() return {h=0,pitch=0,x=0,y=0,z=280} end},noop)
run({},1)
run({A=true,RT=1},120)
assert(jet.large and jet.top==210 and math.abs(speed-210)<0.1)
print("PASS: Bottcher full throttle boost capped at twice estimated speed")
