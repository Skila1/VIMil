-- Pure training logic, shared by the flight deck, field HUD and tests.
local T={}
T.questions={
    {"You are relieving another shift. What comes first?",{"Sign for uninspected equipment","Review the handover and open faults","Close every pending job"},2},
    {"A vehicle fails inspection. How do you record it?",{"Mark unavailable and request service","Approve it anyway","Delete the log"},1},
    {"A flight has less fuel than required. What do you authorize?",{"A longer route","Immediate takeoff","Refueling and a new check"},3},
    {"A member reports a training injury. What takes priority?",{"Finish the course","Stop the exercise and arrange care","Change the score"},2},
    {"Two units claim the same assignment. What do you do?",{"Assign one lead and confirm the handover","Pay both immediately","Ignore the conflict"},1},
}
function T.sim(exam)
    return {exam=exam,x=0,z=90,roll=0,climb=0,speed=56,t=0,stage=1,score=0,
        gates=if exam then {{30,112},{-20,100},{18,75},{0,45},{0,12}} else {{15,100},{-12,85},{0,54},{0,18}}}
end
function T.fly(f,dt,stick,pitch,throttle)
    if f.done then return end
    dt=math.min(dt,0.1)
    f.t+=dt
    f.speed=math.clamp(f.speed+throttle*dt*14,26,90)
    f.roll+=(stick*32-f.roll)*math.min(1,dt*4)
    f.climb+=(pitch*12-f.climb)*math.min(1,dt*3)
    f.x+=dt*(f.roll*0.62+(if f.exam then math.sin(f.t*0.6)*2.2 else 0))
    f.z+=dt*f.climb
    if f.z<0 or f.z>190 or math.abs(f.x)>145 then
        f.done=true
        f.reason="Outside the training envelope"
        return
    end
    local gate=f.gates[f.stage]
    local span=if f.exam then 6 else 8
    f.remaining=f.stage*span-f.t
    local last=f.stage==#f.gates
    f.limit=if f.exam then 10 else 17
    f.speedLo=if last then 32 else 43
    f.speedHi=if last then 48 else 72
    f.aligned=math.abs(f.x-gate[1])<=f.limit and math.abs(f.z-gate[2])<=f.limit
        and f.speed>=f.speedLo and f.speed<=f.speedHi and (not last or math.abs(f.roll)<10)
    if f.remaining<=0 then
        if f.aligned then f.score+=1 end
        f.feedback=if f.aligned then "Gate cleared" else "Gate missed"
        if last then
            f.done=true
            f.passed=f.aligned and f.score>=#f.gates-1
            f.reason=if f.passed then "Approach complete" else "Missed approach. Clear the final gate and all but one gate."
        else
            f.stage+=1
        end
    end
end

function T.point(base,right,ahead,up)
    local c,s=math.cos(base.h),math.sin(base.h)
    return {x=base.x+c*right-s*ahead,y=base.y+s*right+c*ahead,z=base.z+(up or 0)}
end
function T.distance(a,b)
    return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2)
end
function T.route(id,base)
    local route={}
    local function add(label,mode,x,y,z,radius,seconds)
        table.insert(route,{label=label,mode=mode,point=T.point(base,x,y,z),radius=radius,hold=seconds})
    end
    if id=="basic" or id=="sentry" or id=="relief" then
        local size=if id=="basic" then 22 elseif id=="sentry" then 55 else 80
        local mode=if id=="relief" then "team" else "foot"
        add("Report to post A",mode,0,size,0,7,2)
        add("Inspect post B",mode,size,0,0,7,3)
        add("Check the perimeter",mode,-size,0,0,7,3)
        add("Sign in at HQ",mode,0,0,0,9,2)
    elseif id=="convoy" or id=="recovery" then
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
        local far=if id=="intercept" then 1500 elseif id=="rescue" then 450 else 780
        local alt=if id=="intercept" then 300 else 135
        add("Climb through departure gate","air",0,far,alt,if id=="intercept" then 270 else 185,0)
        if id=="rescue" then
            add("Hover above the rescue beacon","hover",280,350,55,65,5)
        else
            add("Cross gate two","air",far,far,alt,260,0)
            if id~="circuit" and id~="training" then add("Cross delivery gate","air",far,0,alt,260,0) end
        end
        add("Land and stop near HQ","land",0,0,0,130,3)
    end
    return route
end

function T.start(id,base,limit)
    return {id=id,route=T.route(id,base),stage=1,elapsed=0,held=0,limit=limit,base=base}
end
-- Inputs are a world snapshot. Only the final transition can grant a reward.
function T.step(job,s,dt)
    if job.done then return end
    job.elapsed+=dt
    if job.limit and job.elapsed>job.limit then job.done=true return "failed","Time expired" end
    local obj=job.route[job.stage]
    local mode=obj.mode
    local dist=T.distance(s.pos,s.point or obj.point)
    job.distance=dist
    local good=dist<=obj.radius
    local reason="Move to the marker"
    if mode=="foot" or mode=="team" then
        if s.riding then good=false reason="Continue on foot"
        elseif mode=="team" and not s.team then good=false reason="Keep your assigned teammate within 15 m" end
    elseif mode=="drive" or mode=="air" or mode=="land" or mode=="hover" then
        if not s.driver then good=false reason="Take the controls of the issued vehicle"
        elseif mode=="air" then
            if not s.airborne or s.pos.z<job.base.z+55 or s.speed<(if job.id=="intercept" then 65 else 18) then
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
