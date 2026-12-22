-- Mile Zero Air Station. VISE world_poi_catalog.hpp, POI 0xEF13DB66.
-- These are station POIs. Sector purposes and radii are VIMil gameplay settings.
local A={}
-- Optional surveyed door IDs take precedence over the location estimate.
A.doors={}
A.zones={
    {key="hq",name="General access",x=-7177.9,y=-6867.5,z=4.1,r=165,rule="General gates open to all, even off duty."},
    {key="north",name="North station",x=-7357.4,y=-6384.1,z=3.6,r=135,rule="General access for all ranks."},
    {key="motor",name="Motor pool",x=-7212.5,y=-7011,z=4.1,r=68,rule="On duty, Private or higher."},
    {key="flight",name="Flight operations",x=-6976.9,y=-6599.2,z=3.9,r=95,rule="On duty. Pilot test, Engineer II or Sergeant+."},
    {key="command",name="Station command",x=-7143,y=-7174.4,z=4.7,r=65,rule="On duty, Lieutenant or higher."},
    {key="east",name="East checkpoint",x=-6533.4,y=-6552.6,z=3.5,r=120,rule="General entry for all ranks."},
}
function A.allowed(z,s,r,duty)
    if z.key=="hq" or z.key=="north" or z.key=="east" then return true end
    if not duty then return false end
    local rank=s.rank(r)
    if z.key=="motor" then return rank>=2 end
    if z.key=="flight" then
        return rank>=4 or (r.path=="Pilot" and r.cert.circuit==true) or (r.path=="Engineer" and s.tier(r,"Engineer")>=2)
    end
    return z.key=="command" and rank>=6
end
-- Limit queries to a corridor around the station points. Restricted sectors take
-- precedence inside the shared HQ radius. Unrelated objects outside it are ignored.
function A.sector(p,pad)
    if not p or p.z< -5 or p.z>40 then return nil end
    local margin=pad or 0
    for i=#A.zones,1,-1 do
        local z=A.zones[i]
        if (p.x-z.x)^2+(p.y-z.y)^2<=(z.r+margin)^2 then return z end
    end
    for _,pair in {{1,2},{1,4},{2,4},{3,5},{4,6}} do
        local a,b=A.zones[pair[1]],A.zones[pair[2]]
        local dx,dy=b.x-a.x,b.y-a.y
        local u=math.clamp(((p.x-a.x)*dx+(p.y-a.y)*dy)/(dx*dx+dy*dy),0,1)
        if (p.x-a.x-u*dx)^2+(p.y-a.y-u*dy)^2<=(110+margin)^2 then return A.zones[1] end
    end
    return nil
end
local function native(name,sig,...)
    local ok,v=pcall(vise.native.call,name,sig,...)
    if not ok then
        if not A.failed then vise.log("VIMil | access unavailable: "..name.." "..tostring(v)) end
        A.failed=true
        return nil
    end
    return v
end
local function request(id,locked)
    native("OBJECT::_REQUEST_SET_DOOR_FLAGS","u64,b,i32,i32,i32->",id,true,1,if locked then 1 else 0,0)
end
local function ratio(id,value)
    native("OBJECT::_SET_DOOR_OPEN_RATIO","u64,f32,b,i32->",id,value,false,2)
