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
function E.large(hash)
    local key=type(hash)=="string" and "0x"..hash:sub(3):upper()
    return key=="0x719E595BD68E4625" or key=="0xC4B9356855245200" -- vise-validate: model-hash
        or key=="0x36D5B35F2DB4DECF" -- vise-validate: model-hash
end
function E.isJet(hash)
    return type(hash)=="string" and jets["0x"..hash:sub(3):upper()]==true
end
function E.slot(p,side,speed)
    local back=70+math.clamp(speed*0.32,0,70)
    local right=side*(44+back*0.12)
    local c,s=math.cos(p.h),math.sin(p.h)
    return {x=p.x+c*right+s*back,y=p.y+s*right-c*back,
        -- Pitch used to push the slot down as the lead pulled up (and vice
        -- versa). Use altitude from the same delayed frame as heading.
        z=p.z+math.max(14,44-speed*0.35),h=p.h}
end
-- A shot is withheld if a friendly is in the firing corridor or near the impact.
function E.clearLane(from,to,friend)
    local dx,dy,dz=to.x-from.x,to.y-from.y,to.z-from.z
    local length=dx*dx+dy*dy+dz*dz
    if length<90^2 or length>950^2 then return false end
    local x,y,z=friend.x-from.x,friend.y-from.y,friend.z-from.z
    local u=math.clamp((x*dx+y*dy+z*dz)/length,0,1)
    return (x-u*dx)^2+(y-u*dy)^2+(z-u*dz)^2>38^2 and (x-dx)^2+(y-dy)^2+(z-dz)^2>95^2
