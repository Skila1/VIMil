-- VIMil | Service terminal for VISE
local UI=require("ui_kit")
local S=require("vimil_service")
local T=require("vimil_training")
local World=require("vimil_world")
local Render=require("vimil_display")
local Station=require("vimil_station")
local state=S.load(vise.storage.get("service_v1"))
local ctx={record=state,service=S,training=T,duty=false,clock=0,ready=false,tab=1,row=1,
    pages={"Service","Career","Academy","Orders","Fleet","Personnel","Log"},selection={}}
local function save() vise.storage.set("service_v1",state) end
local function notify(text)
    ctx.notice=text
    ctx.expires=ctx.clock+6
    vise.log("VIMil | "..text)
end
local w=World.new(S,T,state,notify,save)
ctx.world=w
local access=Station.new(S,state,w,notify)
local function award(...)
    local message=S.award(state,...)
    save()
    notify(message)
end
local function finish(reason)
    w.column:clear()
    if ctx.job and ctx.job.asset and ctx.job.asset.external and w.asset==ctx.job.asset then w:release() end
    ctx.job=nil
    ctx.target=nil
    w:mark(nil)
    if reason then notify(reason) end
end
local function standDown(fullReset)
    ctx.job,ctx.target,ctx.quiz=nil,nil,nil
    access:clear()
    ctx.duty=false
    w:cleanup(fullReset~=true)
    save()
    notify("Off duty. Service record saved.")
end
local function begin(id)
    if ctx.job or w.pending then notify("Finish the current job or delivery.") return end
    if not w:atBase() and not (T.flight(id) and Station.sector(w.pos) and w.pos.z<20) then
        notify("Return to HQ to start orders.") return
    end
    local j=S.jobs[id]
    local a=w.asset
    local locked=S.jobLock(state,id,a and a.v)
    if locked then notify(locked) return end
    if id=="relief" then
        if not w.buddy then notify("Muster a teammate first.") return end
        w.near=w.buddy
        w:order("follow")
    end
    if id=="inspect" and a.serviced then notify("Drive 500 m before the next scheduled service.") return end
    if id=="fuel" and a.fuel>=80 then notify("Tank above 80%. No service required.") return end
    if a and a.loan and not T.flight(id) and id~="basic" and id~="sentry" and id~="relief" then
        notify("Return the Academy loan before field jobs.") return
    end
    if j.path=="Pilot" and a.fuel<60 then notify("60% fuel required. Request ground service in Fleet.") return end
    if j.column and (w.riding~=a.h or not w.column:start(id,a.h)) then
        notify("Stop in the issued vehicle at HQ with 35 m clear behind")
        return
    end
    ctx.job=T.start(id,state.base,j.time)
    ctx.job.jet=id=="intercept"
    ctx.job.asset=if id~="basic" and id~="sentry" and id~="relief" then a else nil
    ctx.close=true
    notify(j.title.." started")