end
function A.new(s,r,w,notify)
    local self={active={},timer=0,seen={}}
    local hit,point,normal,entity=buffer.create(16),buffer.create(16),buffer.create(16),buffer.create(16)
    local function restore(id,a)
        if a.opened then ratio(id,a.original) end
        if a.changed then
            native("OBJECT::_CLEAR_DOOR_FLAGS_REQUEST","u64,b->",id,true)
            if native("OBJECT::_IS_LOCKED_DOOR","u64->b",id)==(not a.locked) then
                request(id,a.locked)
            end
        end
        if a.closed then ratio(id,a.original) end
        self.active[id]=nil
    end
    function self:clear()
        for id,a in self.active do restore(id,a) end
        self.last=nil
    end
    local low=false
    local function detect(p)
        low=not low
        local dist=if w.riding then 20 else 5
        local z=p.z+(if low then 0.05 else 0.55)
        local ray=native("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE",
            "v3,v3,i32,h,i32->i32",p.x,p.y,z,p.x-math.sin(p.h)*dist,p.y+math.cos(p.h)*dist,z,-1,w.riding or w.me,4)
        if not ray or ray==0 then return end
        buffer.fill(hit,0,0)
        buffer.fill(entity,0,0)
        local status=native("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->i32",ray,hit,point,normal,entity,false)
        if status~=2 or buffer.readi32(hit,0)==0 then return end
        local h=buffer.tostring(entity)
        if not native("ENTITY::IS_ENTITY_AN_OBJECT","h->b",h) then return end
        local pos={x=buffer.readf32(point,0),y=buffer.readf32(point,4),z=buffer.readf32(point,8)}
        local zone=A.sector(pos)
        if not zone then return end
        -- The game's lookup assumes a door component exists. A generic object
        -- (including scenery at a gate) can fault inside the native.
        if native("OBJECT::_IS_PROP_A_DOOR","h->b",h)~=true then
            if not self.seen[h] then
                self.seen[h]=true
                vise.log(string.format("VIMil | Mile Zero non-door %s at %.1f %.1f %.1f",
                    tostring(native("ENTITY::GET_ENTITY_MODEL","h->u64",h)),pos.x,pos.y,pos.z))
            end
            return
        end
        local id=native("OBJECT::_GET_DOOR_FROM_ENTITY","h->u64",h)
        if type(id)~="string" or not id:match("^0[xX]%x+$") or id:match("^0[xX]0+$") or id:sub(3):lower()==string.rep("f",16) then return end
        local key=A.doors[id]
        if key then
            for _,z in A.zones do if z.key==key then zone=z break end end
        end
        return id,pos,zone
    end
    function self:tick(dt,duty,enabled)
        self.timer-=dt
        if self.timer>0 then return end
        local p=w.pos
        local near=A.sector(p,22)
        if near and self.area~=near.key then
            vise.log(string.format("VIMil | Mile Zero sector %s at %.1f %.1f %.1f",near.key,p.x,p.y,p.z))
        end
        self.area=near and near.key
        self.timer=if near then 0.32 else 1
        for id,a in self.active do
            local range=(p.x-a.pos.x)^2+(p.y-a.pos.y)^2
            if not near or range>28^2 or A.allowed(a.zone,s,r,duty)~=a.allow then
                restore(id,a)
                if self.last==id then self.last=nil end
            elseif a.allow and not a.done then
                a.attempts=(a.attempts or 0)+1
                if native("OBJECT::_IS_LOCKED_DOOR","u64->b",id)==false then
                    if math.abs(a.original)<0.8 then ratio(id,1) a.opened=true end
                    a.done=true
                elseif a.attempts>=5 then
                    a.done=true
                    notify("Clearance granted. Door remains locked.")
                    vise.log("VIMil | locked after clearance "..id)
                end
            end
        end
        if not near or not enabled or A.failed then return end
        if native("ENTITY::IS_ENTITY_IN_AIR","h->b",w.riding or w.me) then return end
        local id,pos,zone=detect(p)
        if not id or self.active[id] then return end
        local locked=native("OBJECT::_IS_LOCKED_DOOR","u64->b",id)
        local original=native("OBJECT::_GET_DOOR_OPEN_RATIO","u64->f32",id)
        if type(locked)~="boolean" or type(original)~="number" or not (math.abs(original)<=1) then return end
        local allow=A.allowed(zone,s,r,duty)
        local a={pos=pos,zone=zone,locked=locked,original=original,changed=locked==allow,allow=allow}
        self.active[id]=a
        if not self.seen[id] then
            vise.log(string.format("VIMil | Mile Zero %s %s at %.1f %.1f %.1f",zone.key,id,pos.x,pos.y,pos.z))
            self.seen[id]=true
        end
        if not allow and math.abs(original)>0.05 and not locked then
            ratio(id,0)
            a.closed=true
        end
        if a.changed then request(id,not allow) end
        if self.last~=id then
            self.last=id
            notify(zone.name..(if allow then " / Access approved" else " / "..zone.rule))
        end
    end
    return self
end
return A
