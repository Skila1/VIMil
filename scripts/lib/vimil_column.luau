-- One mission owns its vehicles, crew, hostile contacts and aircraft.
local C={}
local mesa="0xBFB1B6CF400D352A" -- vise-validate: model-hash
local truck="0x81BDC927EE9C8D03" -- vise-validate: model-hash
local heli="0x964E35F77D2E6F77" -- vise-validate: model-hash
local jet="0x6C0088BE0B1440A1" -- vise-validate: model-hash
local soldier="0x3FDCA8BFD9F800AE" -- vise-validate: model-hash
local gang="0xB71CA950F8EADFE5" -- vise-validate: model-hash

function C.new(w,api,notify)
    local call,valid,position,crew=api.call,api.valid,api.position,api.crew
    local self={members={},units={},targets={}}
    local function live(h)
        return valid(h) and not call("PED::IS_PED_DEAD_OR_DYING","h,b->b",h,true)
    end
    local function driver(h) return call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h) end
    local function ground(p)
        local z,ok=api.ground(p.x,p.y,p.z,p.z)
        if not ok or math.abs(z-p.z)>4 then return false end
        local water=buffer.create(16)
        if call("WATER::GET_WATER_HEIGHT_NO_WAVES","v3,buf->b",p.x,p.y,z+3,water)
            and buffer.readf32(water,0)>=z-0.15 then return false end
        p.z=z+0.45
        return true
    end
    local function freeModel(u)
        if u.request then call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",u.model) u.request=nil end
    end
    function self:clear()
        if not self.active then return end
        self.active=false
        crew:cleanup("delete")
        for _,u in self.units do
            freeModel(u)
            local h=u.h
            if h and #h==16 and api.same(h,u.model) then
                call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,false)
                call("VEHICLE::SET_VEHICLE_HANDBRAKE","h,b->",h,false)
                local b=buffer.create(16)
                buffer.writestring(b,0,h,16)
                if h~=w.riding and not valid(driver(h)) and call("VEHICLE::GET_VEHICLE_NUMBER_OF_PASSENGERS","h->i32",h)==0 then
                    call("VEHICLE::DELETE_VEHICLE","buf->",b)
                else
                    call("ENTITY::SET_VEHICLE_AS_NO_LONGER_NEEDED","buf->",b)
                end
            end
        end
        table.clear(self.units)
        table.clear(self.members)
        table.clear(self.targets)
    end
    function self:start(id,h)
        local p=position(h)
        if not p or driver(h)~=w.me or (call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or 100)>1.5 then return false end
        local slots={}
        for i=1,2 do
            local u={model=if i==1 and id=="escort" then truck else mesa}
            for _,side in {0,6,-6,12,-12} do
                local at=api.point(p,side,-13*i)
                at.h=p.h
                if ground(at) and not api.occupied(w.me,at,4) and not api.find(at,u) then u.at=at break end
            end
            if not u.at then return false end
            table.insert(slots,u)
        end
        self.active,self.lead,self.units=true,h,slots
        self.time,self.orders,self.away=0,0,0
        self.air,self.ambush,self.target,self.sent=nil,nil,nil,nil
        self.trail={p}
        self.team={}
        return true
    end
    local function recruit(u,seat)
        -- The ped director resolves the nearest new model. Give the seats
        -- distinct spawn points and stage pilots inside the streamed area.
        local p=api.point(if u.air then w.pos else u.at,if seat==-1 then -3 else 3,
            if u.air then -8 else 0,if u.air then 7 else 0.4)
        crew:spawn_async({model=soldier,x=p.x,y=p.y,z=p.z,heading=u.at.h,snap_ground=false,
            visible=false,search_radius=3,mission_entity=true,behavior="none",loadout=0xADBC0C67},function(h)
            if not self.active or not valid(h) or not api.same(u.h,u.model) then return end
            self.members[h]=true
            if seat==-1 then u.driver=h else u.gunner=h end
            call("PED::SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,api.military)
            call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,true)
            api.protect(h,false,api.player)
            call("PED::SET_PED_INTO_VEHICLE","h,h,i32->",h,u.h,seat)
            call("ENTITY::SET_ENTITY_VISIBLE","h,b->",h,true)
        end)
    end
    local function prepare(u)
        if not u.request then
            call("STREAMING::REQUEST_MODEL","u64->",u.model)
            u.request=self.time
        end
        if self.time-u.request>16 then freeModel(u) return "Crew or vehicle unavailable" end
        local p=u.at
        if not u.sent then
            if not call("STREAMING::HAS_MODEL_LOADED","u64->b",u.model) then return end
            if api.occupied(w.me,p,if u.air then 12 else 4) or api.find(p,u) then return "Convoy staging area blocked" end
            u.sent=call("VISE::_CREATE_VEHICLE","u64,v3,f32->i32",u.model,p.x,p.y,p.z,p.h)==1
            return
        end
        if not u.h then
            local h=api.find(p,u)
            if not h or h==self.lead or valid(driver(h)) then return end
            for _,other in self.units do if other.h==h then return end end
            local at=position(h)
            if not at or api.distance(p,at)>(if u.air then 11 else 7) then return end
            u.h=h
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",h,true,true)
            call("ENTITY::SET_ENTITY_VISIBLE","h,b->",h,true)
            call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
            recruit(u,-1)
            if u.model~=jet then recruit(u,0) end
            return
        end
        if not api.same(u.h,u.model) then return "Vehicle lost during assembly" end
        if not live(u.driver) or (u.model~=jet and not live(u.gunner)) then return end
        if driver(u.h)~=u.driver then
            if not valid(driver(u.h)) then call("TASK::TASK_WARP_PED_INTO_VEHICLE","h,h,i32->",u.driver,u.h,-1) end
            return
        end
        if u.gunner and call("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",u.h,0)~=u.gunner then
            call("TASK::TASK_WARP_PED_INTO_VEHICLE","h,h,i32->",u.gunner,u.h,0)
            return
        end
        freeModel(u)
        u.ready=true
        call("ENTITY::SET_ENTITY_DYNAMIC","h,b->",u.h,true)
        call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",u.h,false)
        call("VEHICLE::SET_VEHICLE_ENGINE_ON","h,b,b,b->",u.h,true,true,false)
        if u.model==heli then call("VEHICLE::SET_HELI_BLADES_FULL_SPEED","h->",u.h)
        elseif u.model==jet then
            call("VEHICLE::CONTROL_LANDING_GEAR","h,i32->",u.h,0)
            call("VEHICLE::SET_VEHICLE_FORWARD_SPEED","h,f32,b->",u.h,80,false)
        else
            call("VEHICLE::SET_VEHICLE_HANDBRAKE","h,b->",u.h,true)
            u.parked=true
        end
        notify(if u.air then u.air.." on station" else "Convoy / Driver and gunner seated")
    end
    function self:observe(h)
        if not self.active or self.members[h] or self.targets[h] or w.people[h] or h==w.me then return end
        local p=position(h)
        if not p or api.distance(p,w.pos)>150 or not live(h) then return end
        local hostile=call("PED::IS_PED_IN_COMBAT","h,h->b",h,w.me)
            or call("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY","h,h,b,b->b",self.lead,h,true,true)
        if not hostile then
            for _,u in self.units do
                if u.ready and not u.air and (call("PED::IS_PED_IN_COMBAT","h,h->b",h,u.driver)
                    or call("PED::IS_PED_IN_COMBAT","h,h->b",h,u.gunner)
                    or call("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY","h,h,b,b->b",u.h,h,true,true)) then
                    hostile=true break
                end
            end
        end
        if hostile then self.targets[h]=self.time end
    end
    local function ambush(p)
        self.ambush=true
        for _,side in {-1,1,-1,1} do
            local at=api.point(p,side*math.random(13,24),math.random(21,45))
            if not ground(at) or api.occupied(w.me,at,1.5) then continue end
            crew:spawn_async({model=gang,x=at.x,y=at.y,z=at.z,heading=p.h+math.pi,
                snap_ground=true,visible=true,mission_entity=true,behavior="none",loadout=0xADBC0C67},function(h)
                if not self.active or not live(h) then return end
                self.targets[h]=self.time
                local victim=if self.units[1].model==truck then self.units[1].driver else w.me
                call("TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",h,victim,0,16,6000,0)
            end)
        end
    end
    local function reinforce()
        for i=1,2 do
            local pos=position(self.units[i].h)
            if not pos then continue end
            for _,side in {-1,1} do
                local at=api.point(pos,side*3,-1)
                if not ground(at) or api.occupied(w.me,at,1) then continue end
                crew:spawn_async({model=soldier,x=at.x,y=at.y,z=at.z,heading=pos.h,snap_ground=true,
                    visible=true,mission_entity=true,behavior="none",loadout=0xADBC0C67},function(h)
                    if not self.active or not live(h) then return end
                    self.members[h]=true
                    call("PED::SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,api.military)
                    api.protect(h,false,api.player)
                    table.insert(self.team,h)
                end)
            end
        end
    end
    local function contact(p)
        local best=180
        self.target=nil
        for h,start in self.targets do
            local at=position(h)
            local distance=if at then api.distance(at,p) else 999
            if distance>200 or not live(h) or self.time-start>60 then self.targets[h]=nil
            elseif distance<best then best=distance self.target=h end
        end
        if self.target and not self.air then
            self.air=true
            reinforce()
            notify("Convoy under attack / Dispatching Buzzard and LAZER")
            for _,kind in {"Buzzard","LAZER"} do
                local fast=kind=="LAZER"
                local at=api.point(p,if fast then -105 else 50,if fast then -125 else -40,if fast then 115 else 55)
                at.h=p.h
                table.insert(self.units,{at=at,air=kind,model=if fast then jet else heli})
            end
        end
        if self.target and (self.sent~=self.target or self.time>=self.retry) then
            self.sent,self.retry=self.target,self.time+2
            local enemies={}
            for h in self.targets do table.insert(enemies,h) end
            for i,h in self.team do
                if live(h) then
                    call("TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",h,enemies[(i-1)%#enemies+1],0,16,6000,0)
                end
            end
        end
    end
    local function fire(u,at,p)
        local target=self.target
        if not target then return end
        local to=position(target)
        if not to then return end
        if live(u.gunner) then
            call("TASK::TASK_VEHICLE_SHOOT_AT_PED","h,h,f32->",u.gunner,target,20)
        end
        if not u.air or api.distance(to,p)<22 then return end
        for _,other in self.units do
            if other.air then continue end
            local pos=position(other.h)
            if pos and api.distance(to,pos)<18 then return end
        end
        local dx,dy=to.x-at.x,to.y-at.y
        if u.model==jet and dy*math.cos(at.h)-dx*math.sin(at.h)<0.8*math.sqrt(dx*dx+dy*dy) then return end
        call("TASK::TASK_VEHICLE_SHOOT_AT_COORD","h,v3,f32->",u.driver,to.x,to.y,to.z,5)
    end
    local function fly(u,at,p,dt)
        local fast=u.model==jet
        local center=(self.target and position(self.target)) or p
        local angle=self.time*(if fast then 0.45 else -0.27)
        local radius=if fast then 178 else 49
        local x=center.x+math.cos(angle)*radius-at.x
        local y=center.y+math.sin(angle)*radius-at.y
        local z=center.z+(if fast then 125 else 54)-at.z
        local yaw=math.atan2(-x,y)
        local speed=if fast then 88 else math.clamp(math.sqrt(x*x+y*y)*0.75,4,48)
        if fast and self.target then
            -- Inbound firing pass followed by a climbing break before the load.
            local range=api.distance(at,center)
            if range<132 then u.breaking=true end
            if range>225 then u.breaking=false end
            if u.breaking then yaw=at.h z=center.z+145-at.z
            else yaw=math.atan2(at.x-center.x,center.y-at.y) z=center.z+78-at.z end
        elseif self.target then yaw=math.atan2(at.x-center.x,center.y-at.y) end
        local change=math.atan2(math.sin(yaw-at.h),math.cos(yaw-at.h))
        yaw=at.h+math.clamp(change,-dt*1.8,dt*1.8)
        local vz=math.clamp(z*0.7,-24,22)
        call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",u.h,if fast then math.atan2(vz,speed) else 0,
            if fast then math.clamp(change,-0.65,0.65) else 0,yaw,2,true)
        local travel=if fast then yaw else math.atan2(-x,y)
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",u.h,-math.sin(travel)*speed,math.cos(travel)*speed,vz)
    end
    local function follow(u,at,ahead,dest)
        local gap=api.distance(at,ahead)
        if gap<9 or (gap<16 and api.distance(at,dest)<4) then
            if not u.parked then
                call("VEHICLE::BRING_VEHICLE_TO_HALT","h,f32,i32,b,b->",u.h,4,3,false,false)
                call("VEHICLE::SET_VEHICLE_HANDBRAKE","h,b->",u.h,true)
                u.parked=true
            end
            return
        end
        if u.parked then
            call("VEHICLE::SET_VEHICLE_HANDBRAKE","h,b->",u.h,false)
            u.parked=false
        end
        if self.time<(u.nextDrive or 0) then return end
        u.nextDrive=self.time+0.9
        call("TASK::TASK_VEHICLE_DRIVE_TO_COORD","h,h,v3,f32,i32,u64,i32,f32,f32->",
            u.driver,u.h,dest.x,dest.y,dest.z,math.clamp((gap-6)*1.4,6,40),1,0,1074528293,2,8)
    end
    function self:tick(dt,j,s)
        self.time+=dt
        crew:tick(dt)
        self.orders-=dt
        local order=self.orders<=0
        if order then self.orders=0.5 end
        local p=position(self.lead)
        if not p or call("VEHICLE::IS_VEHICLE_DRIVEABLE","h,b,b->b",self.lead,false,false)==false then return "Lead vehicle lost" end
        for i=1,2 do
            local u=self.units[i]
            if not u.ready then
                s.columnWait="Hold position / Assembling unit "..i.." of 2"
                if api.distance(p,self.trail[1])>12 then return "Left the staging area" end
                if order then return prepare(u) end
                return
            end
        end
        if order then
            if j.id~="drill" and j.stage>=2 and not self.ambush then ambush(p) end
            contact(p)
            if api.distance(p,self.trail[1])>=3 then
                table.insert(self.trail,1,p)
                if #self.trail>16 then table.remove(self.trail) end
            end
        end
        local ahead=p
        local gap=0
        local staging=false
        for i,u in self.units do
            if u.failed then continue end
            if not u.ready then
                if order and not staging then
                    staging=true
                    local why=prepare(u)
                    if why then
                        u.failed=true
                        if u.h and api.same(u.h,u.model) then call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",u.h,false) end
                        notify(u.air.." unavailable / "..why)
                    end
                end
                continue
            end
            local at=position(u.h)
            if not at or not api.same(u.h,u.model) or not live(u.driver)
                or call("VEHICLE::IS_VEHICLE_DRIVEABLE","h,b,b->b",u.h,false,false)==false then
                if u.air then u.failed=true continue end
                return if u.model==truck then "Cargo truck lost" else "Escort lost"
            end
            if driver(u.h)~=u.driver then
                if u.air then u.failed=true continue end
                return "Convoy driver lost"
            end
            if u.air then
                fly(u,at,p,dt)
            else
                gap=math.max(gap,api.distance(at,ahead))
                if order then
                    local dest=api.point(ahead,0,-11)
                    for _,point in self.trail do
                        if api.distance(point,ahead)>=10 and api.distance(point,at)<api.distance(at,ahead) then
                            dest=point break
                        end
                    end
                    follow(u,at,ahead,dest)
                end
                ahead=at
            end
            if order then fire(u,at,p) end
        end
        if gap>38 then s.columnWait="Regroup / Gap "..math.floor(gap).." m" end
        if self.target then s.columnWait="Contact / Defend the convoy" end
        self.away=if gap>160 then self.away+dt else 0
        if self.away>30 then return "Column separated for 30 seconds" end
    end
    return self
end
return C
