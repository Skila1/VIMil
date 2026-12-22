-- 1080-unit VISE canvas. Constrain the console to the centre on ultrawide displays.
local R={}
local ink={236,243,231,1}
local dim={159,177,169,1}
local gold={247,194,91,1}
local green={147,219,159,1}
local bg={12,23,24,0.97}
local panel={24,40,41,1}
local rail={45,65,62,1}
local function text(d,s,x,y,size,col,width,wrap)
    d.text(tostring(s),x,y,{face="condensed",capline=true,size=d.cap_size(size,"condensed"),color=col or ink,
        max_width=if wrap then nil else width,wrap=if wrap then width else nil,line_gap=6})
end
local function bar(d,x,y,width,f,color)
    d.rect(x,y,width,5,rail)
    if f>0 then d.rect(x,y,width*math.clamp(f,0,1),5,color) end
end
function R.terminal(ui,c,rows)
    local d=ui.draw
    local x,y=(d.width()-1260)/2,(d.height()-760)/2
    local function label(s,a,b,n,col,w,wrap) text(d,s,x+a,y+b,n,col,w,wrap) end
    local r,S=c.record,c.service
    local _,rank=S.rank(r)
    d.rect(x,y,1260,760,bg)
    d.rect(x,y,1260,5,gold)
    for i=0,2 do
        d.line(x+32,y+44+i*10,x+55,y+32+i*10,5,gold)
        d.line(x+55,y+32+i*10,x+78,y+44+i*10,5,gold)
    end
    label("VIMIL",99,33,31,ink)
    label(if c.tab==1 then "MILE ZERO" else "SERVICE COMMAND",229,42,15,dim)
    label(if c.duty then "ON DUTY" else "OFF DUTY",660,40,16,if c.duty then green else dim)
    label(rank.."   /   LV "..S.level(r),812,40,16,ink,280)
    label(r.credits.." CR",1104,38,18,gold,125)
    for i,name in c.pages do
        local a=30+(i-1)*172
        label(string.upper(name),a,109,15,if i==c.tab then gold else dim)
        if i==c.tab then d.rect(x+a,y+139,146,3,gold) end
    end
    local first=math.clamp(c.row-5,1,math.max(1,#rows-5))
    label(if c.quiz then "COMMAND EXAM  /  "..c.quiz.index.." OF 5" else string.upper(c.pages[c.tab]),32,176,16,green)
    label(c.row.." / "..#rows,566,176,14,dim)
    for i=first,math.min(first+5,#rows) do
        local active=i==c.row
        local b=215+64*(i-first)
        local item=rows[i]
        d.rect(x+30,y+b,606,56,if active then gold else panel)
        label(item.label,48,b+18,18,if active then bg else ink,446)
        label(item.tag,502,b+20,14,if active then bg else dim,119)
    end
    d.rect(x+666,y+173,564,419,panel)
    if c.tab==1 then
        label("STATION ACCESS",691,202,18,green)
        d.rect(x+691,y+251,510,1,rail)
        label(rows[c.row].detail,691,280,18,ink,505,true)
    else
        label(r.path.."   /   "..select(2,S.tier(r,r.path)),691,202,20,ink,510)
        label(r.xp.." SERVICE XP     "..r.jobs.." JOBS",691,248,15,dim)
        bar(d,x+691,y+284,513,(r.xp%200)/200,green)
        label(S.progress(r),691,311,16,gold,505)
        d.rect(x+691,y+358,510,1,rail)
        label(rows[c.row].detail,691,384,17,ink,505,true)
        local a=c.world.asset
        if a then
            label(a.v.name..(if a.v.air then "   /   "..math.floor(a.fuel).."% FUEL" else "   /   ISSUED"),691,549,15,green,500)
        end
    end
    if c.notice then label(c.notice:sub(1,48),34,626,17,gold,1190) end
    d.rect(x+30,y+679,1200,1,rail)
    label(if ui.input.device()=="pad" then (if c.world.riding then "D-PAD  Tabs      A  Select      B  Back" else "LB/RB  Tabs      A  Select      B  Back")
        else "LEFT/RIGHT  Tabs      ENTER  Select      BACKSPACE  Back",32,709,15,dim,1190)
end
-- Project the active gate from world space. Dashes keep this below the
-- sprite budget even on ultrawide displays. The map blip works off-screen.
local function gate(ui,c,j)
    local project=ui.hooks and ui.hooks.world_to_screen
    if not project then return end
    local d=ui.draw
    local width,height=d.width(),d.height()
    local function ring(g,count,col)
        if not g or (g.mode~="air" and j.id~="basic") then return end
        local q,p=g.point,c.world.pos
        local dx,dy=q.x-p.x,q.y-p.y
        local span=math.max(0.01,math.sqrt(dx*dx+dy*dy))
        local foot=g.mode=="foot"
        local r=if foot then 1.7 else g.radius
        local z=if foot then q.z+1.7 else q.z
        for i=1,count do
            local angle=i*2*math.pi/count
            local offset=r*math.cos(angle)
            local x,y=project(q.x+dy/span*offset,q.y-dx/span*offset,z+r*math.sin(angle))
            if x and y and x>=0 and x<=1 and y>=0 and y<=1 then
                local size=if count>20 then 7 else 4
                d.rect(x*width-size/2,y*height-size/2,size,size,col)
            end
        end
    end
    ring(j.route[j.stage+1],16,green)
    ring(j.route[j.stage],48,gold)
end
-- Project the exhaust along the aircraft axis, rooted at its engine bone.
local function plume(ui,f)
    local project=ui.hooks and ui.hooks.world_to_screen
    if not project then return end
    local d=ui.draw
    local x,y=project(f.x,f.y,f.z)
    if not x or not y then return end
    local ox,oy=project(f.origin.x,f.origin.y,f.origin.z)
    if not ox or not oy then return end
    local len=3.8*f.power+4.5*f.flash
    local a,b=project(f.x-f.fx*len,f.y-f.fy*len,f.z-f.fz*len)
    if not a or not b or (a-x)*(x-ox)+(b-y)*(y-oy)<0 then return end
    local width,height=d.width(),d.height()
    x,y,a,b=x*width,y*height,a*width,b*height
    local radius=math.clamp(math.sqrt((x-ox*width)^2+(y-oy*height)^2)*0.45,5,16)*(0.7+0.32*f.power+0.25*f.flash)
    local function dot(cx,cy,r,color)
        d.shape("soft",cx-r,cy-r,r*2,r*2,color)
    end
    for i=12,0,-1 do
        local t=i/13
        local px,py=x+(a-x)*t,y+(b-y)*t
        local r=radius*(1-0.8*t)
        dot(px,py,2*r,{55,117,255,0.27*(1-t)})
        dot(px,py,r,{72,191,255,0.72*(1-t)})
        dot(px,py,r*0.45,{250,249,255,0.94*(1-t)})
    end
    if f.flash>0 then
        local r=radius*(1.1+2*(1-f.flash))
        d.shape("ring",x-r,y-r,r*2,r*2,{195,235,255,0.6*f.flash})
    end
end
function R.hud(ui,c)
    local ap=c.world.autopilot
    local jet=c.world.jet
    if jet and jet.flame then plume(ui,jet.flame) end
    local cargo=c.world.lift.status
    if not cargo and not c.duty and not c.notice and not (ap and ap.status) and not (jet and jet.status) then return end
    local d=ui.draw
    local x,y=d.width()-490,60
    local j=c.job
    local a=c.world.asset
    if cargo then
        local top=y+(if j then 194 else 90)
        d.rect(x,top,442,44,bg)
        text(d,cargo,x+14,top+13,16,gold,405)
    elseif jet and jet.status then
        local top=y+(if j then 194 else 90)
        d.rect(x,top,442,44,bg)
        text(d,jet.status,x+14,top+13,16,gold,395)
    elseif ap and ap.status then
        local top=y+(if j then 194 else 90)
        d.rect(x,top,442,44,bg)
        text(d,"AP   "..ap.status,x+14,top+13,15,green,254)
        text(d,"F9  /  RB + R3",x+288,top+13,15,gold,145)
    end
    if j then gate(ui,c,j) end
    d.round_rect(x,y,442,if j then 186 else 82,6,bg)
    d.rect(x,y,4,if j then 186 else 82,gold)
    text(d,"VIMIL   /   "..(if j then c.service.jobs[j.id].title else c.record.path),x+18,y+15,15,green,320)
    if a and a.v.air then text(d,math.floor(a.fuel).."% fuel",x+340,y+15,13,gold,95) end
    if j then
        local obj=j.route[j.stage]
        local label=j.stage.."/"..#j.route.."    "..obj.label
        if j.choice then label="Basic passed  /  Continue or land"
        elseif j.advancedPassed then label="Advanced passed  /  Return"
        elseif j.advanced then label="ADV  "..label end
        text(d,label,x+18,y+48,18,ink,398)
        local p=c.world.pos
        local target=c.target or obj.point
        local bearing=math.floor(math.deg(math.atan2(target.x-p.x,target.y-p.y))+360)%360
        text(d,string.format("%.0f m   /   %03d deg   /   Z %+.0f",j.distance or 0,bearing,target.z-p.z),x+18,y+82,15,dim)
        if c.training.flight(j.id) and j.launched then
            text(d,string.format("%.1fs",j.elapsed),x+352,y+82,15,gold,80)
        elseif j.limit then text(d,math.ceil(j.limit-j.elapsed).."s",x+362,y+82,15,gold) end
        local meter=obj.mode=="meter"
        local prompt=if meter then string.format("%.0f%%   F5 or %s + X at 90-100%%",j.meter or 0,if c.world.riding then "RB" else "LB") else j.prompt or "Proceed to marker"
        text(d,prompt,x+18,y+122,15,gold,408)
        local ratio=if meter then (j.meter or 0)/100 elseif j.choice or j.advancedPassed then 1
            elseif obj.hold==0 then (j.stage-1)/#j.route else j.held/obj.hold
        bar(d,x+18,y+161,401,ratio,green)
    else
        text(d,c.notice or c.service.progress(c.record),x+18,y+48,15,ink,405)
    end
end
return R
