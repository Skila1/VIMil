-- Synthetic host, no game process or storage required.
local function noop() end
local function yes() return true end
local function no() return false end
local key,focus,tick,hud,restore,stored
local occupied,spawned,motor,driving=false,false,false,false
local here={x=0,y=0,z=1,h=0}
stored={base=table.clone(here),credits=255}
local trackRay=nil
local deliveryRay=false
local fence=true
local projections=0
local scenery,lookups=true,0
local door,locked,angle,rays=false,true,0,0
local car={}
local awareness=0
local airborne=false
local assigned=false
local relation=5
local militaryModel=true
local guard="guard-handle0001"
local blocked,hostile=false,true
local released=false
local textCount=0
local gps
local function native(n,sig,h,...)
    if n=="PED::GET_PED_NEARBY_PEDS" then buffer.writeu32((...),0,70000) return end
    if h==guard then
        if n=="ENTITY::GET_ENTITY_TYPE" then return 1 end
        if n=="ENTITY::GET_ENTITY_MODEL" then return if militaryModel then "0x3FDCA8BFD9F800AE" else "0x1" end
        if n=="PLAYER::_GET_SUSPICION_LEVEL_OF_PED" then return 0.6 end
        if n=="PED::_SET_ENEMY_AWARENESS_LEVEL" then awareness+=1 end
        if n=="PED::GET_RELATIONSHIP_BETWEEN_PEDS" then return relation end
        if n=="PED::IS_PED_IN_COMBAT" then return hostile end
        if n=="PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS" then blocked=(...) end
        if n=="TASK::CLEAR_PED_TASKS_IMMEDIATELY" then hostile=false end
    end
    if n=="SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE" then
        rays+=1
        local _,z,_,_,endZ=...
        deliveryRay=spawned and math.abs(z-endZ-18)<0.01
        if deliveryRay then return 1 end
        trackRay=if h> -7100 and h< -7020 and (endZ==1 or z>4) then z else nil
        return if door or trackRay then 1 else 0
    end
    if n=="SHAPETEST::GET_SHAPE_TEST_RESULT" then
        local hit,point,_,entity=...
        if deliveryRay then
            buffer.writei32(hit,0,1)
            buffer.writestring(entity,0,"vehicle-handle01")
            return 2
        end
        if trackRay then
            local block=fence and trackRay~=7
            if block and math.abs(trackRay-4.15)<0.01 then fence=false end
            buffer.writei32(hit,0,if trackRay==7 or block then 1 else 0)
            buffer.writef32(point,8,3.7)
            return 2
        end
        buffer.writei32(hit,0,1)
        buffer.writef32(point,0,here.x)
        buffer.writef32(point,4,here.y+1)
        buffer.writef32(point,8,here.z)
        buffer.writestring(entity,0,"door-handle00001")
        return 2
    end
    if n=="ENTITY::IS_ENTITY_AN_OBJECT" then return h=="door-handle00001" end
    if n=="OBJECT::_IS_PROP_A_DOOR" then return not scenery end
    if n=="OBJECT::_GET_DOOR_FROM_ENTITY" then lookups+=1 return "0xABCD" end
    if n=="OBJECT::_IS_LOCKED_DOOR" then return locked end
    if n=="OBJECT::_GET_DOOR_OPEN_RATIO" then return angle end
    if n=="OBJECT::_REQUEST_SET_DOOR_FLAGS" then local _,_,v=... locked=v==1 end
    if n=="OBJECT::_SET_DOOR_OPEN_RATIO" then angle=(...) end
    if n=="ENTITY::IS_ENTITY_IN_AIR" then return airborne end
    if n=="ENTITY::GET_ENTITY_FORWARD_VECTOR" then return 0,1,0 end
    if n=="ENTITY::IS_ENTITY_IN_WATER" or n=="PED::IS_PED_DEAD_OR_DYING" then return false end
    if n=="CAMERA::IS_SCREEN_FADED_IN" or n=="STREAMING::HAS_MODEL_LOADED" then return true end
    if n=="ENTITY::GET_ENTITY_TYPE" and h=="vehicle-handle01" then return 2 end
    if n=="MISC::IS_POSITION_OCCUPIED" then return occupied end
    if n=="VISE::_CREATE_VEHICLE" then
        local x,y,z=...
        car={x=x,y=y,z=z,model=h}
        spawned=true
        return 1
    end
    if n=="ENTITY::GET_ENTITY_MODEL" then return car.model end
    if n=="VEHICLE::GET_DRIVER_OF_VEHICLE" then return if driving then "me" else nil end
    if n=="ENTITY::GET_ENTITY_SPEED" then return 0 end
    if n=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return if h=="me" or assigned then 1862763509 elseif h==guard then 2910555155 else 20 end
    if n=="PED::SET_PED_RELATIONSHIP_GROUP_HASH" then assigned=(...)==1862763509 end
    if n=="VEHICLE::SET_VEHICLE_ENGINE_ON" then motor=(...) end
    return nil