end
local function runJob(dt,action)
    local snapshot=w:field(dt,action)
    if w.startLesson then
        local lesson=w.startLesson
        w.startLesson=nil
        begin(lesson)
        ctx.close=ctx.open
    end
    local a=w.asset
    if a and snapshot.driver and a.serviced then
        a.travel=(a.travel or 0)+snapshot.speed*dt
        if a.travel>=500 then a.serviced=false end
    end
    local j=ctx.job
    if not j then return end
    if T.flight(j.id) and j.launched and not snapshot.driver then
        j.absent=(j.absent or 0)+dt
        if j.absent>3 then finish("Flight cancelled. Pilot left the aircraft.") return end
    else j.absent=0 end
    if j.id=="relief" and not w.buddy then finish("Team unavailable. Muster another teammate.") return end
    if j.asset and a~=j.asset then finish("Assignment cancelled. Vehicle unavailable.") return end
    if j.asset and S.jobs[j.id].path=="Pilot" and a.fuel<=0 then finish("Fuel reserve exhausted. Return for service.") return end
    if T.flight(j.id) then
        snapshot.atStation=Station.sector(snapshot.pos)~=nil and math.abs(snapshot.pos.z-state.base.z)<12
    end
    if S.jobs[j.id].column then
        local failure=w.column:tick(dt,j,snapshot)
        if failure then finish(failure) return end
    end
    local obj=j.route[j.stage]
    if obj.mode=="front" or obj.mode=="rear" then
        if snapshot.assetPos then snapshot.point=T.point(snapshot.assetPos,0,if obj.mode=="front" then 3 else -3) end
    elseif obj.mode=="pump" or obj.mode=="meter" then
        snapshot.point=snapshot.assetPos
    end
    local target=snapshot.point or obj.point
    if not ctx.target or T.distance(ctx.target,target)>3 then
        w:mark(target)
        ctx.target=target
    end
    if j.id=="basic" and not j.checked then
        if w:survey(j)=="blocked" then finish("Oval blocked. Clear the apron and retry.") end
        return
    end
    local event,reason=T.step(j,snapshot,dt)
    if event=="advance" then
        ctx.target=nil
        notify(j.route[j.stage].label)
    elseif event=="failed" then
        finish(reason)
    elseif event=="complete" then
        if j.id=="inspect" then
            if not w:repair() then finish("Repair not confirmed. Try again.") return end
            a.serviced,a.travel=true,0
        elseif j.id=="fuel" then
            a.fuel=100
        end
        local def=S.jobs[j.id]
        finish()
        local bonus=if j.advancedPassed then (if j.jet then 270 else 160) else 0
        local title=def.title
        if j.basicPassed then
            local key=if j.jet then "jet" else "plane"
            state.best=state.best or {}
            state.best[key]=math.min(state.best[key] or math.huge,j.basicTime)
            if j.advancedPassed then
                state.cert[key.."Advanced"]=true
                local k=key.."Advanced"
                state.best[k]=math.min(state.best[k] or math.huge,j.advancedTime)
            end
            title=string.format("%s %.1fs",if j.advancedPassed then key.." advanced" else title,j.advancedTime or j.basicTime)
        end
        award(j.id,title,def.xp+bonus,def.path,def.cert)
    end
end
local function groundService()
    local a=w.asset
    if ctx.job or not a or not a.v.air or not w:atBase() or w.riding then
        notify("Park an issued aircraft at HQ. Exit and close active orders.") return
    end
    if not w:serviceable() then notify("Stand beside the parked aircraft with its engine off.") return end
    if a.fuel>=80 then notify("No service required.") return end
    if state.credits<25 then notify("Use the Engineer refueling job for free.") return end
    state.credits-=25
    a.fuel=100
    save()
    notify("Ground crew filled the tank. 25 cr paid.")
end
local function academy(jet)
    if ctx.job or w.pending then notify("Finish your current orders first.") return end
    local id=if jet then "intercept" elseif state.cert.circuit then "training" else "circuit"
    if not Station.sector(w.pos) or math.abs(w.pos.z-state.base.z)>12 then
        notify("Start on the ground at Mile Zero.") return
    end
    if w.asset then begin(id) return end
    local v=S.fleet[if jet then 9 else 6]
    local lock=S.jobLock(state,id,v)
    if lock then notify(lock) return end
    if w.riding then
        if not w:useParked(v,id) then notify("Pilot the matching aircraft or request a loan on foot.") return end
        begin(id)
    else
        w:issue(v,id)
    end
end
local function quiz()
    if state.cert.command then notify("Commission already earned.") return end
    if not w:atBase() or ctx.job or w.riding then notify("Report to HQ on foot between assignments.") return end
    if S.rank(state)<5 then notify("Staff Sergeant rank required.") return end
    ctx.quiz={index=1,correct=0}
    ctx.row=1
end
local function answer(i)
    local q=ctx.quiz
    if i==T.questions[q.index][3] then q.correct+=1 end
    q.index+=1
    ctx.row=1
    if q.index>#T.questions then
        ctx.quiz=nil
        if q.correct>=4 then award("command","Command exam",100,nil,true)
        else notify(q.correct.."/5 correct. Four required. Review and retry.") end
    end
