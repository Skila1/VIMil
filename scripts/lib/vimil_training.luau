-- Pure training logic, shared by the flight deck, field HUD and tests.
local T={}
T.questions={
    {"You are relieving another shift. What comes first?",{"Sign for uninspected equipment","Review the handover and open faults","Close every pending job"},2},
    {"A vehicle fails inspection. How do you record it?",{"Mark unavailable and request service","Approve it anyway","Delete the log"},1},
    {"A flight has less fuel than required. What do you authorize?",{"A longer route","Immediate takeoff","Refueling and a new check"},3},
    {"A member reports a training injury. What takes priority?",{"Finish the course","Stop the exercise and arrange care","Change the score"},2},
    {"Two units claim the same assignment. What do you do?",{"Assign one lead and confirm the handover","Pay both immediately","Ignore the conflict"},1},
}
function T.point(base,right,ahead,up)
    local c,s=math.cos(base.h),math.sin(base.h)
    return {x=base.x+c*right-s*ahead,y=base.y+s*right+c*ahead,z=base.z+(up or 0)}
end
function T.distance(a,b)
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2)
end
-- Launch axis follows the aircraft at takeoff. Offsets are relative to
-- departure, while touchdown always checks Mile Zero independently.
local function course(origin,jet,advanced)
    local gates={}
    local scale=if jet then 1.65 else 1
    local function gate(label,x,y,height,move)
        local p=T.point(origin,x*scale,y*scale,0)
        p.z=height
        table.insert(gates,{label=label,mode="air",point=p,hold=0,
            radius=if advanced then (if jet then 135 else 92) else (if jet then 185 else 130),move=move})
    end
    if advanced then
        gate("Climb out",0,950,310,if jet then "climb" else nil)
        gate("Left slalom",-380,1780,355)
        gate("Right slalom",220,2800,340)
        gate("Descending turn",1150,3030,190,if jet then "dive" else nil)
        gate("Low pass",1880,2250,130,if jet then "fast" else nil)
        gate("Pull up",1780,1090,390,if jet then "climb" else nil)
        gate("Return turn",970,220,350)
        gate("Level exit",0,0,260,"level")
    else
        gate("Departure",0,850,155)
        gate("Climbing turn",420,1660,235)
        gate("Crosswind",1360,1890,260)
        gate("Downwind",1930,980,220)
        gate("Base turn",1460,30,190)
        gate("Home straight",520,-220,155)
    end
    return gates
end
function T.flight(id)
    return id=="circuit" or id=="training" or id=="intercept"
end
local function landing(j)
    j.route={{label="Return to Mile Zero",mode="land",point=j.base,radius=150,hold=2}}
    j.stage=1
    j.held=0
end
local function fly(j,s,dt)
    local function prompt(msg)
        j.prompt=msg
        j.distance=T.distance(s.pos,j.route[j.stage].point)
    end
    if not s.driver then
        j.stopped=0
        prompt("Pilot the assigned aircraft")
        return
    end
    if not j.launched then
        if not s.airborne then prompt("Take off to start the clock") return end
        j.launched=true
        j.route=course(s.assetPos or s.pos,j.jet,false)
        j.stage=1
        j.elapsed=0
        prompt("Fly through the gold rings")
        return "advance"
    end
    if not s.airborne then
        local home=s.atStation
        if home==nil then home=T.distance(s.pos,j.base)<=150 end
        j.stopped=if home and s.speed<3 then (j.stopped or 0)+dt else 0
        prompt(if home then "Stop for 2 seconds to finish" else "Return to Mile Zero to finish")
        if j.stopped>=2 then
            j.done=true
            if not j.basicPassed then return "failed","Landed early. Flight cancelled." end
            return "complete"
        end
        return
    end
    j.stopped=0
    if j.choice then
        if not s.action then prompt("F5 / RB + X   Advanced   |   Land to finish") return end
        j.choice=false
        j.advanced=true
        j.route=course(s.assetPos or s.pos,j.jet,true)
        j.stage=1
        j.held=0
        prompt("Advanced course started")
        return "advance"
    end
    if j.advancedPassed then prompt("Land and stop at Mile Zero") return end
    local g=j.route[j.stage]
    local pitch=s.pitch or 0
    local msg="Fly through the ring"
    if g.move=="climb" then msg="Pull up through ring  /  nose up 12+ deg"
    elseif g.move=="dive" then msg="Dive through ring  /  nose down 8+ deg"
    elseif g.move=="fast" then msg="Fast pass  /  85+ m/s"
    elseif g.move=="level" then msg="Level out  /  pitch within 8 deg" end
    prompt(msg)
    if j.distance>g.radius or s.pos.z<60 then return end
    if s.speed<(if j.jet then 50 else 18) then prompt("Increase airspeed") return end
    if (g.move=="climb" and pitch<12) or (g.move=="dive" and pitch> -8)
        or (g.move=="fast" and s.speed<85) or (g.move=="level" and math.abs(pitch)>8) then return end
    if j.stage<#j.route then
        j.stage+=1
    else
        landing(j)
        if j.advanced then
            j.advancedPassed=true
            j.advancedTime=j.elapsed-j.basicTime
        else
            j.basicPassed=true
            j.basicTime=j.elapsed
            j.choice=true
        end
    end
    return "advance"
