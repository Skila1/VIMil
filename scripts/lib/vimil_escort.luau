-- Join only after sustained flight. Aircraft and pilots are tracked separately.
local E={}
local fighter="0x6C0088BE0B1440A1" -- vise-validate: model-hash
local jets={
    [fighter]=true,
    ["0x719E595BD68E4625"]=true, -- vise-validate: model-hash
    ["0xC4B9356855245200"]=true, -- vise-validate: model-hash
    ["0xE083106878133705"]=true, -- vise-validate: model-hash
    ["0xA12D0ADFB58E0BC1"]=true, -- vise-validate: model-hash
}
function E.slot(p,side,speed)
    local back=70+math.clamp(speed*0.32,0,70)
    local right=side*(44+back*0.12)
    local c,s=math.cos(p.h),math.sin(p.h)
    return {x=p.x+c*right+s*back,y=p.y+s*right-c*back,
        z=p.z+math.max(14,44-speed*0.35)-math.clamp(math.sin(math.rad(p.pitch or 0))*back,-30,10),h=p.h}
end
function E.new(w,api,notify)
    local log=api.log or vise.log
    local call,valid,position=api.call,api.valid,api.position
    local self={wings={},enabled=true,crewHandles={},airtime=0}
    local crew=api.crew
    local model={model=fighter}
    local aviator="0x6CDD53B4F85A54FC" -- vise-validate: model-hash
    local none=string.rep(string.char(0),16)
    local function pilot(h) return call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h) end
    local function available(h,wing)
        if not h or h==w.riding or not api.same(h,fighter) then return false end
        local seat=pilot(h)
        return not valid(seat) or seat==wing.ped
    end
    local function retire(wing)
        local h=wing.h
        if not h and wing.at then
            h=api.find(wing.at,model)
            local here=if available(h,wing) then position(h) else nil
            if not here or api.distance(here,wing.at)>12 then return end
        end
        if not available(h,wing) then return end
        local b=buffer.create(16)
        buffer.writestring(b,0,h,16)
        call("VEHICLE::DELETE_VEHICLE","buf->",b)
        if api.same(h,fighter) then
            call("ENTITY::SET_ENTITY_INVINCIBLE","h,b->",h,false)
            call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,true,true,false)
            buffer.writestring(b,0,h,16)
            call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED","buf->",b)
        end
    end
    function self:clear()
        if self.active then
            for _,wing in self.wings do retire(wing) end
            crew:cleanup("delete")
            table.clear(self.crewHandles)
            call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",fighter)
            call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",aviator)
            log("VIMil | escort dismissed")
        end
        self.active,self.landed,self.count,self.airtime=nil,0,0,0
        self.lead,self.qualified,self.cancelled=nil,nil,nil
        self.wings={}
    end
    local function stage(p,side,dist)
        return {x=p.x+side*dist*math.cos(p.h)+dist*math.sin(p.h),
            y=p.y+side*dist*math.sin(p.h)-dist*math.cos(p.h),z=p.z+8,h=p.h}
    end
    local function recruit(wing,p)
        local at=stage(p,wing.side,15)
        if api.occupied(w.me,at,6) then return end
        wing.queued=true
        crew:spawn_async({model=aviator,x=at.x,y=at.y,z=at.z,heading=p.h,snap_ground=false,
            mission_entity=true,visible=false,block_non_temp_events=true,invincible=true,
            behavior="none",timeout_ms=4500,search_radius=10},function(ped,err)
            if not valid(ped) or ped==w.me or self.crewHandles[ped] then
                log("VIMil | escort pilot failed "..wing.side.." "..tostring(err))
                wing.failed=true
                return
            end
            wing.ped=ped
            self.crewHandles[ped]=true
            call("ENTITY::SET_ENTITY_VISIBLE","h,b->",ped,false)
            call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",ped,true)
            local group=call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",w.me)
            if group then call("PED::SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",ped,group) end
            log("VIMil | Navy pilot ready "..wing.side)
        end)
    end
    local function acquire(wing,p)
        if not wing.at then
            local at=stage(p,wing.side,23)
            if api.occupied(w.me,at,13) or api.find(at,model) then return end
            if call("VISE::_CREATE_VEHICLE","u64,v3,f32->i32",fighter,at.x,at.y,at.z,at.h)==1 then
                wing.at=at
                log(string.format("VIMil | escort requested %d at %.1f %.1f %.1f",wing.side,at.x,at.y,at.z))
            end
            return
        end
        local h=api.find(wing.at,model)
        if not available(h,wing) then return end
        for _,other in self.wings do if other.h==h then return end end
        local here=position(h)
        if not here or api.distance(here,wing.at)>12 then return end
        wing.h=h
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",h,true,true)
        call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,false,true,false)
        call("ENTITY::SET_ENTITY_INVINCIBLE","h,b->",h,true)
        call("ENTITY::SET_ENTITY_VISIBLE","h,b->",h,false)
        call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",wing.ped,false)
        call("PED::SET_PED_INTO_VEHICLE","h,h,i32->",wing.ped,h,-1)
        log("VIMil | escort aircraft acquired "..wing.side)
    end
    local function guide(wing,dt,target,vx,vy,vz,speed,pitch,bank,yaw)
        local h=wing.h
        if not available(h,wing) or not valid(wing.ped) or call("PED::IS_PED_DEAD_OR_DYING","h,b->b",wing.ped,true) then
            wing.failed=true
            return false
        end
        if pilot(h)~=wing.ped then
            wing.unseated=(wing.unseated or 0)+dt
            if wing.unseated>2 then wing.failed=true return false end
            if wing.unseated>(wing.nextSeat or 0.2) then
                wing.nextSeat=wing.unseated+0.4
                call("TASK::TASK_WARP_PED_INTO_VEHICLE","h,h,i32->",wing.ped,h,-1)
            end
            return false
        end
        wing.unseated=0
        wing.nextSeat=nil
        local at=position(h)
        if not at then return false end
        local gap=api.distance(target,at)
        if not wing.joined or gap>260 then
            call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,target.x,target.y,target.z,true,true,true,0)
            at=target
        end
        if not wing.joined then
            wing.joined=true
            for _,ent in {h,wing.ped} do
                call("ENTITY::SET_ENTITY_VISIBLE","h,b->",ent,true)
                call("ENTITY::SET_ENTITY_ALPHA","h,i32,b->",ent,255,false)
            end
            call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",h,true,true,false)
            call("VEHICLE::CONTROL_LANDING_GEAR","h,i32->",h,0)
            log("VIMil | pilot seated "..wing.side)
        end
        -- Fly a moving intercept point ahead of each rear slot. Correct drift
        -- with lead velocity so the two pilots keep separate lanes in turns.
        wing.order=(wing.order or 0)-dt
        if wing.order<=0 then
            wing.order=1.5
            call("TASK::TASK_PLANE_MISSION","h,h,h,h,v3,i32,f32,f32,f32,i32,v3,v3->",
                wing.ped,h,none,none,target.x+vx*3,target.y+vy*3,target.z+vz*3,
                4,math.max(50,speed),35,-1,0,0,0,0,0,0,0)
        end
        local k=math.min(1.9,85/math.max(gap,1))
        if pitch then call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,pitch,bank,yaw,2,true) end
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,vx+(target.x-at.x)*k,vy+(target.y-at.y)*k,vz+(target.z-at.z)*k)
        wing.gap=gap
        return true
    end
    function self:tick(dt)
        local h=w.riding
        if self.lead~=h then
            self:clear()
            self.lead=h
        end
        if not h or not self.enabled then return end
        if self.qualified==nil then
            local hash=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            if type(hash)~="string" then return end
            self.qualified=jets["0x"..hash:sub(3):upper()]==true
        end
        if not self.qualified then return end
        if pilot(h)~=w.me then
            self.airtime=0
            if self.active then self:clear() end
            return
        end
        local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or 0
        local air=call("ENTITY::IS_ENTITY_IN_AIR","h->b",h)==true
        if not air then
            self.airtime=0
            self.cancelled=false
            if self.active then
                self.landed+=dt
                if self.landed>1 then self:clear() notify("Escort released") end
            end
            return
        end
        self.landed=0
        if self.cancelled then return end
        if not self.active then
            if speed<30 or call("ENTITY::IS_ENTITY_IN_WATER","h->b",h) then self.airtime=0 return end
            self.airtime+=dt
            if self.airtime<1.5 then return end
            self.active=true
            self.age,self.report=0,0
            self.wings={{side=-1},{side=1}}
            for _,hash in {fighter,aviator} do call("STREAMING::REQUEST_MODEL","u64->",hash) end
            notify("Airborne / Navy escorts inbound")
        end
        self.age+=dt
        crew:tick(dt)
        if self.age>10 and self.count<2 or self.wings[1].failed or self.wings[2].failed then
            for _,wing in self.wings do
                log("VIMil | escort "..wing.side.." pilot="..tostring(wing.ped~=nil).." jet="..tostring(wing.h~=nil).." joined="..tostring(wing.joined==true))
            end
            self:clear()
            self.lead,self.cancelled=h,true
            notify("Escort unavailable / Toggle in Service to retry")
            return
        end
        if not call("STREAMING::HAS_MODEL_LOADED","u64->b",fighter) or not call("STREAMING::HAS_MODEL_LOADED","u64->b",aviator) then return end
        local p=position(h)
        if not p then return end
        local vx,vy,vz=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",h,-1)
        if not vx then return end
        local pitch,bank,yaw=call("ENTITY::GET_ENTITY_ROTATION","h,i32->v3",h,2)
        local count=0
        for _,wing in self.wings do
            if not wing.queued then recruit(wing,p) end
            if not valid(wing.ped) then continue end
            if not wing.h then acquire(wing,p) end
            if wing.h and guide(wing,dt,E.slot(p,wing.side,speed),vx,vy,vz,speed,pitch,bank,yaw) then count+=1 end
        end
        if count~=self.count then
            self.count=count
            log("VIMil | piloted escorts "..count.."/2")
            if count==2 then notify("Navy flight / Both pilots in formation") end
        end
        self.report-=dt
        if count==2 and self.report<=0 then
            self.report=5
            log(string.format("VIMil | formation error left %.1fm right %.1fm",self.wings[1].gap,self.wings[2].gap))
        end
    end
    return self
end
return E