end

local function rows()
    local list={}
    local function add(label,tag,detail,fn)
        table.insert(list,{label=label,tag=tag or "",detail=detail,run=fn})
    end
    if ctx.quiz then
        local q=T.questions[ctx.quiz.index]
        for i,a in q[2] do add(a,tostring(i),q[1],function() answer(i) end) end
    elseif ctx.tab==1 then
        if not ctx.duty then
            add("Report for duty","JOIN","Start your shift anywhere, on foot or in a vehicle.",function()
                ctx.duty=true
                save()
                notify("On duty. "..(if state.cert.basic then "Choose Orders." else "Start Basic training in Academy."))
            end)
        else
            if ctx.job then
                add("Resume assignment","LIVE",S.jobs[ctx.job.id].title,function() ctx.close=true end)
                add("Cancel assignment","ABORT","Cancel without receiving pay.",function() finish("Assignment cancelled.") end)
                add("Route to objective","GPS","Set a waypoint to the current checkpoint.",function()
                    w:route(ctx.target or ctx.job.route[ctx.job.stage].point) ctx.close=true
                end)
            end
            add("End duty","SAVE","End active orders, release issued assets and save progress.",standDown)
        end
        add("Jet escort",if w.escort.enabled then "AUTO" else "OFF","Two Navy pilots join after liftoff. Select to toggle the escort for this session.",function()
            w.escort.enabled=not w.escort.enabled
            if not w.escort.enabled then w.escort:clear() end
            notify(if w.escort.enabled then "Automatic escort enabled" else "Escort dismissed")
        end)
        for _,z in Station.zones do
            local label=if z.key=="hq" then "Mile Zero Air Station" else z.name
            local status=if z.key=="hq" then "GPS" elseif Station.allowed(z,S,state,ctx.duty) then "OPEN" else "LOCKED"
            add(label,status,z.rule.." Select for GPS.",function() w:route(z) ctx.close=true notify("Route set to "..label) end)
        end
    elseif ctx.tab==2 then
        for _,path in S.order do
            local tier,title=S.tier(state,path)
            local nextTier=S.grades[tier+1]
            local detail=title.." / "..state.skills[path].." track XP. "
            if path=="Pilot" and tier==2 and not state.cert.circuit then detail..="Pass the live flight check to advance."
            elseif nextTier then detail..=(nextTier-state.skills[path]).." XP to "..S.paths[path][tier+1].."."
            else detail..="Top qualification." end
            add(path,if state.path==path then "ACTIVE" else "TIER "..tier,detail,function()
                if ctx.job then notify("Finish your assignment before transferring.") return end
                state.path=path save() notify("Career selected: "..path)
            end)
        end
        add("Promotion board","RANK",S.progress(state),function() notify(S.progress(state)) end)
    elseif not ctx.duty and ctx.tab~=7 then
        add("Report for duty","HQ","Open Service to start your shift.",function() ctx.tab=1 ctx.row=1 end)
    elseif ctx.tab==3 then
        add("Basic training",if state.cert.basic then "REPLAY" else "100 XP",S.jobs.basic.info,function() begin("basic") end)
        add("Convoy training","120 XP",S.jobs.drill.info,function() begin("drill") end)
        for _,jet in {false,true} do
            local key=if jet then "jet" else "plane"
            local best=state.best and state.best[key]
            local info=if jet then "Basic flight required. Fly the LAZER through climbs, dives and a fast pass." else "Pilot career. Fly six rings in the Mammatus. Land or continue with F5 / RB + X."
            add(if jet then "LAZER jet course" else "Mammatus flight course",if best then string.format("%.1fs",best) else "FLY",
                info.." Free loan on foot at base.",function() academy(jet) end)
        end
        add("Command exam",if state.cert.command then "PASSED" else "100 XP","Staff Sergeant or higher. Score at least four of five for a commission.",quiz)
    elseif ctx.tab==4 then
        for _,id in S.jobOrder do
            local j=S.jobs[id]
            if j.path==state.path and not T.flight(id) then
                local lock=S.jobLock(state,id,w.asset and w.asset.v)
                add(j.title,if lock then "LOCKED" else j.xp.." XP",j.info..(if lock then " "..lock else ""),function() begin(id) end)
            end
        end
    elseif ctx.tab==5 then
        if w.asset then
            add("Park and shut down","SERVICE",w.asset.v.name.." / Stop the engine before servicing.",function() w:park() end)
            if w.asset.v.air and not w.asset.loan then add("Ground crew refill","25 CR","Park at HQ, exit and stay beside the aircraft.",groundService) end
            add("Return vehicle","RELEASE","Release the current vehicle to the game. You keep its unlock.",function()
                if ctx.job or w.riding or w.pending then notify("Finish orders and exit the vehicle first.") return end
                w:release() notify("Vehicle released.")
            end)
        end
        for _,v in S.fleet do
            local lock=S.fleetLock(state,v)
            local cost=if state.owned[v.id] or v.cost==0 then "ISSUE" else v.cost.." CR"
            add(v.name,if lock then "LOCKED" else cost,lock or "Issue at HQ on foot. Face clear pavement. Paid unlocks are permanent.",function()
                if ctx.job or w.asset then notify("Return your current vehicle and finish orders first.") return end
                w:issue(v)
            end)
        end
    elseif ctx.tab==6 then
        add("Muster teammate","HQ","Request an assigned service member at HQ.",function() w:muster() end)
        for _,item in {{"Briefing","brief"},{"Follow me","follow"},{"Hold position","hold"},{"Resume patrol","patrol"},{"Dismiss","dismiss"}} do
            local who=w.near or w.buddy
            local person=who and w.people[who]
            add(item[1],if person then "READY" else "NO UNIT",if person then person.role.." / "..(person.order or "Available") else "Approach a service member or muster a teammate.",function() w:order(item[2]) end)
        end
    else
        for _,entry in state.history do add(entry,"",entry) end
        if #list==0 then add("No entries","","Complete training or an assignment to start your record.") end
    end
    return list