end
local vise={log=function(line) assert(not line:find("tick error"),line) end,
    storage={get=function() return stored end,set=function(k,v) assert(k=="service_v1") stored=v end},
    on_tick=function(f) tick=f end,on_unload=noop,events={on=function(k,f) restore=f end},
    native={available=yes,call=native},
    input={pad_is_down=no,pad_just_pressed=no,just_pressed=function(k) return k==key end}}
local ui={hooks={world_to_screen=function() projections+=1 return 0.5,0.5 end},busy=function() return focus~=nil end,register=noop,hud=function(f) hud=f end,
    focus=function(p) focus=p p:_opened() end,
    unfocus=function(p) p:_closed() focus=nil end,
    input={held=function(k) return key==k end,pressed=function(k) return key==k end,device=function() return "keyboard" end},
    draw={width=function() return 1920 end,height=function() return 1080 end,rect=noop,round_rect=noop,line=noop,
        cap_size=function(n) return n end,text=function(s,x,y,o)
            assert(type(s)=="string" and x>=0 and y>=0 and o.size>0)
            textCount+=1
        end}}
function ui.tick(dt)
    hud()
    if focus then
        if focus:update(dt) then focus:draw(true) else ui.unfocus(focus) end
    end
end
local modules={ui_kit=ui,vise_helpers={set_relationship_between_groups=function(v,src,dst)
        assert(src==2910555155 and dst==1862763509)
        relation=v return true
    end,entity_exists=function(h) return h==guard or h=="me" or h=="vehicle-handle01" or h=="buddy" end,
    player_ped=function() return "me" end,entity_coords=function(h)
        local p=if h=="vehicle-handle01" then car else here
        return true,p.x,p.y,p.z
    end},
    world_nav={BlipTracker={new=function() return {set_waypoint=function(_,x,y,z) gps={x,y,z} return true end,tick=noop,cleanup=noop,add_coord_blip=yes,remove_blip=noop} end},
        resolve_ground_z=function(x,y,z) return z,true end},
    npc_director={Director={new=function() return {tick=noop,cleanup=function() released=true end,
        spawn_async=function(self,opts,fn) fn("buddy") end} end}},
    vehicle_helpers={current_vehicle=function() return if driving then "vehicle-handle01" else nil end,
        is_engine_running=function() return motor end,repair=yes}}
local function require(name) return assert(modules[name],name) end
-- LIBRARIES
-- ENTRY
local function press(k)
    key=k tick(0.05) key=nil tick(0.05)
end
local function waitFor(seconds)
    for _=1,math.ceil(seconds*20) do tick(0.05) end
end
waitFor(11)
press("F6")
assert(ctx.open and focus)
press("accept")
assert(ctx.duty and rays==0 and ctx.open and not gps)
assert(stored.base.x==-7177.9 and stored.credits==255)
press("accept")
assert(not ctx.duty)
press("back")
local function allowed(i,duty) return Station.allowed(Station.zones[i],S,state,duty) end
assert(allowed(1,false) and allowed(2,false) and not allowed(3,true))
for _,zone in Station.zones do assert(Station.sector(zone)==zone) end
assert(not Station.sector({x=0,y=0,z=3}))
here=table.clone(stored.base)
door=true
waitFor(2)
assert(lookups==0 and locked and angle==0)
scenery=false
waitFor(2)
assert(not locked and angle==1)
here=Station.zones[5]
waitFor(1)
assert(locked and angle==0)
door=false
here=table.clone(stored.base)
waitFor(1)
press("F6") press("accept")
assert(ctx.duty and stored.base)
press("right") press("right")
press("accept")
assert(not ctx.open and ctx.job.id=="basic")
here=ctx.job.route[1].point waitFor(1.1)
assert(ctx.job.checked and ctx.job.candidate==2 and projections>0)
for _,step in ctx.job.route do here=step.point waitFor(step.hold+0.3) end
assert(not ctx.job and stored.cert.basic)
assert(allowed(3,true) and not allowed(3,false) and not allowed(4,true))
state.path="Engineer"
state.skills.Engineer=120
assert(allowed(4,true))
state.path="Pilot"
assert(not allowed(4,true))
state.cert.circuit=true
assert(allowed(4,true) and not allowed(4,false))
state.cert.circuit=nil
state.path="Soldier"
press("F6")
press("down") press("accept")
assert(not ctx.job and ctx.open and not w.pending)
press("right") press("right")
assert(ctx.tab==5)
occupied=true press("accept")
assert(not w.pending and not spawned)
occupied=false press("accept")
waitFor(0.3)
assert(w.asset and w.asset.v.id=="mesa" and stored.owned.mesa)
press("right") press("accept")
assert(assigned and w.buddy)
press("back")
here=Station.zones[5]
door=true locked=false angle=0.65
waitFor(1)
assert(locked and angle==0)
state.xp=1650 state.jobs=8
assert(allowed(4,true) and not allowed(5,true))
state.cert.command=true
assert(allowed(5,true) and not allowed(5,false))
waitFor(1)
assert(not locked and angle==1)
restore()
assert(not locked and angle==0.65)
print("PASS: Mile Zero migration, GPS, general entry, qualification and rank checks, access changes and restoration")
assert(not ctx.duty and not assigned and released and not w.asset)
assert(textCount>200)
print("PASS: integrated terminal, generator oval, Academy, blocked and successful delivery, personnel recognition and cleanup")

