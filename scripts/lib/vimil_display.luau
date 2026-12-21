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
    label(if ui.input.device()=="pad" then "LB/RB  Tabs      A  Select      B  Back"
        else "LEFT/RIGHT  Tabs      ENTER  Select      BACKSPACE  Back",32,709,15,dim,1190)
end
function R.flight(ui,f)
    local d=ui.draw
    local x,y=d.width()/2,d.height()/2
    d.round_rect(x-550,y-395,1100,790,10,bg)
    text(d,if f.exam then "FLIGHT CHECK   /   CROSSWIND" else "FLIGHT LAB   /   PRACTICE",x-506,y-348,19,gold)
    text(d,"GATE "..f.stage.." / "..#f.gates.."      "..math.ceil(f.remaining or 0).." SEC",x+232,y-348,17,ink)
    d.rect(x-500,y-280,1000,530,{21,55,72,1})
    local heading=math.rad(f.roll)
    local sy=y+f.climb*3
    for i=-4,4 do
        local mid=sy+i*32
        local size=if i==0 then 295 else 58
        d.line(x-size,mid-heading*size,x+size,mid+heading*size,if i==0 then 3 else 1,if i==0 then ink else dim)
    end
    local g=f.gates[f.stage]
    local gx=x+math.clamp((g[1]-f.x)*3,-317,317)
    local gy=y-math.clamp((g[2]-f.z)*3,-190,172)
    local radius=(f.limit or 10)*3
    local color=if f.aligned then green else gold
    for _,sign in {-1,1} do
        d.rect(gx-radius,gy+sign*radius,2*radius,4,color)
        d.rect(gx+sign*radius,gy-radius,4,2*radius,color)
    end
    d.rect(x-28,y-2,56,4,ink)
    d.rect(x-2,y-14,4,28,ink)
    text(d,"SPEED",x-480,y-94,14,dim)
    text(d,math.floor(f.speed+0.5),x-480,y-59,35,ink)
    text(d,(f.speedLo or 43).."-"..(f.speedHi or 72),x-480,y,16,gold)
    text(d,"ALT",x+392,y-94,14,dim)
    text(d,math.floor(f.z+0.5),x+392,y-59,35,ink)
    text(d,"TGT "..g[2],x+392,y,16,gold)
    text(d,"BANK "..math.floor(f.roll).."     "..(f.feedback or "Center the gate on the crosshair"),x-472,y+213,15,ink,740)
    text(d,"SCORE  "..f.score.."/"..#f.gates,x+344,y+213,15,green,152)
    text(d,if f.stage==#f.gates then "FINAL   /   Level wings and slow to 32-48" else "Keep the gate green when the timer reaches zero",x-500,y+278,18,green)
    text(d,"ARROWS / STICK   Steer       Q / E or LB / RB   Speed       BACK   Exit",x-500,y+337,16,dim,998)
end
function R.hud(ui,c)
    if not c.duty and not c.notice then return end
    local d=ui.draw
    local x,y=d.width()-490,60
    local j=c.job
    local a=c.world.asset
    d.round_rect(x,y,442,if j then 186 else 82,6,bg)
    d.rect(x,y,4,if j then 186 else 82,gold)
    text(d,"VIMIL   /   "..(if j then c.service.jobs[j.id].title else c.record.path),x+18,y+15,15,green,320)
    if a and a.v.air then text(d,math.floor(a.fuel).."% fuel",x+340,y+15,13,gold,95) end
    if j then
        local obj=j.route[j.stage]
        text(d,j.stage.."/"..#j.route.."    "..obj.label,x+18,y+48,18,ink,398)
        local p=c.world.pos
        local target=c.target or obj.point
        local bearing=math.floor(math.deg(math.atan2(target.x-p.x,target.y-p.y))+360)%360
        text(d,string.format("%.0f m   /   %03d deg   /   Z %+.0f",j.distance or 0,bearing,target.z-p.z),x+18,y+82,15,dim)
        if j.limit then text(d,math.ceil(j.limit-j.elapsed).."s",x+362,y+82,15,gold) end
        local meter=obj.mode=="meter"
        local prompt=if meter then string.format("%.0f%%   F5 or LB + X at 90-100%%",j.meter or 0) else j.prompt or "Proceed to marker"
        text(d,prompt,x+18,y+122,15,gold,408)
        bar(d,x+18,y+161,401,if meter then (j.meter or 0)/100 else j.held/math.max(0.01,obj.hold),green)
    else
        text(d,c.notice or c.service.progress(c.record),x+18,y+48,15,ink,405)
    end
end
return R