end
function T.route(id,base,span)
    local route={}
    local function add(label,mode,x,y,z,radius,seconds)
        table.insert(route,{label=label,mode=mode,point=T.point(base,x,y,z),radius=radius,hold=seconds})
    end
    if id=="basic" then
        -- Existing generator trailer on the Mile Zero apron. Start at the HQ side.
        for i=0,16 do
            local angle=math.pi+i*math.pi/8
            local r=span or 10
            local p={x=-7060+math.cos(angle)*r,y=-6905+math.sin(angle)*r*1.55,z=3.8}
            table.insert(route,{label=if i==0 then "Generator oval start" elseif i==16 then "Finish line" else "Generator oval",
                mode="foot",point=p,radius=math.min(2.7,r*0.24),hold=0})
        end
    elseif T.flight(id) then
        add("Take off at Mile Zero","launch",0,0,0,0,0)
    elseif id=="sentry" or id=="relief" then
        local size=if id=="sentry" then 55 else 80
        local mode=if id=="relief" then "team" else "foot"
        add("Report to post A",mode,0,size,0,7,2)
        add("Inspect post B",mode,size,0,0,7,3)
        add("Check the perimeter",mode,-size,0,0,7,3)
        add("Sign in at HQ",mode,0,0,0,9,2)
    elseif id=="convoy" or id=="escort" then
        local sign=if id=="escort" then -1 else 1
        add("Form up on the apron","drive",0,115,0,28,3)
        add("Secure the transfer point","drive",sign*80,315,0,40,4)
        add("Deliver the load","drive",sign*80,70,0,34,4)
        add("Return the column to HQ","drive",0,0,0,32,3)
    elseif id=="drill" or id=="recovery" then
        add("Stop at supply point","drive",0,130,0,23,3)
        if id=="recovery" then
            add("Exit and service the relay","foot",0,130,0,20,7)
        else
            add("Deliver stores","drive",100,50,0,23,3)
        end
        add("Park at HQ","drive",0,0,0,25,3)
    elseif id=="inspect" then
        add("Inspect front end","front",0,0,0,2.8,4)
        add("Inspect rear assembly","rear",0,0,0,2.8,4)
        add("Repair and certify","front",0,0,0,3,5)
    elseif id=="fuel" then
        add("Connect service line","pump",0,0,0,15,3)
        add("Meter fuel to 90-100%","meter",0,0,0,15,0)
        add("Disconnect and sign off","pump",0,0,0,15,3)
    else
        local far=if id=="rescue" then 450 else 780
        local alt=135
        add("Climb through departure gate","air",0,far,alt,185,0)
        if id=="rescue" then
            add("Hover above the rescue beacon","hover",280,350,55,65,5)
        else
            add("Cross gate two","air",far,far,alt,260,0)
            add("Cross delivery gate","air",far,0,alt,260,0)
        end
        add("Land and stop near HQ","land",0,0,0,130,3)
    end
    return route
end

function T.start(id,base,limit)
    return {id=id,jet=id=="intercept",route=T.route(id,base),stage=1,elapsed=0,held=0,limit=limit,base=base}
end
-- Inputs are a world snapshot. Only the final transition can grant a reward.
function T.step(job,s,dt)
    if job.done then return end
    job.elapsed+=dt
    if T.flight(job.id) then return fly(job,s,dt) end
    if job.limit and job.elapsed>job.limit then job.done=true return "failed","Time expired" end
    local obj=job.route[job.stage]
    local mode=obj.mode
    local dist=T.distance(s.pos,s.point or obj.point)
    job.distance=dist
    local good=dist<=obj.radius
    local reason="Move to the marker"
    if mode=="foot" or mode=="team" then
        if job.id=="basic" and not s.riding then reason="Run through the gold markers" end
        if s.riding then good=false reason="Continue on foot"
        elseif mode=="team" and not s.team then good=false reason="Keep your assigned teammate within 15 m" end
    elseif mode=="drive" or mode=="air" or mode=="land" or mode=="hover" then
        if s.columnWait then good=false reason=s.columnWait
        elseif not s.driver then good=false reason="Take the controls of the issued vehicle"
        elseif mode=="air" then
            if not s.airborne or s.pos.z<job.base.z+55 or s.speed<18 then
                good=false reason="Gain altitude and airspeed"
            end
        elseif mode=="hover" then
            if not s.airborne or s.speed>6 or math.abs(s.pos.z-obj.point.z)>22 then
                good=false reason="Hover at beacon height, under 6 m/s"
            end
        elseif s.speed>1.5 or s.airborne then good=false reason="Come to a stop on the ground" end
    else
        if s.riding or s.moving or s.engine or not s.point then
            good=false reason="Park, switch off and exit the issued vehicle"
        elseif mode=="meter" then
            if good then
                job.meter=(job.meter or 20)+dt*12
                reason="Use FIELD ACTION at 90-100%"
                if job.meter>100 then job.done=true return "failed","Meter limit exceeded. Restart the service." end
                if not s.action then job.prompt=reason return end
                if job.meter<90 then job.prompt="Too early. Wait for 90-100%." return end
            end
        end
    end
    job.held=if good then job.held+dt else 0
    job.prompt=if good then "Hold position" else reason
    if not good or job.held<obj.hold then return end
    job.held=0
    if job.stage==#job.route then
        job.done=true
        return "complete"
    end
    job.stage+=1
    if job.route[job.stage].mode=="meter" then job.meter=s.fuel or 20 end
    return "advance"
end
return T
