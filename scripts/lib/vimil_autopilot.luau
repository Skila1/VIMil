-- Fixed-wing cruise assist. The game retains physics and all normal flight controls.
local A={}
local planes={
    ["0x6C0088BE0B1440A1"]=true, -- vise-validate: model-hash
    ["0x719E595BD68E4625"]=true, -- vise-validate: model-hash
    ["0xC4B9356855245200"]=true, -- vise-validate: model-hash
    ["0xE083106878133705"]=true, -- vise-validate: model-hash
    ["0xA12D0ADFB58E0BC1"]=true, -- vise-validate: model-hash
    ["0x67A1CBFE0ADDFD54"]=true, -- vise-validate: model-hash
    ["0x36D5B35F2DB4DECF"]=true, -- vise-validate: model-hash
    ["0xA10BB1F7EDA7D841"]=true, -- vise-validate: model-hash
    ["0xAFBE251620DAF34D"]=true, -- vise-validate: model-hash
    ["0xA44599A225B944EE"]=true, -- vise-validate: model-hash
    ["0x01707A893E970344"]=true, -- vise-validate: model-hash
    ["0xF9C61F0E90752BED"]=true, -- vise-validate: model-hash
}
local function delta(a,b) return math.atan2(math.sin(b-a),math.cos(b-a)) end
local function approach(a,b,limit) return a+math.clamp(b-a,-limit,limit) end
local function finite(x) return type(x)=="number" and math.abs(x)<50000 end
-- Edge detection with separate outer/neutral zones. Start the second-flick
-- window only on a real return to centre, never while the stick is held.
function A.flick(g,x,y,dt)
    g.window=math.max(0,(g.window or 0)-dt)
    if g.window==0 then g.first=nil end
    if x*x+y*y<=0.23^2 then
        if g.down then
            g.first,g.window=g.down,0.34
            g.down=nil
        end
        g.ready=true
        return
    end
    if math.abs(y)>0.52 or (g.down and x*g.down<0) then
        g.first,g.ready,g.down=nil,false,nil
        return
    end
    if not g.ready or math.abs(x)<0.84 then return end
    local side=if x>0 then 1 else -1
    g.ready=false
    if g.first==side then
        g.first,g.down=nil,nil
        return side
    end
    g.first,g.down=nil,side
