-- Air escort. Use the takeoff roll rather than a fixed runway coordinate.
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
    local self={wings={},enabled=true}
    local model={model=fighter}
    local function pilot(h) return call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h) end
    local function owns(h)
        return h and h~=w.riding and api.same(h,fighter) and not valid(pilot(h))
    end
    local function retire(h)
        if not owns(h) then return end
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
        for _,wing in self.wings do
            if wing.h then retire(wing.h)
            elseif wing.at then
                local h=api.find(wing.at,model)
                local at=if owns(h) then position(h) else nil
                if at and api.distance(at,wing.at)<12 then retire(h) end
            end
        end
        if self.requested then call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",fighter) end
        if self.active then log("VIMil | escort dismissed") end
        self.active,self.requested,self.air,self.landed,self.count=nil,nil,nil,0,0
        self.lead,self.qualified,self.cancelled=nil,nil,nil
        self.wings={}
    end
    local function spawn(wing,target)
        if not wing.at then
            -- Require a clear slot before queuing. Never adopt the lead or an existing jet.
            if api.occupied(w.me,target,16) or api.find(target,model) then return end
            if call("VISE::_CREATE_VEHICLE","u64,v3,f32->i32",fighter,target.x,target.y,target.z,target.h)==1 then
                wing.at=target
                log("VIMil | escort requested side "..wing.side)
            end
            return
        end
        local h=api.find(wing.at,model)
        if not owns(h) then return end
        for _,other in self.wings do if h==other.h then return end end
        local here=position(h)
        if not here or api.distance(here,wing.at)>12 then return end
        wing.h=h
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",h,true,true)
        call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,false,true,false)
        call("ENTITY::SET_ENTITY_INVINCIBLE","h,b->",h,true)
        call("ENTITY::SET_ENTITY_VISIBLE","h,b->",h,true)
        call("ENTITY::SET_ENTITY_ALPHA","h,i32,b->",h,255,false)
        call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",h,true,true,false)
        call("VEHICLE::CONTROL_LANDING_GEAR","h,i32->",h,0)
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
            if self.active then self:clear() end
            return
        end
        local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or 0
        local air=call("ENTITY::IS_ENTITY_IN_AIR","h->b",h)
        if air==nil then return end
        if self.cancelled then
            if not air and speed<5 then self.cancelled=false end
            return
        end
        if not self.active then
            if speed<14 or call("ENTITY::IS_ENTITY_IN_WATER","h->b",h) then return end
            self.active=true
            self.requested=true
            self.age=0
            self.wings={{side=-1},{side=1}}
            call("STREAMING::REQUEST_MODEL","u64->",fighter)
            notify("Flight lead / Two escorts inbound")
        end
        self.age+=dt
        if air then self.air=true end
        self.landed=if not air and (self.air or speed<5) then self.landed+dt else 0
        if self.landed>2 or (self.age>10 and self.count==0) then
            local reason=if self.landed>2 then "Escort released" else "Escort unavailable. Retry from a stop."
            self:clear()
            self.lead=h
            self.cancelled=true
            notify(reason)
            return
        end
        if not call("STREAMING::HAS_MODEL_LOADED","u64->b",fighter) then return end
        local p=position(h)
        if not p then return end
        local vx,vy,vz=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",h,-1)
        if not vx then return end
        local pitch,bank,yaw=call("ENTITY::GET_ENTITY_ROTATION","h,i32->v3",h,2)
        local count=0
        for _,wing in self.wings do
            local target=E.slot(p,wing.side,speed)
            if not wing.h and self.age<=10 then
                wing.poll=(wing.poll or 0)-dt
                if wing.poll<=0 then
                    wing.poll=0.1
                    spawn(wing,target)
                end
            end
            if not wing.h then continue end
            if not owns(wing.h) then
                wing.h=nil
                wing.at=nil
                continue
            end
            local at=position(wing.h)
            if not at then continue end
            count+=1
            local gap=api.distance(target,at)
            -- Lead velocity plus bounded correction lets the wing trail through turns.
            if gap>260 then
                call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",wing.h,target.x,target.y,target.z,true,true,true,0)
                at=target
            end
            local k=math.min(1.9,85/math.max(gap,1))
            if pitch then call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",wing.h,pitch,bank,yaw,2,true) end
            call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",wing.h,vx+(target.x-at.x)*k,vy+(target.y-at.y)*k,vz+(target.z-at.z)*k)
        end
        if count~=self.count then
            self.count=count
            log("VIMil | escort jets tracking "..count.."/2")
            if count==2 then notify("Escort / Left and right in formation") end
        end
    end
    return self
end
return E
