-- VISE adapter. Only session-local handles live here.
local H=require("vise_helpers")
local Nav=require("world_nav")
local Vehicles=require("vehicle_helpers")
local NPC=require("npc_director")
local W={}
local military=0xAD7B8C13
local player=0x6F0783F5
local models={
    ["0xD69B14668E2B5676"]="Coast Guard", -- vise-validate: model-hash
    ["0x7836282484C64B0B"]="Coast Guard", -- vise-validate: model-hash
    ["0xEE7356B24682FB94"]="Coast Guard", -- vise-validate: model-hash
    ["0x9840711075AE2DD8"]="Coast Guard", -- vise-validate: model-hash
    ["0xE4FC08F0EA154ED0"]="Coast Guard", -- vise-validate: model-hash
    ["0x3FDCA8BFD9F800AE"]="Security detail", -- vise-validate: model-hash
    ["0x4A7B7AF98F05BE42"]="Base personnel", -- vise-validate: model-hash
    ["0x6CDD53B4F85A54FC"]="Flight crew", -- vise-validate: model-hash
    ["0x259E5332EA9FC78A"]="Duty officer", -- vise-validate: model-hash
    ["0x7C1609848CA49D85"]="Coast Guard", -- vise-validate: model-hash
    ["0x12CD96FF8452592A"]="Coast Guard", -- vise-validate: model-hash
    ["0xBE4BEFBBA7BE8A4D"]="Coast Guard", -- vise-validate: model-hash
}
local function call(name,sig,...)
    local ok,a,b,c=pcall(vise.native.call,name,sig,...)
    if ok then return a,b,c end
    return nil
end
local function valid(h) return type(h)=="string" and H.entity_exists(h) end
local function position(h)
    if not valid(h) then return nil end
    local ok,x,y,z=H.entity_coords(h)
    if not ok then return nil end
    local fx,fy,fz=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",h)
    return {x=x,y=y,z=z,pitch=math.deg(math.asin(math.clamp(fz or 0,-1,1))),h=if fx and fy then math.atan2(-fx,fy) else 0}
end
local function occupied(me,p,r)
    return call("MISC::IS_POSITION_OCCUPIED","v3,f32,b,b,b,b,b,h,b->b",p.x,p.y,p.z,r,false,true,true,false,false,me,false)~=false
end
local function same(h,hash)
    if not valid(h) then return false end
    local m=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    return type(m)=="string" and string.lower(m)==string.lower(hash)
end
local function releaseModel(pending)
    if pending then call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",pending.v.model) end
