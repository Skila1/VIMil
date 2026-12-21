-- Synthetic host, no game process or storage required.
local function noop() end
local function yes() return true end
local function no() return false end
local key,focus,tick,hud,restore,stored
local occupied,spawned,motor,driving=false,false,false,false
local here={x=0,y=0,z=1,h=0}
local car={}
local assigned=false
local released=false
local textCount=0
local function native(n,sig,h,...)
    if n=="ENTITY::GET_ENTITY_FORWARD_VECTOR" then return 0,1,0 end
    if n=="ENTITY::IS_ENTITY_IN_WATER" or n=="PED::IS_PED_DEAD_OR_DYING" then return false end
    if n=="CAMERA::IS_SCREEN_FADED_IN" or n=="STREAMING::HAS_MODEL_LOADED" then return true end
    if n=="VEHICLE::GET_CLOSEST_VEHICLE" then return if spawned then "vehicle-handle01" else nil end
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
    if n=="PED::GET_PED_RELATIONSHIP_GROUP_HASH" then return if h=="me" or assigned then 10 else 20 end
    if n=="PED::SET_PED_RELATIONSHIP_GROUP_HASH" then assigned=(...)==10 end
    if n=="VEHICLE::SET_VEHICLE_ENGINE_ON" then motor=(...) end
    return nil
end
local vise={log=function(line) assert(not line:find("tick error"),line) end,
    storage={get=function() return stored end,set=function(k,v) assert(k=="service_v1") stored=v end},
    on_tick=function(f) tick=f end,on_unload=noop,events={on=function(k,f) restore=f end},
    native={available=yes,call=native},
    input={pad_is_down=no,pad_just_pressed=no,just_pressed=function(k) return k==key end}}
local ui={busy=function() return focus~=nil end,register=noop,hud=function(f) hud=f end,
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
local modules={ui_kit=ui,vise_helpers={entity_exists=function(h) return h=="me" or h=="vehicle-handle01" or h=="buddy" end,
    player_ped=function() return "me" end,entity_coords=function(h)
        local p=if h=="vehicle-handle01" then car else here
        return true,p.x,p.y,p.z
    end},
    world_nav={BlipTracker={new=function() return {tick=noop,cleanup=noop,add_coord_blip=yes,remove_blip=noop} end},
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
assert(ctx.duty and stored.base)
press("right") press("right")
press("accept")
assert(not ctx.open and ctx.job.id=="basic")
for _,step in ctx.job.route do here=step.point waitFor(step.hold+0.3) end
assert(not ctx.job and stored.cert.basic)
press("F6")
press("down") press("accept")
assert(ctx.sim)
waitFor(1)
press("back")
assert(not ctx.sim and ctx.open)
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
restore()
assert(not ctx.duty and not assigned and released and not w.asset)
assert(textCount>200)
print("PASS: integrated terminal, basic course, simulator, blocked and successful delivery, personnel recognition and cleanup")
