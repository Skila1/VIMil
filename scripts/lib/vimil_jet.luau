-- Airborne jet controls. Keep attitude independent of travel during a stall.
local J={}
local choices={{"DPAD_UP","COBRA"},{"DPAD_DOWN","KULBIT"},{"DPAD_LEFT","J-TURN"},{"DPAD_RIGHT","FLAT SPIN"}}
local function ease(u)
    u=math.clamp(u,0,1)
    return u*u*(3-2*u)
end
local function vector(yaw,pitch,speed)
    local horizontal=math.cos(pitch)*speed
    return -math.sin(yaw)*horizontal,math.cos(yaw)*horizontal,math.sin(pitch)*speed
end
local function unarmed(hash)
    return hash==0 or hash==0xA2719263
end
function J.new(w,api,notify)
    local self={timer=0,rb=0,hold=0}
    local call=api.call
    local out=buffer.create(16)
    local function clean(h)
        if self.cap and api.valid(h) then
            -- Let native drag slow a still-fast jet on manual takeover. A
            -- 130 m/s cap applied at 620 m/s acts as an instantaneous brake.
            local current=call("ENTITY::GET_ENTITY_SPEED","h->f32",h)
            if current and current>self.normal+8 then self.restoreAt=self.normal
            else call("ENTITY::SET_ENTITY_MAX_SPEED","h,f32->",h,self.normal) end
        end
        self.cap,self.stall,self.power,self.flame,self.status=nil,nil,nil,nil,nil
        self.upper=nil
        self.hold,self.rb,self.pending=0,0,nil
    end
    function self:stop()
        clean(self.h)
        if self.restoreAt and api.valid(self.h) then
            call("ENTITY::SET_ENTITY_MAX_SPEED","h,f32->",self.h,self.restoreAt)
        end
        self.restoreAt=nil
        self.h,self.blockA,self.blockRB,self.depth=nil,nil,nil,nil
    end
    local capacity,level=buffer.create(16),buffer.create(16)
    local function powered(h)
        if w.asset and w.asset.h==h and w.asset.fuel<=0 then return false,"Fuel empty" end
        buffer.writef32(capacity,0,-1)
        buffer.writef32(level,0,-1)
        call("VEHICLE::_GET_VEHICLE_PETROL_CAPACITY_AND_LEVEL","h,buf,buf->",h,capacity,level)
        local maxFuel,fuel=buffer.readf32(capacity,0),buffer.readf32(level,0)
        if maxFuel<0 or fuel<0 then return false,"Fuel reading unavailable" end
        if maxFuel>0 and fuel<=0.001 then return false,"Fuel empty" end
        if call("VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING","h->b",h)~=true then return false,"Engine off" end
        return true
    end
    local function free()
        buffer.fill(out,0,0)
        local ok=call("WEAPON::GET_CURRENT_PED_VEHICLE_WEAPON","h,buf->b",w.me,out)
        if ok==nil or (ok and not unarmed(buffer.readu32(out,0))) then return false end
        return call("WEAPON::IS_PED_ARMED","h,i32->b",w.me,7)==false
    end
    local function flame(h,strength,flash)
        local p=api.position(h)
        local fx,fy,fz=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",h)
        if not p or not fx then return end
        -- Use local exhaust depth, not the animated world bone from a different
        -- frame. The LAZER nozzle is 5.4 m aft, just ahead of the outer tail.
        if not self.depth then
            self.depth=6.8
            for _,name in {"afterburner","exhaust","exhaust_1","engine"} do
                local b=call("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME","h,u32->i32",h,api.hash(name))
                if not b or b<0 then continue end
                local x,y,z=call("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE","h,i32->v3",h,b)
                if x then
                    local rear=(p.x-x)*fx+(p.y-y)*fy+(p.z-z)*fz
                    if rear>0 and rear<45 then self.depth=math.max(6.8,rear+1.4) end
                end
                break
            end
        end
        local x,y,z=p.x-fx*self.depth,p.y-fy*self.depth,p.z-fz*self.depth
        local power=strength*(1+0.07*math.sin(self.timer*53))
        call("GRAPHICS::DRAW_LIGHT_WITH_RANGE","v3,i32,i32,i32,f32,f32->",
            x-fx,y-fy,z-fz,110,165,255,5+power*6,80*power+160*flash)
        local cx,cy,cz=call("CAMERA::GET_FINAL_RENDERED_CAM_COORD","->v3")
        if cx and ((cx-p.x)*fx+(cy-p.y)*fy+(cz-p.z)*fz)>-self.depth then return end
        self.flame={x=x,y=y,z=z,fx=fx,fy=fy,fz=fz,power=power,flash=flash,origin=p}
    end
    local function engage(h,speed)
        local estimate=call("VEHICLE::GET_VEHICLE_ESTIMATED_MAX_SPEED","h->f32",h) or 0
        self.normal=math.clamp(math.max(130,estimate,speed),130,165)
        -- A 650 m/s velocity command measured 635-636 on the LAZER at 30 Hz.
        -- Allow a small margin for drag between ticks.
        if self.large then
            self.normal=if estimate>0 then estimate else 130
            self.top=self.normal*2
        else
            self.top=self.normal*5.20
        end
        self.restoreAt=nil
        self.cap=true
        call("ENTITY::SET_ENTITY_MAX_SPEED","h,f32->",h,self.top+20)
        self.power={speed=speed,time=0,report=0}
        notify("Afterburner / Supersonic thrust")
    end
    local function thrust(dt,h,p,held,speed,brake)
        local b=self.power
        b.time+=dt
        if held and b.cool and not brake then
            b.cool=false
            b.time=0
            b.report=0
        elseif (not held or brake) and not b.cool then
            b.cool=true
            b.report=0
            api.log(string.format("VIMil | coast entry %.1f m/s",speed))
        end
        if b.cool then
            -- Integrate from the commanded speed. Feeding aerodynamic drag
            -- back into this value used to apply the loss a second time.
            if speed<0.55*b.speed and not (self.upper and speed<1) then b.speed=speed end
            b.speed=math.max(self.normal,b.speed-dt*(if brake then 165 else 14))
            if b.speed<=self.normal then
                local upper=self.upper
                clean(h)
                self.upper=upper
                return false
            end
        else
            local accel=if self.large then 42 else 155+195*math.exp(-b.time*3)
            b.speed=math.min(self.top,b.speed+dt*accel)
        end
        -- Ordinary boost changes speed only. Vector exit alone explicitly
        -- redirects the jet along the nose chosen during the stall.
        local vx,vy,vz=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",h,-1)
        local mag=if vx then math.sqrt(vx*vx+vy*vy+vz*vz) else 0
        local x,y,z
        if p.redirect then
            x,y,z=vector(p.h,math.rad(p.pitch),b.speed)
        elseif mag<=0.1 and self.upper then
            x,y,z=vector(self.upper.yaw,self.upper.pitch,b.speed)
        elseif mag>0.1 then
            local scale=b.speed/mag
            x,y,z=vx*scale,vy*scale,vz*scale
        else
            clean(h)
            return false
        end
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,x,y,z)
        self.status=string.format("%s  %.0f m/s",if b.cool then "COAST" elseif speed>=343 then "SUPERSONIC" else "BOOST",speed)
        if not b.cool then flame(h,0.8+0.6*b.speed/self.top,math.max(0,1-b.time/0.55)) end
        b.report-=dt
        if b.report<=0 then
            b.report=1
            api.log(string.format("VIMil | jet %s %.0f m/s requested %.0f max %.0f",if b.cool then "coast" else "boost",speed,b.speed,self.top))
        end
        return true
    end
    local function startMove(s,mode)
        s.move,s.t,s.startYaw,s.startPitch=mode,0,s.yaw,s.pitch
        notify("Vector / "..mode)
    end
    local function maneuver(dt,h,input,rb,a)
        local s=self.stall
        local rt=(input.pad_axis("RT") or 0)>0.18 or input.pad_is_down("RT")
        s.t+=dt
        local mode=s.move
        if mode=="COBRA" then
            local u=s.t
            local apex=math.rad(115)
            s.pitch=if u<0.85 then s.startPitch+(apex-s.startPitch)*ease(u/0.85) else apex*(1-ease((u-1.05)/0.73))
            if u>=1.78 then s.move=nil end
        elseif mode=="KULBIT" then
            s.pitch=s.startPitch+2*math.pi*ease(s.t/2.45)
            if s.t>=2.45 then s.pitch=s.startPitch s.move=nil end
        elseif mode=="J-TURN" then
            s.pitch=s.startPitch*(1-ease(s.t/0.6))+1.30*ease(s.t/0.7)*(1-ease((s.t-1.45)/0.72))
            s.yaw=s.startYaw+math.pi*ease((s.t-0.48)/1.18)
            if s.t>=2.17 then s.move=nil end
        elseif mode=="FLAT SPIN" then
            s.pitch=s.startPitch*(1-ease(s.t/0.35))
            s.yaw-=dt*3.6*ease(s.t/0.36)
            if not rb then s.move=nil end
        elseif rb and not s.launch then
            local x,y=input.pad_axis("LX") or 0,input.pad_axis("LY") or 0
            if math.abs(x)>0.15 then s.yaw-=x*dt*2.75 end
            if math.abs(y)>0.15 then s.pitch=math.clamp(s.pitch-y*dt*2.15,-1.48,1.48) end
            s.wait=0
        end
        local x,y,z
        if not rb and not s.move and not s.launch then
            s.wait+=dt
            if a or rt or s.wait>2 then
                s.launch=0
                api.log(string.format("VIMil | vector exit %s pitch %.1f heading %.1f",if a then "boost" elseif rt then "RT" else "auto",math.deg(s.pitch),math.deg(s.yaw)%360))
            end
        end
        if s.launch then
            if a then
                self.stall=nil
                engage(h,math.max(65,s.drift))
                return thrust(dt,h,{h=s.yaw,pitch=math.deg(s.pitch),redirect=true},true,s.drift)
            end
            s.launch+=dt
            -- Swing the velocity vector, not a linear blend of opposing
            -- velocities. Even a 180-degree reversal keeps forward speed.
            local u=ease(s.launch/0.28)
            local turn=math.atan2(math.sin(s.yaw-s.entry),math.cos(s.yaw-s.entry))
            local speed=s.drift+math.max(0,100-s.drift)*ease(s.launch/0.53)
            x,y,z=vector(s.entry+turn*u,s.entryPitch+(s.pitch-s.entryPitch)*u,speed)
            self.status="THRUST"
            flame(h,0.62,0.36*math.max(0,1-s.launch/0.35))
            if s.launch>=0.55 then self.stall=nil self.blockRB=rb end
        else
            -- Attitude and momentum are independent until the launch.
            x,y,z=s.vx,s.vy,s.vz
            self.status=s.move or (if rb then "VECTOR / LEFT STICK" else "RT THRUST   FULL RT + A BOOST")
        end
        s.bank*=math.exp(-dt*5)
        call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,s.pitch,s.bank,s.yaw,2,true)
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,x,y,z)
        return true
    end
    -- The engine can reverse its pitch response at the stock ceiling.
    -- Retain a continuous flight path instead of feeding that rotation back
    -- into the next frame. Controls are still live throughout the transition.
    local function upperFlight(h,p,input,speed,dt)
        local z=p.z
        local u=self.upper
        if not u then
            local vx,vy,vz=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",h,-1)
            local _,bank=call("ENTITY::GET_ENTITY_ROTATION","h,i32->v3",h,2)
            if not vx or not bank then return end
            local flat=math.sqrt(vx*vx+vy*vy)
            -- The nose and velocity can disagree by tens of degrees at the
            -- handoff. Preserve both and ease out the difference over time.
            local entryPitch=if flat<0.1 and math.abs(vz)<0.1 then math.rad(p.pitch) else math.clamp(math.atan2(vz,flat),-1.46,1.46)
            local entryYaw=if flat>1 then math.atan2(-vx,vy) else p.h
            u={pitch=entryPitch,yaw=entryYaw,bank=bank,
                pitchOffset=math.rad(p.pitch)-entryPitch,
                yawOffset=math.atan2(math.sin(p.h-entryYaw),math.cos(p.h-entryYaw)),
                speed=math.clamp(speed,55,135),last=z,report=0}
            self.upper=u
            api.log(string.format("VIMil | upper flight engaged z %.1f",z))
        end
        local function key(k) return if input.is_down and input.is_down(k) then 1 else 0 end
        local function axis(k)
            local raw=input.pad_axis(k) or 0
            return math.sign(raw)*math.max(0,math.abs(raw)-0.12)/0.88
        end
        local roll=math.clamp(axis("LX")+key("D")-key("A")+key("RIGHT")-key("LEFT"),-1,1)
        local nose=math.clamp(-axis("LY")+key("DOWN")-key("UP"),-1,1)
        local throttle=math.clamp(axis("RT")-axis("LT")+key("W")-key("S"),-1,1)
        u.bank+=math.clamp((roll*1.18-u.bank)*(1-math.exp(-dt*4)),-dt*2,dt*2)
        -- Scale the turn rate down at high true airspeed.
        local authority=math.clamp(260/math.max(1,speed),0.48,1)
        u.yaw-=math.sin(u.bank)*dt*0.93*authority
        local ceiling=6250
        local climbRoom=math.clamp((ceiling-z)/850,0,1)
        local maxPitch=math.asin(math.clamp(climbRoom*1.3,0,1))
        local recovery=if nose>0 and u.pitch<0 and z<1500 then math.clamp(1-z/1500,0,1) else 0
        local pitchRate=1.05*authority+(1.65-1.05*authority)*recovery
        u.pitch=math.clamp(u.pitch+nose*dt*pitchRate,-1.48,math.min(1.48,maxPitch))
        if z>ceiling then u.pitch=math.min(u.pitch,-math.min(0.15,(z-ceiling)/500)) end
        u.speed=math.clamp(u.speed+dt*throttle*42,48,135)
        local cruise=if self.power then self.power.speed else u.speed
        local x,y,v=vector(u.yaw,u.pitch,cruise)
        call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY","h,v3->",h,0,0,0)
        local limit=math.rad(23)*dt
        u.pitchOffset-=math.clamp(u.pitchOffset,-limit,limit)
        u.yawOffset-=math.clamp(u.yawOffset,-limit,limit)
        call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,u.pitch+u.pitchOffset,u.bank,u.yaw+u.yawOffset,2,true)
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,x,y,v)
        u.report-=dt
        if u.report<=0 then
            u.report=1
            api.log(string.format("VIMil | upper z %.1f actual pitch %.1f held %.1f climb %.1f speed %.1f",z,p.pitch,math.deg(u.pitch),v,speed))
        end
        u.last=z
        if not self.power then self.status=string.format("HIGH ALT   %.0f m",z) end
    end
    function self:tick(dt,input,busy,toggle)
        local h=w.riding
        self.timer+=dt
        self.flame,self.status=nil,nil
        if self.h~=h then
            self:stop()
            self.h=h
            self.jet,self.large=false,false
            if h then self.jet,self.large=api.isJet(h) end
        end
        if not h or not self.jet or not input.pad_axis then return false end
        -- Two unexplained exits occurred far west. This is advisory only.
        if w.pos and w.pos.x then
            if w.pos.x< -13000 and not self.westWarned then
                self.westWarned=true
                notify("Far west / Return east. Possible map limit")
            elseif w.pos.x> -12000 then self.westWarned=false end
        end
        if self.restoreAt and (call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or math.huge)<=self.restoreAt+5 then
            call("ENTITY::SET_ENTITY_MAX_SPEED","h,f32->",h,self.restoreAt)
            self.restoreAt=nil
        end
        local a,rb=input.pad_is_down("A"),input.pad_is_down("RB")
        local chord=toggle or input.pad_just_pressed("Y") or input.pad_just_pressed("X")
        -- A digital trigger flag also fires at partial throttle.
        local boostHeld=a and (input.pad_axis("RT") or 0)>=0.98
        if not a then self.blockA=false end
        if not boostHeld then self.hold=0 end
        if not rb then self.blockRB=false self.rb=0 self.pending=nil end
        if w.autopilot.roll and self.power and self.power.cool and not busy and not chord then
            self.blockA,self.blockRB=a,rb
            self.power.speed=w.autopilot.roll.speed or self.power.speed
            return false
        end
        if busy or chord or w.autopilot.roll then
            self.blockA,self.blockRB=a,rb
            clean(h)
            return false
        end
        local idle=(not boostHeld or self.blockA) and (not rb or self.blockRB) and not self.power and not self.stall
        -- Keep the same steering controller through boost and coast rather
        -- than handing a supersonic jet back to normal physics mid-turn.
        local high=w.pos and not w.autopilot.plane and
            (w.pos.z>(if self.upper then 1250 else 1450) or
             (self.power and self.power.speed>(if self.upper then 150 else 185)))
        if not high then self.upper=nil end
        if idle and not high then return false end
        if call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h)~=w.me
            or (not (high and w.pos.z>1250) and not call("ENTITY::IS_ENTITY_IN_AIR","h->b",h)) then
            clean(h)
            return false
        end
        local live,reason=powered(h)
        if not live then
            if high then call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY","h,v3->",h,0,0,0) end
            if not idle then notify(reason.." / Jet thrust disabled") end
            clean(h)
            self.blockA,self.blockRB=a,rb
            return false
        end
        local agl=call("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND","h,b->f32",h,true)
        local p=api.position(h)
        if high and p and p.z>1250 and (not agl or agl<100) then agl=p.z end
        if not p or not agl or agl<35 then
            if self.stall or self.power then notify("Low altitude / Manual flight") end
            clean(h)
            return false
        end
        local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or 0
        if speed<1 and high then
            local x,y,z=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",h,-1)
            if x then speed=math.sqrt(x*x+y*y+z*z) end
            if speed<1 and self.upper then speed=if self.power then self.power.speed else self.upper.speed end
        end
        if rb and not self.blockRB and (not self.power or self.power.cool) then
            self.rb+=dt
            for _,key in choices do
                if input.pad_just_pressed(key[1]) then self.pending=key[2] end
            end
            if not self.stall and (self.rb>=0.32 or self.pending) then
                if not free() or agl<90 then
                    self.blockRB=true
                    notify(if agl<90 then "Vector requires 90 m clearance" else "Select unarmed for vector control")
                    return false
                end
                w.autopilot:stop()
                local pitch,bank,yaw=call("ENTITY::GET_ENTITY_ROTATION","h,i32->v3",h,2)
                if not yaw then return false end
                local vx,vy,vz=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",h,-1)
                if not vx then self.blockRB=true return false end
                local horizontal=math.sqrt(vx*vx+vy*vy)
                local drift=math.sqrt(horizontal*horizontal+vz*vz)
                if drift<1 then self.blockRB=true return false end
                self.stall={yaw=yaw,entry=math.atan2(-vx,vy),pitch=pitch,entryPitch=math.atan2(vz,horizontal),
                    bank=bank,drift=drift,vx=vx,vy=vy,vz=vz,t=0,wait=0}
                api.log(string.format("VIMil | vector entry %.1f m/s, velocity %.1f %.1f %.1f",drift,vx,vy,vz))
                notify("Vector / Aim with left stick, release and thrust")
            end
        end
        if self.stall then
            self.upper=nil
            if high then call("ENTITY::SET_ENTITY_ANGULAR_VELOCITY","h,v3->",h,0,0,0) end
            if self.pending and not self.stall.move and not self.stall.launch then startMove(self.stall,self.pending) end
            self.pending=nil
            if not free() then clean(h) self.blockRB=true return false end
            if self.timer>=(self.vectorLog or 0) then
                self.vectorLog=self.timer+1
                api.log(string.format("VIMil | vector actual %.1f m/s, entry %.1f, pitch %.1f",speed,self.stall.drift,math.deg(self.stall.pitch)))
            end
            return maneuver(dt,h,input,rb,boostHeld and not self.blockA)
        end
        if boostHeld and not self.blockA and not self.power then
            self.hold+=dt
            if self.hold>=0.2 then w.autopilot:stop() engage(h,speed) end
        end
        local brake=(input.pad_axis("LT") or 0)>0.25 or input.pad_is_down("LT")
        local boosted=self.power and thrust(dt,h,p,boostHeld and not self.blockA,speed,brake)
        if high and (p.z>1250 or self.power) then
            upperFlight(h,p,input,speed,dt)
        end
        return boosted==true and not self.power.cool
    end
    return self
end
return J