end
function W.new(s,t,record,notify,save)
    local self={nav=Nav.BlipTracker.new(),cast=NPC.Director.new(),people={},scan=0,radio=0}
    local pedBuf=buffer.create(16)
    local vehicleList=buffer.create(8)
    local rayHit,rayPoint,rayNormal,rayEntity=buffer.create(16),buffer.create(16),buffer.create(16),buffer.create(16)
    local function findSpawn(p,v)
        -- Query the actual fuselage at the fixed spawn point; aircraft can be
        -- absent from both the road-vehicle filter and the nearby list.
        local ray=call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE",
            "v3,v3,i32,h,i32->i32",p.x,p.y,p.z+7,p.x,p.y,p.z-11,-1,self.riding or self.me,4)
        if ray and ray~=0 then
            buffer.fill(rayHit,0,0)
            buffer.fill(rayEntity,0,0)
            local status=call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->i32",ray,rayHit,rayPoint,rayNormal,rayEntity,false)
            if status==2 and buffer.readi32(rayHit,0)~=0 then
                local h=buffer.tostring(rayEntity)
                if h~=self.riding and valid(h) and call("ENTITY::GET_ENTITY_TYPE","h->u32",h)==2 and same(h,v.model) then return h end
            end
        end
        if not vise.memory or not vise.memory.read then return nil end
        -- Plane classes can be excluded from the closest-vehicle filter.
        buffer.fill(vehicleList,0,0)
        call("PED::GET_PED_NEARBY_VEHICLES","h,buf->",self.me,vehicleList)
        local addr=buffer.readu32(vehicleList,0)+buffer.readu32(vehicleList,4)*4294967296
        if addr<65536 then return nil end
        local data=vise.memory.read(addr,1024) or vise.memory.read(addr,256)
        if not data then return nil end
        for i=0,buffer.len(data)-16,8 do
            local h=buffer.readstring(data,i,16)
            if h~=self.riding and vise.native.handle_valid(h) and valid(h) and call("ENTITY::GET_ENTITY_TYPE","h->u32",h)==2 and same(h,v.model) then
                local at=position(h)
                if at and t.distance(at,p)<12 then return h end
            end
        end
        return nil
    end
    local attackKeys={}
    if vise.joaat then
        for _,key in {"input_veh_fly_attack","input_veh_attack","input_veh_attack2"} do
            table.insert(attackKeys,vise.joaat(key))
        end
    end
    local function shooting()
        if call("PED::IS_PED_SHOOTING","h->b",self.me) then return true end
        for _,key in attackKeys do
            if call("PAD::IS_CONTROL_PRESSED","i32,u32->b",0,key) then return true end
        end
        return false
    end
    local function fireTarget(plane,p)
        local function usable(h)
            return valid(h) and h~=plane and h~=self.me and not self.people[h]
        end
        local idx=call("PLAYER::GET_PLAYER_INDEX","->i32") or 0
        for _,name in {"PLAYER::GET_PLAYER_TARGET_ENTITY","PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT"} do
            buffer.fill(rayEntity,0,0)
            if call(name,"i32,buf->b",idx,rayEntity) then
                local h=buffer.tostring(rayEntity)
                if usable(h) then return h end
            end
        end
        local current=call("PED::GET_CURRENT_TARGET_FOR_PED","h->h",self.me)
        if usable(current) then return current end
        local x,y,z=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",plane)
        if not x then return nil end
        local ray=call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE",
            "v3,v3,i32,h,i32->i32",p.x,p.y,p.z,p.x+x*850,p.y+y*850,p.z+z*850,-1,plane,4)
        if not ray or ray==0 then return nil end
        buffer.fill(rayEntity,0,0)
        buffer.fill(rayHit,0,0)
        if call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->i32",ray,rayHit,rayPoint,rayNormal,rayEntity,false)==2 and buffer.readi32(rayHit,0)~=0 then
            local h=buffer.tostring(rayEntity)
            if usable(h) then return h end
        end
        return nil
    end
    local function protect(h,allow,group)
        local ok=pcall(vise.native.call,"ENTITY::SET_ENTITY_CAN_BE_DAMAGED_BY_RELATIONSHIP_GROUP","h,b,u32->",h,allow,group)
        return ok
    end
    self.autopilot=require("vimil_autopilot").new(self,call,position,notify)
    self.jet=require("vimil_jet").new(self,{call=call,valid=valid,position=position,
        hash=vise.joaat,log=vise.log,isJet=function(h)
            local aircraft=require("vimil_escort")
            local hash=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            return aircraft.isJet(hash),aircraft.large(hash)
        end},notify)
    self.escort=require("vimil_escort").new(self,{call=call,valid=valid,same=same,position=position,
        shooting=shooting,target=fireTarget,protect=protect,
        crew=NPC.Director.new(),occupied=occupied,find=findSpawn,distance=t.distance},notify)
    self.lift=require("vimil_lift").new(self,{log=vise.log,call=call,valid=valid,same=same,position=position,
        point=t.point,distance=t.distance},notify)
    self.column=require("vimil_column").new(self,{call=call,valid=valid,same=same,position=position,
        point=t.point,distance=t.distance,find=findSpawn,occupied=occupied,ground=Nav.resolve_ground_z,
        crew=NPC.Director.new(),military=military,player=player,protect=protect},notify)
    function self:sample()
        local h=H.player_ped()
        local p=position(h)
        if not p then return false end
        self.me,self.pos=h,p
        self.riding=Vehicles.current_vehicle(h)
        if not valid(self.riding) then self.riding=nil end
        self.dead=call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true)==true
        return true
    end
    function self:atBase()
        return self.pos and t.distance(record.base,self.pos)<=150 and math.abs(self.pos.z-record.base.z)<24
            and not call("ENTITY::IS_ENTITY_IN_AIR","h->b",self.me)
            and not call("ENTITY::IS_ENTITY_IN_WATER","h->b",self.me)
    end
    function self:mark(p)
        if self.pin then self.nav:remove_blip(self.pin) self.pin=nil end
        if p then self.pin=self.nav:add_coord_blip(p.x,p.y,p.z) end
    end
    function self:route(p)
        if p then self.nav:set_waypoint(p.x,p.y,p.z,0) end
    end
    function self:release()
        local a=self.asset
        if a and not a.external and #a.h==16 and same(a.h,a.v.model) then
            local b=buffer.create(16)
            buffer.writestring(b,0,a.h,16)
            call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED","buf->",b)
        end
        self.asset=nil
        self.startLesson=nil
        releaseModel(self.pending)
        self.pending=nil
    end
    function self:useParked(v,id)
        local h=self.riding
        if not same(h,v.model) or call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h)~=self.me
            or call("ENTITY::IS_ENTITY_IN_AIR","h->b",h) then return false end
        self.asset={v=v,h=h,fuel=100,loan=id,external=true}
        return true
    end
    function self:issue(v,lesson)
        if self.pending then notify("A delivery is already pending.") return end
        if self.riding or (not lesson and not self:atBase()) or call("ENTITY::IS_ENTITY_IN_WATER","h->b",self.me)
            or call("ENTITY::IS_ENTITY_IN_AIR","h->b",self.me) then notify("Stand on dry pavement facing a clear area.") return end
        local reason=if lesson then s.jobLock(record,lesson,v) else s.fleetLock(record,v)
        if reason then notify(reason) return end
        local p=t.point(self.pos,0,if v.air then 24 else 10)
        p.h=self.pos.h
        local z,hit=Nav.resolve_ground_z(p.x,p.y,p.z,p.z)
        if not hit or math.abs(z-p.z)>3 then notify("Choose a flatter stretch of ground.") return end
        local water=buffer.create(16)
        if call("WATER::GET_WATER_HEIGHT_NO_WAVES","v3,buf->b",p.x,p.y,z+3,water)
            and buffer.readf32(water,0)>=z-0.15 then
            notify("Delivery point is underwater. Face dry pavement.") return
        end
        p.z=z+0.4
        if occupied(self.me,p,if v.air then 12 else 5) or findSpawn(p,v) then
            notify("Delivery area blocked. Face open pavement.") return
        end
        call("STREAMING::REQUEST_MODEL","u64->",v.model)
        self.pending={v=v,p=p,age=0,lesson=lesson}
        notify("Request sent for "..v.name)
    end
    function self:delivery(dt)
        local q=self.pending
        if not q then return end
        q.age+=dt
        local p,v=q.p,q.v
        if q.age>10 or t.distance(self.pos,p)>65 then
            releaseModel(q) self.pending=nil
            notify("Delivery unconfirmed. No credits spent.") return
        end
        if not q.sent then
            if not call("STREAMING::HAS_MODEL_LOADED","u64->b",v.model) then return end
            if occupied(self.me,p,if v.air then 12 else 5) or findSpawn(p,v) then
                releaseModel(q) self.pending=nil notify("Delivery area no longer clear.") return
            end
            q.sent=call("VISE::_CREATE_VEHICLE","u64,v3,f32->i32",v.model,p.x,p.y,p.z,p.h)==1
            return
        end
        q.poll=(q.poll or 0)-dt
        if q.poll>0 then return end
        q.poll=0.1
        local h=findSpawn(p,v)
        if not h or valid(call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h)) then return end
        local here=position(h)
        if not here or t.distance(p,here)>10 then return end
        self:release()
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",h,true,true)
        call("ENTITY::SET_ENTITY_VISIBLE","h,b->",h,true)
        call("ENTITY::SET_ENTITY_ALPHA","h,i32,b->",h,255,false)
        call("VEHICLE::SET_VEHICLE_DOORS_LOCKED","h,i32->",h,1)
        call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",h,false,true,false)
        self.asset={h=h,v=v,fuel=if v.air and not q.lesson then 35 else 100,loan=q.lesson}
        if q.lesson then
            self.startLesson=q.lesson
            return
        end
        if not record.owned[v.id] then
            record.credits-=v.cost
            record.owned[v.id]=true
            save()
        end
        notify(v.name.." delivered. Ownership recorded.")
    end
    function self:park()
        local a=self.asset
        if not a or not same(a.h,a.v.model) then notify("No issued vehicle nearby.") return end
        local p=position(a.h)
        if not p or t.distance(self.pos,p)>18 or (call("ENTITY::GET_ENTITY_SPEED","h->f32",a.h) or 100)>1 then
            notify("Stop beside your issued vehicle.") return
        end
        local driver=call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",a.h)
        if valid(driver) and driver~=self.me then notify("Vehicle occupied.") return end
        call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",a.h,false,true,false)
        notify("Shutdown requested. Exit to begin service.")
    end
    -- VISE exposes a ped-pair getter but no group-pair getter. Sample the
    -- first actual military/player pair before changing either affiliation.
    local baseline=nil
    local function alliance(h,source,target)
        if baseline~=nil or source~=military or target~=player then return end
        local old=call("PED::GET_RELATIONSHIP_BETWEEN_PEDS","h,h->i32",h,self.me)
        if type(old)~="number" or old<0 or old>5 then return end
        if H.set_relationship_between_groups(1,military,player) then
            baseline=old
            self.refresh=3
            vise.log("VIMil | global MILITARY to PLAYER respect requested, prior "..old)
        end
    end
    local function friendly(h,role,owned)
        if h==self.me or self.people[h] or not valid(h) then return end
        local original=call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)
        local group=call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",self.me)
        alliance(h,original,group)
        if original and group and original~=group then
            call("PED::SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,group)
        end
        if call("PED::IS_PED_IN_COMBAT","h,h->b",h,self.me) then
            call("TASK::CLEAR_PED_TASKS","h,b->",h,true)
        end
        self.people[h]={original=original,group=group,role=role,owned=owned}
    end
    local function standDownGuard(h,a)
        if a.blocked and valid(h) then
            call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,false)
            a.blocked=nil
        end
    end
    local function restore(h,a)
        standDownGuard(h,a)
        if valid(h) and a.original and a.group~=a.original and call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)==a.group then
            call("PED::SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,a.original)
        end
        if a.order and valid(h) then call("TASK::CLEAR_PED_TASKS","h,b->",h,true) end
    end
    function self:muster()
        if self.recruiting or valid(self.buddy) then notify("A teammate is already assigned.") return end
        if not self:atBase() or self.riding then notify("Muster on foot near HQ.") return end
        local point=t.point(self.pos,2,4)
        if occupied(self.me,point,1.5) then notify("Clear the muster point ahead.") return end
        self.recruiting=true
        local model=if record.path=="Pilot" then "0x6CDD53B4F85A54FC" else "0x3FDCA8BFD9F800AE" -- vise-validate: model-hash
        self.cast:spawn_async({model=model,x=point.x,y=point.y,z=point.z,heading=self.pos.h+math.pi,
            snap_ground=true,visible=true,mission_entity=true,behavior="none"},function(h)
            self.recruiting=false
            if not valid(h) then notify("Muster failed. Try open ground.") return end
            self.buddy=h
            friendly(h,"Assigned teammate",true)
            notify("Teammate ready. Use Personnel for orders.")
        end)
    end
    function self:order(mode)
        local h=self.near or self.buddy
        local a=h and self.people[h]
        if not a or not valid(h) then notify("Approach military personnel or muster a teammate.") return end
        local rank,title=s.rank(record)
        if mode=="brief" then
            notify(a.role.." / "..title..", "..(if a.order then "current orders: "..a.order else "standing by."))
            return
        end
        if not a.owned and rank<3 then notify("Corporal rank required for local orders.") return end
        if mode=="dismiss" then
            restore(h,a)
            if a.owned then self.cast:release(h) self.buddy=nil end
            self.people[h]=nil
            self.near=nil
        else
            a.order=mode
            a.seconds=0
            if mode=="follow" then
                call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",h,self.me,30000,3,2)
            elseif mode=="hold" then
                call("TASK::TASK_STAND_STILL","h,i32->",h,60000)
            elseif mode=="patrol" then
                call("TASK::TASK_WANDER_STANDARD","h,f32,i32->",h,1,0)
            end
        end
        notify(a.role.." / "..title..", acknowledged: "..mode)
    end
    local nearby=buffer.create(8)
    local function militaryPersonnel(p)
        if not vise.memory or not vise.memory.read then return end
        buffer.fill(nearby,0,0)
        call("PED::GET_PED_NEARBY_PEDS","h,buf,i32->",self.me,nearby,-1)
        local addr=buffer.readu32(nearby,0)+buffer.readu32(nearby,4)*4294967296
        if addr<65536 then return end
        local data=vise.memory.read(addr,1024) or vise.memory.read(addr,256)
        if not data then return end
        local seen={}
        for i=0,buffer.len(data)-16,8 do
            local h=buffer.readstring(data,i,16)
            if h==self.me or seen[h] or self.people[h] or self.escort.crewHandles[h] or self.column.members[h] or not vise.native.handle_valid(h) then continue end
            seen[h]=true
            if not valid(h) or call("ENTITY::GET_ENTITY_TYPE","h->u32",h)~=1 then continue end
            if self.column.active then self.column:observe(h) end
            local m=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            local role=if type(m)=="string" then models["0x"..m:sub(3):upper()] else nil
            if not role and call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)==military then
                role="Military personnel"
            end
            if not role then continue end
            local at=position(h)
            if at and t.distance(p,at)<250 and not call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true) then
                friendly(h,role,false)
            end
        end
        return true
    end
    function self:personnel(dt)
        self.scan-=dt
        self.radio-=dt
        if self.scan>0 then return end
        self.scan=0.4
        if baseline~=nil then
            self.refresh-=self.scan
            if self.refresh<=0 then
                H.set_relationship_between_groups(1,military,player)
                self.refresh=3
            end
        end
        local p=self.pos
        if not militaryPersonnel(p) then
            for i=1,6 do
                local dx,dy=math.sin(i*math.pi/3)*4,math.cos(i*math.pi/3)*4
                buffer.fill(pedBuf,0,0)
                if call("PED::GET_CLOSEST_PED","v3,f32,b,b,buf,b,b,b,b->b",p.x+dx,p.y+dy,p.z,3.9,true,true,pedBuf,false,false,false,false) then
                    local h=buffer.tostring(pedBuf)
                    if valid(h) and h~=self.me and not self.people[h] and not self.column.members[h] then
                        local m=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
                        local role=if type(m)=="string" then models["0x"..string.upper(string.sub(m,3))] else nil
                        if role then friendly(h,role,false) end
                    end
                end
            end
        end
        self.near=nil
        local best=8
        local total,hostile=0,0
        for h,a in self.people do
            local at=position(h)
            local distance=if at then t.distance(p,at) else math.huge
            if not at or call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true) or (distance>300 and not a.owned) then
                restore(h,a)
                self.people[h]=nil
                if h==self.buddy then self.buddy=nil end
            else
                do
                    total+=1
                    if a.group and call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",h)~=a.group then
                        call("PED::SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,a.group)
                    end
                    -- Only military personnel. Leave civilian, police and mission HUDs alone.
                    local suspicion=call("PLAYER::_GET_SUSPICION_LEVEL_OF_PED","h->f32",h)
                    if not a.calm or (suspicion and suspicion>0) then
                        call("PED::_SET_ENEMY_AWARENESS_LEVEL","h,i32->",h,0)
                        call("PED::_SET_ENEMY_ALERT_LEVEL","h,i32->",h,0)
                        call("PED::SET_PED_ALERTNESS","h,i32->",h,0)
                        if suspicion and suspicion>0 and not a.blocked then
                            call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true)
                            a.blocked=true
                            vise.log(string.format("VIMil | military suspicion %.2f, suppressing",suspicion))
                        end
                        a.calm=true
                    end
                    if call("PED::IS_PED_IN_COMBAT","h,h->b",h,self.me) then
                        hostile+=1
                        if not a.blocked then
                            call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true)
                            a.blocked=true
                        end
                        if not a.retry or a.retry<=0 then
                            call("TASK::CLEAR_PED_TASKS_IMMEDIATELY","h,b,b->",h,false,false)
                            if not a.order and not Vehicles.current_vehicle(h) then
                                call("TASK::TASK_STAND_STILL","h,i32->",h,4000)
                            end
                            a.retry=1.2
                        end
                    end
                    if a.retry then a.retry-=self.scan end
                end
                if distance<best then self.near=h best=distance end
                if a.order then a.seconds=(a.seconds or 0)+self.scan end
                if a.order=="hold" and a.seconds>=60 then a.order=nil end
                if a.order=="follow" and distance>6 and not self.riding and a.seconds>2 then
                    a.seconds=0
                    call("TASK::TASK_GO_TO_ENTITY","h,h,i32,f32,f32->",h,self.me,30000,3,2)
                end
            end
        end
        self.reportDelay=(self.reportDelay or 0)-self.scan
        if (self.guardCount~=total or self.threats~=hostile) and (self.reportDelay<=0 or hostile==0) then
            self.reportDelay=2
            vise.log("VIMil | global personnel "..total.." targeting player "..hostile)
            self.guardCount,self.threats=total,hostile
        end
        if self.near and self.radio<=0 then
            local rank,title=s.rank(record)
            local a=self.people[self.near]
            if not a.met then
                a.met=true self.radio=12
                notify(a.role.." / "..(if rank>=6 then "Officer on deck. " else "Welcome, ")..title..".")
            end
        end
    end
    -- Survey a single segment per tick after the generator apron streams in.
    local hit,point,normal,entity=buffer.create(16),buffer.create(16),buffer.create(16),buffer.create(16)
    local function ray(a,b,z,endZ)
        local id=call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE",
            "v3,v3,i32,h,i32->i32",a.x,a.y,z,b.x,b.y,endZ,-1,self.me,4)
        if not id or id==0 then return nil end
        buffer.fill(hit,0,0)
        if call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->i32",id,hit,point,normal,entity,false)~=2 then return nil end
        if buffer.readi32(hit,0)==0 then return false end
        return buffer.readf32(point,8)
    end
    local radii={10,8,12,7,14,16,18,20}
    function self:survey(j)
        local start=j.route[1].point
        j.distance=t.distance(self.pos,start)
        if j.distance>48 then
            j.prompt="Approach the generator apron"
            return
        end
        j.prompt="Checking the track for obstructions"
        local i=j.segment or 1
        local a,b=j.route[i].point,j.route[i+1].point
        local z=ray(a,a,7,1)
        if not z or math.abs(z-3.6)>0.9 or ray(a,b,z+0.45,z+0.45)~=false or ray(a,b,z+1.35,z+1.35)~=false then
            j.candidate=(j.candidate or 1)+1
            if not radii[j.candidate] then
                vise.log("VIMil | generator oval obstructed at "..i)
                return "blocked"
            end
            j.route=t.route("basic",j.base,radii[j.candidate])
            j.segment=1
            return
        end
        a.z=z+0.1
        j.segment=i+1
        if j.segment==#j.route then
            j.route[j.segment].point.z=start.z
            j.checked=true
            vise.log("VIMil | generator oval clear, radius "..radii[j.candidate or 1])
        end
    end
    function self:field(dt,action)
        self.nav:tick()
        self.cast:tick(dt)
        self:delivery(dt)
        local a=self.asset
        if a and not same(a.h,a.v.model) then self.asset=nil a=nil notify("Vehicle no longer available.") end
        local h=a and a.h
        local driver=h and self.riding==h and call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h)==self.me
        local point=h and position(h)
        local engine=h and Vehicles.is_engine_running(h)
        local speed=if h then call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or 0 else 0
        if a and a.v.air and engine and driver then
            a.fuel=math.max(0,a.fuel-dt*(if speed>12 then 0.12 else 0.025))
        end
        local teammate=position(self.buddy)
        return {pos=self.pos,riding=self.riding,driver=driver,speed=speed,engine=engine,
            moving=speed>0.8,airborne=h and call("ENTITY::IS_ENTITY_IN_AIR","h->b",h)==true,
            team=teammate and t.distance(self.pos,teammate)<15,
            assetPos=point,pitch=point and point.pitch,action=action,fuel=a and a.fuel}
    end
    function self:serviceable()
        local a=self.asset
        if not a or not valid(a.h) or Vehicles.is_engine_running(a.h) then return false end
        local p=position(a.h)
        return p and t.distance(self.pos,p)<16 and (call("ENTITY::GET_ENTITY_SPEED","h->f32",a.h) or 100)<0.8
    end
    function self:repair()
        return self.asset and Vehicles.repair(self.asset.h,true,false)
    end
    function self:cleanup(keepAlliance)
        self.lift:drop()
        self.column:clear()
        if not keepAlliance then self.jet:stop() self.autopilot:stop() self.escort:clear() end
        if not keepAlliance and baseline~=nil then
            H.set_relationship_between_groups(baseline,military,player)
            baseline=nil
        end
        self.scan=0
        self:release()
        for h,a in self.people do restore(h,a) end
        table.clear(self.people)
        self.buddy,self.near,self.recruiting,self.pin=nil,nil,false,nil
        self.nav:cleanup()
        self.cast:cleanup("release")
    end
    return self
end
return W
