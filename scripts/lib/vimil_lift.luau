-- Local fork lock for loose loads. Never edit vehicle handling or world mass.
local L={}
local stairs="0x5FEEDF1C7720A0B6" -- vise-validate: model-hash
L.model="0x1E24E10BAA8F013A" -- vise-validate: model-hash
function L.new(w,api,notify)
    local self={}
    local call=api.call
    local hit,point,normal,entity=buffer.create(16),buffer.create(16),buffer.create(16),buffer.create(16)
    local function probe(p,side,height,reach,endHeight)
        local a,b=api.point(p,side,0.85,height),api.point(p,side,reach or 4.3,endHeight or height)
        local ray=call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE",
            "v3,v3,i32,h,i32->i32",a.x,a.y,a.z,b.x,b.y,b.z,-1,w.riding,4)
        if not ray or ray==0 then return end
        buffer.fill(hit,0,0)
        buffer.fill(entity,0,0)
        if call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->i32",ray,hit,point,normal,entity,false)~=2
            or buffer.readi32(hit,0)==0 then return end
        local h=buffer.tostring(entity)
        if h==w.riding or not api.valid(h) then return end
        local kind=call("ENTITY::GET_ENTITY_TYPE","h->u32",h)
        if kind==2 or kind==3 then return h,kind end
    end
    local function empty(h)
        return not api.valid(call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h))
            and call("VEHICLE::GET_VEHICLE_NUMBER_OF_PASSENGERS","h->i32",h)==0
    end
    local function move(q,p,height)
        local at=api.point(p,q.right,q.ahead,q.up+height)
        call("ENTITY::SET_ENTITY_ROTATION","h,v3,i32,b->",q.h,q.pitch,q.bank,p.h+q.yaw,2,true)
        call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET","h,v3,b,b,b,f32->",q.h,at.x,at.y,at.z,false,false,false,0)
    end
    function self:drop()
        local q=self.load
        self.load=nil
        if not q or not api.same(q.h,q.model) then return end
        local p=api.position(q.fork)
        if p and api.same(q.fork,L.model) then move(q,p,0.03) end
        call("ENTITY::SET_ENTITY_VELOCITY","h,v3->",q.h,0,0,0)
        call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",q.h,true,true,false)
        call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",q.h,false)
        if q.vehicle then call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY","h,b,i32,b->b",q.h,true,0,true) end
    end
    local function pickup(p)
        local h,kind
        for _,z in {-0.35,0.18,0.88} do
            for _,x in {0,-0.63,0.63} do
                h,kind=probe(p,x,z)
                if h then break end
            end
            if h then break end
        end
        -- The Mile Zero mobile stairs have a hollow centre and widely spaced
        -- wheels. Only extend pickup for the model observed on the apron.
        if not h then
            for _,scan in {{0.25,0.25},{1.4,1.4},{-0.35,-0.35},{4.8,-0.3}} do
                for _,side in {0,-0.75,0.75,-1.3,1.3} do
                    local candidate,k=probe(p,side,scan[1],7,scan[2])
                    if k==3 and api.same(candidate,stairs) then
                        h,kind=candidate,k
                        break
                    end
                end
                if h then break end
            end
        end
        if not h then notify("Face the stairs within 7 m or move closer to cargo") return end
        local at=api.position(h)
        if (w.column and w.column.active) or (w.asset and h==w.asset.h and w.asset.loan) then notify("Mission load protected") return end
        local stair=kind==3 and api.same(h,stairs)
        if not at or api.distance(at,p)>16 or call("ENTITY::IS_ENTITY_ATTACHED","h->b",h)
            or (kind==2 and not empty(h)) or (call("ENTITY::GET_ENTITY_SPEED","h->f32",h) or 100)>(if stair then 3 else 1) then
            notify("Load must be empty, detached and stopped") return
        end
        local pitch,bank,yaw=call("ENTITY::GET_ENTITY_ROTATION","h,i32->v3",h,2)
        local model=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
        if not yaw or not model then notify("Unable to lock load") return end
        local dx,dy=at.x-p.x,at.y-p.y
        self.load={h=h,model=model,fork=w.riding,vehicle=kind==2,height=0.35,
            right=dx*math.cos(p.h)+dy*math.sin(p.h),ahead=dy*math.cos(p.h)-dx*math.sin(p.h),
            up=at.z-p.z,pitch=pitch,bank=bank,yaw=yaw-p.h}
        call("ENTITY::FREEZE_ENTITY_POSITION","h,b->",h,true)
        call("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",h,false,false,false)
        if api.log then
            api.log(string.format("VIMil | lift lock %s offset %.1f %.1f %.1f",model,self.load.right,self.load.ahead,self.load.up))
        end
        notify("Forks locked / D-pad up or down to adjust")
    end
    function self:tick(dt,input,action,busy)
        if self.last~=w.riding then
            self:drop()
            self.last=w.riding
            self.fork=w.riding and api.same(w.riding,L.model)
        end
        self.status=nil
        if not self.fork or call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",w.riding)~=w.me then self:drop() return end
        local p=api.position(w.riding)
        if not p then self:drop() return end
        if action and not busy then
            if (call("ENTITY::GET_ENTITY_SPEED","h->f32",w.riding) or 100)>1.5 then notify("Stop before handling cargo")
            elseif self.load then self:drop() notify("Load placed")
            else pickup(p) end
        end
        local q=self.load
        self.status="F5 / RB + X   Lock cargo"
        if not q then return end
        if not api.same(q.h,q.model) or (q.vehicle and not empty(q.h)) then self:drop() return end
        if not busy then
            local up=input.pad_is_down("DPAD_UP") or input.is_down("UP")
            local down=input.pad_is_down("DPAD_DOWN") or input.is_down("DOWN")
            q.height=math.clamp(q.height+dt*(if up then 1.6 elseif down then -1.6 else 0),0.03,4)
        end
        move(q,p,q.height)
        q.check=(q.check or 0)-dt
        if q.check<=0 then
            q.check=0.5
            local at=api.position(q.h)
            if not at or api.distance(at,api.point(p,q.right,q.ahead,q.up+q.height))>1.5 then
                self:drop()
                notify("This scenery cannot be moved")
                return
            end
        end
        self.status=string.format("%.1f m   D-pad lift   F5 / RB + X place",q.height)
    end
    return self
end
return L