end
local panel={}
local function moveTab(direction)
    ctx.selection[ctx.tab]=ctx.row
    ctx.tab=(ctx.tab-1+direction)%#ctx.pages+1
    ctx.row=ctx.selection[ctx.tab] or 1
end
function panel:_opened()
    ctx.close=false
    ctx.open=true
    ctx.block=true
    ctx.shown=nil
end
function panel:_closed()
    ctx.open=false
    ctx.quiz=nil
    ctx.close=false
end
function panel:update(dt)
    local I=UI.input
    if ctx.close or not ctx.ready then return false end
    if not I.held("accept") and not I.held("back") then ctx.block=false end
    if not ctx.block and I.pressed("back") then
        if ctx.quiz then ctx.quiz=nil ctx.row=1 return true end
        return false
    end
    if not ctx.quiz then
        local bumpers=not w.riding and not vise.input.pad_just_pressed("Y")
        if I.pressed("left") or (bumpers and I.pressed("tab_left")) or (w.riding and vise.input.just_pressed("Q")) then moveTab(-1)
        elseif I.pressed("right") or (bumpers and I.pressed("tab_right")) or (w.riding and vise.input.just_pressed("E")) then moveTab(1) end
    end
    local list=rows()
    ctx.row=math.clamp(ctx.row,1,#list)
    if I.pressed("up") then ctx.row=(ctx.row-2)%#list+1
    elseif I.pressed("down") then ctx.row=ctx.row%#list+1
    elseif not ctx.block and I.pressed("accept") and ctx.shown==list[ctx.row].label then
        ctx.block=true
        local run=list[ctx.row].run
        if run then run() end
    end
    return not ctx.close
end
function panel:draw(top)
    if not top then return end
    local list=rows()
    ctx.row=math.clamp(ctx.row,1,#list)
    Render.terminal(UI,ctx,list)
    ctx.shown=list[ctx.row].label
end
local function open()
    if ctx.ready and not UI.busy() then UI.focus(panel) end
end
local function chord(button)
    return vise.input.pad_is_down(if w.riding then "RB" else "LB") and vise.input.pad_just_pressed(button)
end
local function callReady()
    local ok,result=pcall(vise.native.call,"CAMERA::IS_SCREEN_FADED_IN","->b")
    return not ok or result==true
end
local readyTime=0
local function tick(dt)
    ctx.clock+=dt
    if ctx.expires and ctx.clock>=ctx.expires then ctx.notice=nil end
    if not vise.native.available() or not w:sample() or w.dead then
        if w.autopilot.camera then w.autopilot:stop() end
        if vise.native.available() then access:clear() end
        ctx.ready=false
        readyTime=0
        if ctx.open then UI.unfocus(panel) end
        if not ctx.inactive and vise.native.available() then
            if ctx.duty then standDown(true) else w:cleanup() end
            ctx.inactive=true
        end
        return
    end
    ctx.inactive=false
    if not ctx.ready then
        if callReady() then readyTime+=dt else readyTime=0 end
        if readyTime<10 then
            if readyTime>0.5 then
                w:personnel(dt)
            end
            return
        end
        ctx.ready=true
        if not ctx.registered then
            UI.register("VIMil",open,{desc="Military service and flight academy"})
            UI.hud(function() if not UI.busy() then Render.hud(UI,ctx) end end)
            ctx.registered=true
        end
        notify("VIMil 0.6.2 ready   /   F6 or "..(if w.riding then "RB" else "LB").." + Y")
    end
    if vise.input.just_pressed("F6") or chord("Y") then
        if ctx.open then UI.unfocus(panel) else open() end
    end
    local action=not UI.busy() and (vise.input.just_pressed("F5") or chord("X"))
    w.lift:tick(dt,vise.input,action,UI.busy())
    if w.lift.fork then action=false end
    local toggle=not UI.busy() and (vise.input.just_pressed("F9") or chord("R3"))
    local manual=false
    if w.autopilot.plane and not UI.busy() then
        local axis=vise.input.pad_axis
        manual=(axis and (math.abs(axis("LX") or 0)>0.38 or math.abs(axis("LY") or 0)>0.38))
            or vise.input.just_pressed("A") or vise.input.just_pressed("D")
            or vise.input.just_pressed("W") or vise.input.just_pressed("S")
            or vise.input.just_pressed("UP") or vise.input.just_pressed("DOWN")
            or vise.input.just_pressed("LEFT") or vise.input.just_pressed("RIGHT")
    end
    if not w.jet:tick(dt,vise.input,UI.busy(),toggle) then
        w.autopilot:tick(dt,toggle,manual)
        w.autopilot:rollTick(dt,vise.input,UI.busy(),toggle)
    end
    w.autopilot:chase(dt,vise.input,UI.busy())
    w.escort:tick(dt,UI.busy())
    w:personnel(dt)
    access:tick(dt,ctx.duty,not UI.busy())
    if ctx.duty then runJob(dt,action) end
    UI.tick(dt)
end
local errors=0
vise.on_tick(function(dt)
    local ok,err=pcall(tick,math.clamp(dt,0.001,0.25))
    if ok then errors=0 return end
    if errors==0 then vise.log("VIMil | tick error: "..tostring(err)) end
    errors+=1
    w.jet:stop()
    w.lift:drop()
    if ctx.open then pcall(UI.unfocus,panel) end
    w.autopilot:stop()
    if errors>=3 then
        ctx.ready=false readyTime=0
        pcall(w.escort.clear,w.escort)
        if ctx.duty then pcall(standDown) end
    end
end)
vise.events.on("vise.mods.restore_all",function()
    access:clear()
    if ctx.open then UI.unfocus(panel) end
    if ctx.duty then standDown(true) elseif vise.native.available() then w:cleanup() end
end)
vise.on_unload(function(reason)
    if reason~="shutdown" and vise.native.available() then w.autopilot:stop() access:clear() w:cleanup() end
end)