end
function A.new(w,call,position,notify)
    local self={}
    local hit,point,normal,obj=buffer.create(16),buffer.create(16),buffer.create(16),buffer.create(16)
    local function obstructed(p,h,range,offset,drop)
        local dx,dy=-math.sin(h),math.cos(h)
        local x,y=p.x+dy*offset,p.y-dx*offset
        local ray=call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE",
            "v3,v3,i32,h,i32->i32",x,y,p.z,x+range*dx,y+range*dy,p.z-drop,-1,self.plane,4)
        if not ray or ray==0 then return nil end
        buffer.fill(hit,0,0)
        if call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->i32",ray,hit,point,normal,obj,false)~=2 then return nil end
        return buffer.readi32(hit,0)~=0
    end
    -- Capture exactly what the player sees, including a custom look direction,
    -- zoom and bank. Translate with the jet without rotating with its fuselage.
    local function restoreCamera(blend)
        local c=self.camera
        if not c then return end
        if blend then
            if not c.remaining then
                c.remaining=1.85
                call("CAMERA::RENDER_SCRIPT_CAMS","b,b,i32,b,b,i32->",false,true,1750,true,false,0)
            end
            return
        end
        self.camera=nil
        if not c.remaining or c.remaining>0 then
            call("CAMERA::RENDER_SCRIPT_CAMS","b,b,i32,b,b,i32->",false,false,0,true,false,0)
        end
        call("CAMERA::SET_CAM_ACTIVE","i32,b->",c.id,false)
        call("CAMERA::DESTROY_CAM","i32,b->",c.id,false)
    end
    local function lockView(p)
        if not self.camera and call("CAMERA::IS_GAMEPLAY_CAM_RENDERING","->b")==false then return end
        local x,y,z=call("CAMERA::GET_FINAL_RENDERED_CAM_COORD","->v3")
        local pitch,bank,yaw=call("CAMERA::GET_FINAL_RENDERED_CAM_ROT","i32->v3",2)
        local fov=call("CAMERA::GET_FINAL_RENDERED_CAM_FOV","->f32")
        if not x or not pitch or not bank or not yaw or not fov or fov<=0 then return end
        restoreCamera(false)
        local id=call("CAMERA::CREATE_CAMERA_WITH_PARAMS","u32,v3,v3,f32,b,i32->i32",
            0x19286A9,x,y,z,pitch,bank,yaw,fov,true,2)
        if type(id)~="number" or id<=0 then return end
        self.camera={id=id,x=x-p.x,y=y-p.y,z=z-p.z,pitch=pitch,bank=bank,yaw=yaw}
        call("CAMERA::SET_CAM_ACTIVE","i32,b->",id,true)
        call("CAMERA::RENDER_SCRIPT_CAMS","b,b,i32,b,b,i32->",true,false,0,true,false,0)
    end
    local function trackView(h,dt)
        local c=self.camera
        if not c then return end
        local p=position(h)
        if not p then restoreCamera(false) return end
        if c.remaining then
            c.remaining-=dt
            if c.remaining<=0 then restoreCamera(false) return end
        end
        call("CAMERA::SET_CAM_COORD","i32,v3,b->",c.id,p.x+c.x,p.y+c.y,p.z+c.z,false)
        call("CAMERA::SET_CAM_ROT","i32,v3,i32,b->",c.id,c.pitch,c.bank,c.yaw,2,false)
    end
    -- Keep the native camera below the high-altitude handoff. Above it the
    -- native camera can stop tracking even though the aircraft is turning.
    function self:chase(dt,input,busy)
        if self.roll then return end
        local h=w.riding
        local c=self.camera
        local high=h and w.jet and w.jet.jet and w.pos and w.pos.z>(if self.chasing then 1125 else 1325)
            and not busy and call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h)==w.me
        if not high then
            self.chasing=false
            if c and c.follow then
                if not h or busy or h~=c.handle then restoreCamera(false)
                else restoreCamera(true) trackView(h,dt) end
            elseif c and c.remaining then trackView(h,dt) end
            return
        end
        local p=position(h)
        if not p then restoreCamera(false) self.chasing=false return end
        self.chasing=true
        if c and c.handle and c.handle~=h then restoreCamera(false) c=nil end
        if not c or c.remaining then
            local cx,cy,cz=call("CAMERA::GET_FINAL_RENDERED_CAM_COORD","->v3")
            if not cx or (cx-p.x)^2+(cy-p.y)^2+(cz-p.z)^2<4^2 then return end
            lockView(p)
            c=self.camera
        end
        if not c then return end
        if not c.follow then
            c.follow=true
            c.handle=h
            -- Preserve the native camera boom in the yaw/pitch frame. Interpolating
            -- world coordinates cuts across the orbit and zooms in during turns.
            local flat=c.x*math.sin(c.yaw)-c.y*math.cos(c.yaw)
            c.side=c.x*math.cos(c.yaw)+c.y*math.sin(c.yaw)
            c.back=flat*math.cos(c.pitch)-c.z*math.sin(c.pitch)
            c.lift=flat*math.sin(c.pitch)+c.z*math.cos(c.pitch)
            c.look,c.tilt=0,0
        end
        local rx=if input.pad_axis then input.pad_axis("RX") or 0 else 0
        local ry=if input.pad_axis then input.pad_axis("RY") or 0 else 0
        c.look=approach(c.look,if math.abs(rx)>0.16 then -rx*2.6 else 0,dt*4)
        c.tilt=approach(c.tilt,if math.abs(ry)>0.16 then ry*0.8 else 0,dt*3)
        local f=1-math.exp(-dt*8)
        c.yaw,c.pitch=c.forwardYaw or c.yaw,c.forwardPitch or c.pitch
        local targetYaw=p.h+c.look
        local targetPitch=math.clamp(math.rad(p.pitch)-0.11+c.tilt,-1.49,1.49)
        c.yaw+=math.clamp(delta(c.yaw,targetYaw)*f,-dt*3,dt*3)
        c.pitch+=math.clamp(delta(c.pitch,targetPitch)*f,-dt*2.5,dt*2.5)
        c.bank=approach(c.bank,0,dt*2)
        -- Keep tracking the forward view while R3 looks back. The camera
        -- reverses immediately without feeding the turn into flight controls.
        c.forwardYaw,c.forwardPitch=c.yaw,c.pitch
        if input.pad_is_down and input.pad_is_down("R3") and not input.pad_is_down("RB") then
            c.yaw+=math.pi
            c.pitch=math.clamp(-c.pitch-0.22,-1.49,1.49)
        end
        local flat=c.back*math.cos(c.pitch)+c.lift*math.sin(c.pitch)
        c.x=flat*math.sin(c.yaw)+c.side*math.cos(c.yaw)
        c.y=-flat*math.cos(c.yaw)+c.side*math.sin(c.yaw)
        c.z=-c.back*math.sin(c.pitch)+c.lift*math.cos(c.pitch)
        trackView(h,dt)
    end
    function self:rollTick(dt,input,busy,toggle)
        local h=w.riding
        local axis=input.pad_axis
        if not h or h~=self.rollHandle or busy or toggle or not axis then
            restoreCamera(false)
            self.gesture,self.roll,self.rollHandle=nil,nil,h
            if not h or busy or toggle or not axis then return end
        end
        if self.rollable==nil or self.rollableHandle~=h then
            local hash=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            self.rollable=type(hash)=="string" and planes["0x"..hash:sub(3):upper()]==true
            self.rollableHandle=h
        end
        if not self.rollable or (w.jet and w.jet.large) then return end
        local x,y=axis("LX") or 0,axis("LY") or 0
        if not self.roll and not self.gesture and x*x+y*y>0.23^2 then return end
        if not call("ENTITY::IS_ENTITY_IN_AIR","h->b",h) or call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h)~=w.me then
            restoreCamera(false)
            self.roll,self.gesture=nil,nil
            return
        end
        if not self.roll then
            if call("VEHICLE::GET_LANDING_GEAR_STATE","h->i32",h)~=3 then
                self.gesture=nil
                return
            end
            self.gesture=self.gesture or {}
            local side=A.flick(self.gesture,x,y,dt)
            if not side then return end
            self.gesture=nil
            local p=position(h)
            local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or 0
            local agl=call("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND","h,b->f32",h,true)
            local pitch,bank,heading=call("ENTITY::GET_ENTITY_ROTATION","h,i32->v3",h,2)
            local double=input.pad_is_down("RB")
            if not p or not bank or speed<30 or not agl or agl<(if double then 100 else 55) then
                notify("Roll needs more altitude or speed")
                return
            end
            if self.plane then self:stop() end
            self.roll={side=side,heading=heading or p.h,bank=bank,pitch=pitch,speed=speed,
                elapsed=0,duration=if double then 3.15 else 1.95,turns=if double then 2 else 1}
            lockView(p)
            notify((if double then "Climbing corkscrew" else "Barrel roll")..(if side==1 then " / right" else " / left"))
        end
        local r=self.roll
        local agl=call("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND","h,b->f32",h,true)
        if not agl or agl<25 then restoreCamera(true) self.roll=nil return end
        trackView(h,dt)
        -- Only an already active maneuver reads A. Recycle one revolution
        -- at a time so long holds never accumulate unbounded Euler angles.
        r.elapsed+=dt
        -- Finish the current rotation rather than abandoning the plane
        -- inverted if the pilot deploys the wheels while holding A.
        if not r.finish and call("VEHICLE::GET_LANDING_GEAR_STATE","h->i32",h)~=3 then r.finish=true end
        local held=not r.finish and input.pad_is_down("A")
        if held and r.elapsed>=r.duration then
            r.elapsed-=r.duration
            r.duration=if r.turns==2 then 1.575 else 1.95
            r.extra=true
        end
        local u=math.min(r.elapsed/r.duration,1)
        local turns=if r.extra then 1 else r.turns
        local theta=2*math.pi*u*turns
        local phase=theta-0.32*math.sin(theta)
        local arc=math.sin(math.pi*u)
        -- Centre the arc on the incoming attitude. Both offsets vanish at
        -- the exit, including during a climb, dive or existing bank.
        local yaw=r.heading-r.side*0.19*(1-math.cos(phase))*arc
        local pitch=r.pitch+0.24*math.sin(phase)*arc
        if r.turns==2 then pitch+=0.18*arc end
        local bank=r.bank+r.side*phase
        local horizontal=r.speed*math.cos(pitch)
        call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,pitch,bank,yaw,2,true)
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,-math.sin(yaw)*horizontal,math.cos(yaw)*horizontal,r.speed*math.sin(pitch))
        if u>=1 and not held then
            if not self.chasing then restoreCamera(true) end
            self.roll=nil
        end
    end
    function self:stop(message)
        self.chasing=false
        restoreCamera(false)
        self.roll,self.gesture=nil,nil
        if self.plane and message then notify(message) end
        self.plane,self.status,self.pin,self.orbit=nil,nil,nil,nil
    end
    function self:tick(dt,toggle,override)
        if toggle and self.plane then self:stop("Autopilot off") return end
        if not self.plane and not toggle then return end
        local h=w.riding
        if self.plane and (h~=self.plane or override) then self:stop("Manual flight") return end
        if not h or call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h)~=w.me
            or not call("ENTITY::IS_ENTITY_IN_AIR","h->b",h) or call("ENTITY::IS_ENTITY_IN_WATER","h->b",h) then
            self:stop("Autopilot disengaged")
            if toggle then notify("Take off as pilot before enabling autopilot") end
            return
        end
        local p=position(h)
        if not p then self:stop("Flight data unavailable") return end
        if toggle then
            local hash=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
            if type(hash)~="string" or not planes["0x"..hash:sub(3):upper()] then
                notify("Autopilot requires a fixed-wing aircraft") return
            end
            self.plane=h
            self.heading,self.altitude=p.h,p.z
            self.speed=math.clamp(call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or 60,48,115)
            local pitch,bank=call("ENTITY::GET_ENTITY_ROTATION","h,i32->v3",h,2)
            self.pitch,self.bank=pitch or 0,bank or 0
            self.check,self.scan,self.avoid,self.turn,self.fail=0,0,0,0,0
            notify("Autopilot on / F9 or RB + R3 to release")
        end
        self.check-=dt
        if self.check<=0 then
            self.check=0.4
            if call("MAP::IS_WAYPOINT_ACTIVE","->b") then
                local x,y=call("MAP::_GET_WAYPOINT_COORDS","->v3")
                if finite(x) and finite(y) and (not self.pin or (self.pin.x-x)^2+(self.pin.y-y)^2>9) then
                    self.pin={x=x,y=y}
                    self.orbit=false
                    notify("Autopilot / Map waypoint acquired")
                end
            elseif self.pin and not self.orbit then self.pin=nil end
        end
        local desired=self.heading
        self.status="LEVEL HOLD"
        if self.pin then
            local dx,dy=self.pin.x-p.x,self.pin.y-p.y
            local distance=math.sqrt(dx*dx+dy*dy)
            local radius=math.max(180,self.speed*3.4)
            desired=math.atan2(-dx,dy)
            self.status=string.format("GPS  %.0f m",distance)
            if distance<radius*0.75 then self.orbit=true end
            if self.orbit then
                desired+=math.pi/2-math.atan((distance-radius)/radius)
                self.status="ORBIT"
            end
        end
        self.scan-=dt
        self.avoid-=dt
        local agl=call("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND","h,b->f32",h,true)
        local low=agl and agl>=0 and agl<105
        if self.scan<=0 then
            self.scan=0.14
            local range=math.clamp(self.speed*4,190,460)
            local path=self.heading+math.clamp(delta(self.heading,desired),-0.24,0.24)
            local ahead=obstructed(p,self.heading,range,0,0)
            local below=obstructed(p,path,range,0,65)
            local left=obstructed(p,path,range,10,0)
            local right=obstructed(p,path,range,-10,0)
            self.fail=if ahead==nil or below==nil then self.fail+1 else 0
            if self.fail>5 then self:stop("Terrain scan unavailable / Manual flight") return end
            if ahead or below or left or right then
                self.avoid=1.3
                if ahead or left or right then
                    local l=obstructed(p,self.heading+0.58,range,0,-35)
                    local r=obstructed(p,self.heading-0.58,range,0,-35)
                    if l==false and (r or right) then self.turn=1
                    elseif r==false then self.turn=-1
                    elseif l==false then self.turn=1
                    else self.turn=0 end
                else self.turn=0 end
            end
        end
        local climb=math.clamp((self.altitude-p.z)*0.25,-8,14)
        if low then climb=math.max(climb,math.min(26,(110-agl)*0.38)) end
        if self.avoid>0 then
            desired=self.heading+self.turn*0.65
            climb=math.max(climb,self.speed*0.45)
            self.status="AVOID / CLIMB"
        elseif low then self.status="TERRAIN CLIMB" end
        local rate=math.clamp(delta(self.heading,desired)*1.1,-0.42,0.42)
        self.heading+=dt*rate
        self.bank=approach(self.bank,-rate*0.78,dt*1.6)
        self.pitch=approach(self.pitch,math.asin(climb/self.speed),dt*1.1)
        local horizontal=self.speed*math.cos(self.pitch)
        call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",h,self.pitch,self.bank,self.heading,2,true)
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",h,-math.sin(self.heading)*horizontal,math.cos(self.heading)*horizontal,self.speed*math.sin(self.pitch))
    end
    return self
end
return A