end
local function angle(a,b,f)
    if not a then return b end
    return a+math.atan2(math.sin(b-a),math.cos(b-a))*f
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
    local function filter(h,allow)
        if not self.group or not valid(h) then return false end
        return api.protect(h,allow,self.group)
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
            filter(h,true)
            call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,true,true,false)
            buffer.writestring(b,0,h,16)
            call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED","buf->",b)
        end
    end
    function self:clear()
        if self.active then
            if self.protected then
                for h in self.protected do filter(h,true) end
            end
            for _,wing in self.wings do retire(wing) end
            crew:cleanup("delete")
            table.clear(self.crewHandles)
            call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",fighter)
            call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",aviator)
            log("VIMil | escort dismissed")
        end
        self.retry=nil
        self.active,self.landed,self.count,self.airtime=nil,0,0,0
        self.lead,self.qualified,self.cancelled=nil,nil,nil
        self.wings={}
        self.checkFire,self.markUntil=nil,nil
        self.history={}
        self.group,self.protected,self.depart,self.mark,self.last=nil,nil,nil,nil,nil
    end
    local function stage(p,side,dist)
        return {x=p.x+side*dist*math.cos(p.h)+dist*math.sin(p.h),
            y=p.y+side*dist*math.sin(p.h)-dist*math.cos(p.h),z=p.z+8,h=p.h}
    end
    local function clearSlot(p,side,radius,normal)
        if not self.large then
            local at=stage(p,side,normal)
            if not api.occupied(w.me,at,radius) then return at end
        end
        for _,dist in {38,50,65} do
            local at=stage(p,side,dist)
            at.z=p.z+15
            if not api.occupied(self.lead,at,radius) then return at end
        end
    end
    local function recruit(wing,p)
        local at=clearSlot(p,wing.side,6,15)
        if not at then return end
        wing.queued=true
        crew:spawn_async({model=aviator,x=at.x,y=at.y,z=at.z,heading=p.h,snap_ground=false,
            mission_entity=true,visible=false,block_non_temp_events=true,invincible=false,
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
            if self.group then call("PED::SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",ped,self.group) end
            log("VIMil | Navy pilot ready "..wing.side)
        end)
    end
    local function acquire(wing,p)
        if not wing.at then
            local at=clearSlot(p,wing.side,13,23)
            if not at or api.find(at,model) then return end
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
        call("ENTITY::SET_ENTITY_VISIBLE","h,b->",h,false)
        call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",wing.ped,false)
        call("PED::SET_PED_INTO_VEHICLE","h,h,i32->",wing.ped,h,-1)
        log("VIMil | escort aircraft acquired "..wing.side)
    end
    local function friendlyTarget(h)
        if not valid(h) or h==w.me or h==self.lead or self.crewHandles[h] then return true end
        for _,other in self.wings do if other.h==h then return true end end
        return false
    end
    local function targetFor(wing,at,p)
        local mark=self.mark
        if not mark or not self.safe or friendlyTarget(mark) then return nil end
        local to=position(mark)
        if not to or not E.clearLane(at,to,p) then return nil end
        for _,other in self.wings do
            if other~=wing and other.h then
                local b=position(other.h)
                if not b or not E.clearLane(at,to,b) then return nil end
            end
        end
        local dx,dy=to.x-at.x,to.y-at.y
        if dy*math.cos(p.h)-dx*math.sin(p.h)<0.55*math.sqrt(dx*dx+dy*dy) then return nil end
        return to
    end
    local function move(wing,at,x,y,z,dt)
        local h=wing.h
        -- Measure displacement rather than the speed native, which can report
        -- zero when a distant plane is actually moving. Add only lost travel.
        if wing.raw then
            local travel=api.distance(wing.raw,at)
            wing.travel=(wing.travel or 0)+travel
            wing.sampleTime=(wing.sampleTime or 0)+dt
            if wing.sampleTime>=0.6 then
                wing.measured=wing.travel/wing.sampleTime
                wing.sampleTime,wing.travel=0,0
            end
        end
        wing.raw=at
        local prev=wing.expected
        if prev and (not self.last or self.depart or api.distance(at,self.last.p)>65) then
            local dx,dy,dz=prev.x-at.x,prev.y-at.y,prev.z-at.z
            local miss=math.sqrt(dx*dx+dy*dy+dz*dz)
            -- At 30 Hz an afterburner pass travels over 22 m per tick.
            -- Scale the catch-up budget by actual commanded travel.
            local expected=math.sqrt(prev.vx^2+prev.vy^2+prev.vz^2)*math.min(dt,0.06)
            if miss>0.25 and miss<math.max(14,expected*1.65) and dx*prev.vx+dy*prev.vy+dz*prev.vz>0 then
                local fraction=math.min(1,math.max(math.min(0.06,dt)*150,expected*1.1)/miss)
                at={x=at.x+dx*fraction,y=at.y+dy*fraction,z=at.z+dz*fraction}
                call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,at.x,at.y,at.z,true,true,true,0)
            end
        end
        local step=math.min(dt,0.06)
        wing.expected={x=at.x+x*step,y=at.y+y*step,z=at.z+z*step,vx=x,vy=y,vz=z}
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,x,y,z)
    end
    local function guide(wing,dt,target,vx,vy,vz,speed,pitch,bank,yaw,p)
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
        local leadGap=api.distance(at,p)
        -- Streaming and boosted lead speeds can put the AI outside the simulation
        -- bubble. Recover only far behind, into a clear, delayed slot.
        local rear=(at.y-p.y)*math.cos(p.h)-(at.x-p.x)*math.sin(p.h)
        local recover=gap>275 and leadGap>330 and rear< -200 and api.distance(target,p)>85
            and not api.occupied(w.me,target,22)
        if not wing.joined or recover then
            if recover then log("VIMil | distant escort rejoined "..wing.side) end
            call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,target.x,target.y,target.z,true,true,true,0)
            at=target
            wing.expected,wing.raw=nil,nil
            gap=0
        end
        if not wing.joined then
            wing.joined=true
            for _,ent in {h,wing.ped} do
                call("ENTITY::SET_ENTITY_VISIBLE","h,b->",ent,true)
                call("ENTITY::SET_ENTITY_ALPHA","h,i32,b->",ent,255,false)
            end
            call("ENTITY::SET_ENTITY_DYNAMIC","h,b->",h,true)
            call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,false)
            for _,ent in {h,wing.ped} do
                if filter(ent,false) then self.protected[ent]=true else self.safe=false end
            end
            call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",h,true,true,false)
            call("VEHICLE::CONTROL_LANDING_GEAR","h,i32->",h,0)
            call("VEHICLE::SET_VEHICLE_FORWARD_SPEED","h,f32,b->",h,math.max(50,speed),false)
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
        if not wing.cap or speed+75>wing.cap then
            wing.cap=math.max(210,speed+130)
            call("ENTITY::SET_ENTITY_MAX_SPEED","h,f32->",h,wing.cap)
        end
        -- Integrate bounded drift correction when physical speed limits stop
        -- the wing closing. Never shift through a nearby aircraft.
        if gap>45 and leadGap>100 and rear< -65 and speed<200 then
            local fraction=math.min(0.15,dt*math.min(125,(gap-45)*2)/gap)
            local step={x=at.x+(target.x-at.x)*fraction,y=at.y+(target.y-at.y)*fraction,z=at.z+(target.z-at.z)*fraction}
            if api.distance(step,p)>95 then
                call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",h,step.x,step.y,step.z,true,true,true,0)
                at=step
            end
        end
        local k=math.min(1.65,math.max(95,speed*0.35)/math.max(gap,1))
        local x,y,z=vx+(target.x-at.x)*k,vy+(target.y-at.y)*k,vz+(target.z-at.z)*k
        local sep=api.distance(at,p)
        if sep<65 then
            local push=(65-sep)*1.6/math.max(sep,1)
            x+=(at.x-p.x)*push
            y+=(at.y-p.y)*push
            z+=math.max(0,at.z-p.z)*push+8
        end
        local floor=call("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND","h,b->f32",h,true)
        -- Limit descent only when this wing would cross its clearance
        -- floor in the next half second. Keep normal low passes level.
        if at.z<1450 and floor and floor>=0 and floor+math.min(0,z)*0.5<12 then
            z=math.max(z,math.min(32,(12-floor)*2))
            pitch=math.max(pitch or 0,math.atan2(z,math.max(speed,1)))
        end
        local to=targetFor(wing,at,p)
        if to then
            local dx,dy,dz=to.x-at.x,to.y-at.y,to.z-at.z
            yaw=math.atan2(-dx,dy)
            pitch=math.atan2(dz,math.sqrt(dx*dx+dy*dy))
        end
        local f=1-math.exp(-dt*5)
        if pitch and bank and yaw then
            wing.pitch=angle(wing.pitch,pitch,f)
            wing.bank=angle(wing.bank,bank,f)
            wing.yaw=angle(wing.yaw,yaw,f)
            call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,wing.pitch,wing.bank,wing.yaw,2,true)
        end
        move(wing,at,x,y,z,dt)
        wing.cool=(wing.cool or 0)-dt
        if to and wing.cool<=0 and wing.yaw and math.cos(wing.yaw-yaw)>0.99 and math.cos(wing.pitch-pitch)>0.99 then
            wing.cool=0.35
            call("TASK::TASK_VEHICLE_SHOOT_AT_COORD","h,v3,f32->",wing.ped,to.x,to.y,to.z,5)
            if wing.firing~=self.mark then log("VIMil | support fire ordered "..wing.side) end
            wing.firing=self.mark
        elseif not to and wing.firing then
            wing.firing=nil
            wing.order=0
        end
        wing.gap=gap
        return true
    end
    local function leave(p)
        self.depart=0
        self.mark=nil
        for _,wing in self.wings do
            wing.exitHeading=p.h
            wing.order=0
        end
        log("VIMil | landing breakaway / climbing clear")
        notify("Escort breaking away")
    end
    local function flyAway(dt)
        self.depart+=dt
        local age=self.depart
        for _,wing in self.wings do
            if not wing.joined or not available(wing.h,wing) or pilot(wing.h)~=wing.ped then continue end
            local at=position(wing.h)
            if not at then continue end
            local side=wing.side
            local heading=wing.exitHeading-side*math.min(1,age/2.5)*0.98
            local speed=math.max(90,self.last.speed)
            local x,y=-math.sin(heading)*speed,math.cos(heading)*speed
            local z=if age<3 then 38 else 20
            if wing.order==0 then
                wing.order=1
                call("TASK::TASK_PLANE_MISSION","h,h,h,h,v3,i32,f32,f32,f32,i32,v3,v3->",
                    wing.ped,wing.h,none,none,at.x+x*10,at.y+y*10,at.z+320,4,speed,35,-1,0,0,0,0,0,0,0)
            end
            local f=1-math.exp(-dt*5)
            wing.pitch=angle(wing.pitch,math.atan2(z,speed),f)
            wing.bank=angle(wing.bank,if age<2.5 then side*0.46 else 0,f)
            wing.yaw=angle(wing.yaw,heading,f)
            call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",wing.h,wing.pitch,wing.bank,wing.yaw,2,true)
            move(wing,at,x,y,z,dt)
        end
        if age>=8 then
            log("VIMil | flyaway complete")
            local lead=self.lead
            self:clear()
            self.lead,self.cancelled=lead,true
        end
    end
    function self:tick(dt,menuOpen)
        if self.depart then flyAway(dt) return end
        local h=w.riding
        if self.lead~=h and self.active and self.count>0 and self.last then
            leave(self.last.p)
            flyAway(dt)
            return
        end
        if self.lead~=h then
            self:clear()
            self.lead=h
        end
        if not h or not self.enabled then return end
        if self.qualified==nil then
            local hash=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            if type(hash)~="string" then return end
            self.qualified=E.isJet(hash)
            self.large=E.large(hash)
        end
        if not self.qualified then return end
        if pilot(h)~=w.me then
            self.airtime=0
            if self.active then self:clear() end
            return
        end
        local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or 0
        local upper=w.pos and w.pos.z>1450
        local air=upper or call("ENTITY::IS_ENTITY_IN_AIR","h->b",h)==true
        if self.active and self.last and self.count>0 and not air then
            leave(self.last.p)
            flyAway(dt)
            return
        end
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
        local agl=call("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND","h,b->f32",h,true)
        if upper and (not agl or agl<100) then agl=w.pos.z end
        if self.retry then
            self.retry-=dt
            if self.retry>0 then return end
            self.retry=nil
        end
        local low=agl and agl>=0 and agl<65
        local gearUp=(low or self.cancelled) and call("VEHICLE::GET_LANDING_GEAR_STATE","h->i32",h)==3
        if self.cancelled then
            if gearUp or (agl and agl>100) then self.cancelled=false else return end
        end
        if low and not gearUp then
            self.airtime=0
            if self.active and self.last and self.count>0 then
                leave(self.last.p)
                flyAway(dt)
            elseif self.active then self:clear() end
            return
        end
        if not self.active then
            if speed<30 or call("ENTITY::IS_ENTITY_IN_WATER","h->b",h) then self.airtime=0 return end
            self.airtime+=dt
            if self.airtime<1.5 then return end
            self.active=true
            self.history={}
            self.protected={}
            self.group=call("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->u32",w.me)
            self.safe=self.group~=nil and self.group~=0
            for _,ent in {w.me,h} do
                if self.safe and filter(ent,false) then self.protected[ent]=true else self.safe=false end
            end
            self.age,self.report=0,0
            self.wings={{side=-1},{side=1}}
            for _,hash in {fighter,aviator} do call("STREAMING::REQUEST_MODEL","u64->",hash) end
            log("VIMil | Navy escort requested")
        end
        self.age+=dt
        crew:tick(dt)
        if self.age>10 and self.count<2 or self.wings[1].failed or self.wings[2].failed then
            for _,wing in self.wings do
                log("VIMil | escort "..wing.side.." pilot="..tostring(wing.ped~=nil).." jet="..tostring(wing.h~=nil).." joined="..tostring(wing.joined==true))
            end
            self:clear()
            self.lead,self.retry=h,15
            notify("Escort delayed / Retrying in 15 seconds")
            return
        end
        if not call("STREAMING::HAS_MODEL_LOADED","u64->b",fighter) or not call("STREAMING::HAS_MODEL_LOADED","u64->b",aviator) then return end
        local p=position(h)
        if not p then return end
        local vx,vy,vz=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",h,-1)
        if not vx then return end
        local pitch,bank,yaw=call("ENTITY::GET_ENTITY_ROTATION","h,i32->v3",h,2)
        self.last={time=self.age,p=table.clone(p),vx=vx,vy=vy,vz=vz,speed=speed,pitch=pitch,bank=bank,yaw=yaw}
        table.insert(self.history,self.last)
        while #self.history>1 and self.history[2].time<self.age-0.55 do table.remove(self.history,1) end
        if menuOpen or self.age>(self.markUntil or 0) then self.mark=nil end
        if not menuOpen and self.safe and self.count==2 and self.age>=(self.checkFire or 0) and api.shooting() then
            self.checkFire=self.age+0.09
            local mark=api.target(h,p)
            self.mark=if friendlyTarget(mark) then nil else mark
            self.markUntil=self.age+1.5
        end
        local count=0
        for _,wing in self.wings do
            if not wing.queued and self.age>=(wing.nextTry or 0) then
                wing.nextTry=self.age+0.25
                recruit(wing,p)
            end
            if not valid(wing.ped) then continue end
            if not wing.h then acquire(wing,p) end
            local delay=math.min(if wing.side<0 then 0.32 else 0.44,65/math.max(speed,1))
            local sample=self.history[1]
            for _,frame in self.history do
                if frame.time>self.age-delay then break end
                sample=frame
            end
            local slot=E.slot(sample.p,wing.side,sample.speed)
            if w.jet and w.jet.stall and not w.jet.stall.launch then
                -- Remain behind the incoming flight path while the lead pivots.
                local entry=table.clone(sample.p)
                entry.h=w.jet.stall.entry
                slot=E.slot(entry,wing.side,sample.speed)
                slot.z+=28
            end
            if wing.h and guide(wing,dt,slot,sample.vx,sample.vy,sample.vz,sample.speed,sample.pitch,sample.bank,sample.yaw,p) then count+=1 end
        end
        if count~=self.count then
            self.count=count
            log("VIMil | piloted escorts "..count.."/2")
            if count==2 then
                log("VIMil | crew damage filters active="..tostring(self.safe))
                notify(if self.safe then "Navy flight / Both pilots in formation" else "Escort joined / Support fire disabled")
            end
        end
        self.report-=dt
        if count==2 and self.report<=0 then
            self.report=5
            local left=self.wings[1].measured or 0
            local right=self.wings[2].measured or 0
            log(string.format("VIMil | formation error left %.1fm right %.1fm, height %.1fm, travel m/s %.0f/%.0f/%.0f",self.wings[1].gap,self.wings[2].gap,agl or -1,speed,left,right))
        end
    end
    return self
end
return E