local east=Station.zones[6]
assert(Station.allowed(east,S,state,false))
here=east
driving=true
door=false
vise.native.handle_valid=function(h) return h==guard end
vise.memory={read=function() return buffer.fromstring(guard) end}
waitFor(2)
assert(w.riding and not ctx.duty and w.people[guard] and assigned and blocked and not hostile)
here={x=0,y=0,z=1,h=0}
waitFor(2)
assert(relation==1 and w.people[guard] and assigned and blocked)
restore()
assert(not w.people[guard] and not assigned and not blocked and relation==5)
driving=false
militaryModel=false
hostile=true
waitFor(2)
assert(not ctx.duty and not w.riding and w.people[guard] and blocked and not hostile and relation==1)
restore()
assert(relation==5 and not blocked and not assigned)
print("PASS: worldwide recognition by military group off duty, in vehicles and on foot, alliance restoration")
print("PASS: east checkpoint off-duty arrival by vehicle, hostile guard stand-down and departure cleanup")

assert(awareness>0)
here=table.clone(state.base)
ctx.duty=true
state.path="Pilot"
state.skills.Pilot=0
state.cert.circuit=nil
state.owned.trainer=nil
spawned=false
waitFor(0.1)
local before=state.credits
academy(false)
waitFor(0.4)
assert(ctx.job and ctx.job.id=="circuit" and w.asset.loan and w.asset.fuel==100,tostring(ctx.notice))
assert(not state.owned.trainer and state.credits==before)
assert(not ctx.job.launched)
local originalField=w.field
local flight={pos=here,driver=true,speed=65,airborne=true,assetPos=here}
function w:field(dt,action) flight.action=action return flight end
waitFor(0.1)
assert(ctx.job.launched)
for _,g in ctx.job.route do flight.pos=g.point waitFor(0.1) end
assert(ctx.job.choice and not state.cert.circuit)
press("F5")
assert(ctx.job.advanced)
for _,g in ctx.job.route do flight.pos=g.point waitFor(0.1) end
assert(ctx.job.advancedPassed and not state.cert.circuit)
flight.pos=state.base flight.speed=0 flight.airborne=false
waitFor(2.5)
assert(not ctx.job and state.cert.circuit and state.cert.planeAdvanced and state.skills.Pilot==560)
assert(state.best.plane and state.best.planeAdvanced)
w.field=originalField
print("PASS: blocked oval reroute, world markers, in-flight action and advanced credit on touchdown")
w:release()
assert(not w.asset)
print("PASS: military awareness suppression, full-fuel trainer loan, no permanent purchase")

driving=true
airborne=true
vise.input.pad_is_down=function(k) return key=="autopad" and k=="RB" end
vise.input.pad_just_pressed=function(k) return key=="autopad" and k=="R3" end
press("F9")
assert(w.autopilot.plane and w.autopilot.status=="LEVEL HOLD")
press("autopad")
assert(not w.autopilot.plane)
press("F6")
press("F9")
assert(ctx.open and not w.autopilot.plane)
press("back")
press("autopad")
assert(w.autopilot.plane)
vise.input.pad_axis=function(k) return if k=="LX" then 0.7 else 0 end
waitFor(0.1)
assert(not w.autopilot.plane)
print("PASS: F9, RB + R3, terminal input isolation and stick override")

vise.input.pad_is_down=function(k) return (key=="lb" and k=="LB") or (key=="rb" and k=="RB") end
vise.input.pad_just_pressed=function(k) return (key=="lb" or key=="rb") and k=="Y" end
local tab=ctx.tab
press("lb")
assert(not ctx.open)
press("rb")
assert(ctx.open and ctx.tab==tab)
press("tab_left")
assert(ctx.tab==tab)
press("rb")
assert(not ctx.open)
driving=false airborne=false
press("rb")
assert(not ctx.open)
press("lb")
assert(ctx.open)
print("PASS: vehicle RB terminal and D-pad tabs, LB only on foot")
