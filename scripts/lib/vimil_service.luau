-- Durable service record. No game handles or pending rewards are saved.
local S={}
S.paths={
    Soldier={"Recruit","Rifleman","Team leader","Platoon sergeant","Operations chief"},
    Engineer={"Apprentice","Technician","Crew chief","Field engineer","Master engineer"},
    Pilot={"Cadet","Student pilot","Transport pilot","Flight lead","Instructor"},
}
S.order={"Soldier","Engineer","Pilot"}
S.grades={0,120,400,900,1600}
-- Service XP, rank, prerequisite qualification, minimum number of jobs.
S.ranks={
    {0,"Recruit"},{100,"Private","basic"},{300,"Corporal","basic",1},
    {650,"Sergeant","basic",3},{1100,"Staff Sergeant","basic",5},
    {1650,"Lieutenant","command",8},{2400,"Captain","command",12},
    {3400,"Major","command",17},{4600,"Colonel","command",23},
    {6000,"General","command",30},
}
S.fleet={
    {id="mesa",name="Mesa",model="0xBFB1B6CF400D352A",cost=0}, -- vise-validate: model-hash
    {id="utility",name="Bison service truck",model="0x81BDC927EE9C8D03",cost=0}, -- vise-validate: model-hash
    {id="patriot",name="Patriot",model="0x4F973E5E23201EB3",cost=175,path="Soldier",tier=2}, -- vise-validate: model-hash
    {id="brigade",name="Brigade",model="0x813B4B530E463889",cost=350,path="Engineer",tier=3}, -- vise-validate: model-hash
    {id="apc",name="APC",model="0x3E44C05A19E2EBBD",cost=600,path="Soldier",tier=4}, -- vise-validate: model-hash
    {id="trainer",name="Mammatus trainer",model="0x67A1CBFE0ADDFD54",cost=0,air=true}, -- vise-validate: model-hash
    {id="cargo",name="Airmule transport",model="0x36D5B35F2DB4DECF",cost=300,air=true,path="Pilot",tier=3}, -- vise-validate: model-hash
    {id="helo",name="Cargobob",model="0x27169B29EB40B641",cost=450,air=true,rotor=true,path="Pilot",tier=3}, -- vise-validate: model-hash
    {id="jet",name="P-996 LAZER",model="0x6C0088BE0B1440A1",cost=950,air=true,path="Pilot",tier=5}, -- vise-validate: model-hash
    {id="forklift",name="Lifta forklift",model="0x1E24E10BAA8F013A",cost=0}, -- vise-validate: model-hash
}
S.jobs={
    basic={title="Basic training",info="On foot. Run the marked oval around the generator trailer.",xp=100,cert=true},
    sentry={path="Soldier",title="Perimeter watch",info="On foot. Check each sector and stand watch before returning.",xp=125,time=180},
    drill={path="Soldier",column=true,title="Convoy training",info="Lead two Mesa crews in single file. Stop at each marker with both vehicles.",xp=120,time=360},
    convoy={path="Soldier",column=true,title="Convoy / Drive the load",info="Drive a Bison or Brigade with two armed escorts. Watch for a hijack attempt.",xp=240,time=600},
    escort={path="Soldier",column=true,title="Convoy / Escort cargo",info="Lead the supply truck and rear guard. Keep the load intact through an ambush.",xp=280,time=600},
    relief={path="Soldier",title="Relief detail",info="Take a service member on a perimeter inspection. Return together.",xp=230,tier=3,time=240},
    inspect={path="Engineer",title="Motor pool service",info="Inspect both ends of the issued ground vehicle, repair it and file the report.",xp=130},
    fuel={path="Engineer",title="Flight line refueling",info="Issue an aircraft, park and exit. Connect, meter the fuel and disconnect.",xp=160},
    recovery={path="Engineer",title="Recovery run",info="Drive the Bison to the relay, service it on foot and return the truck.",xp=220,tier=3,time=360},
    circuit={path="Pilot",title="Basic flight",info="Fly the six rings. Continue in the air or return and land.",xp=400,cert=true},
    training={path="Pilot",title="Practice flight",info="Fly another timed circuit and land.",xp=140,tier=3},
    airlift={path="Pilot",title="Air cargo",info="Fly the Airmule through the delivery corridor. Return and land.",xp=260,tier=3,time=480},
    rescue={path="Pilot",title="Rescue hover",info="Fly the Cargobob to the beacon. Hover for five seconds, then return.",xp=300,tier=3,time=420},
    intercept={path="Pilot",title="Jet training",info="Clear six gates, then choose advanced jet maneuvers.",xp=180,tier=3},
}
S.jobOrder={"sentry","convoy","escort","relief","inspect","fuel","recovery","circuit","training","airlift","rescue","intercept"}
function S.load(raw)
    local r=if type(raw)=="table" then raw else {}
    local function num(v,default)
        return if type(v)=="number" and v>=0 and v<1e9 then math.floor(v) else default
    end
    r.xp=num(r.xp,0)
    r.credits=num(r.credits,250)
    r.jobs=num(r.jobs,0)
    for _,k in {"skills","cert","owned","history","completed"} do
        if type(r[k])~="table" then r[k]={} end
    end
    for _,path in S.order do r.skills[path]=num(r.skills[path],0) end
    if r.cert.circuit then r.skills.Pilot=math.max(400,r.skills.Pilot) end
    if not S.paths[r.path] then r.path="Soldier" end
    -- Fixed station reporting point, including records from the portable HQ version.
    r.base={x=-7177.9,y=-6867.5,z=4.1,h=math.atan2(179.5,483.4)}
    return r
end
function S.rank(r)
    local rank=1
    for i,row in S.ranks do
        if r.xp<row[1] or (row[3] and not r.cert[row[3]]) or r.jobs<(row[4] or 0) then break end
        rank=i
    end
    return rank,S.ranks[rank][2]
end
function S.progress(r)
    local rank=S.rank(r)
    local nextRank=S.ranks[rank+1]
    if not nextRank then return "Highest rank achieved" end
    local need={}
    if r.xp<nextRank[1] then table.insert(need,(nextRank[1]-r.xp).." XP") end
    if r.jobs<(nextRank[4] or 0) then table.insert(need,(nextRank[4]-r.jobs).." more jobs") end
    if nextRank[3] and not r.cert[nextRank[3]] then
        table.insert(need,if nextRank[3]=="basic" then "Basic training" else "Command exam")
    end
    return nextRank[2].."  /  "..table.concat(need," + ")
end
function S.tier(r,path)
    local n=1
    for i,xp in S.grades do if r.skills[path]>=xp then n=i end end
    if path=="Pilot" and not r.cert.circuit then n=math.min(n,2) end
    return n,S.paths[path][n]
end
function S.level(r) return 1+math.floor(r.xp/200) end
function S.note(r,line)
    table.insert(r.history,1,line)
    if #r.history>18 then table.remove(r.history) end
end
function S.award(r,id,label,xp,path,qualification)
    if qualification and r.cert[id] then return "Already qualified. Practice complete." end
    local old=S.rank(r)
    if qualification then r.cert[id]=true end
    if S.jobs[id] and id~="basic" then r.jobs+=1 end
    r.xp+=xp
    if path then r.skills[path]+=xp end
    local cash=math.floor(xp*0.8)
    r.credits+=cash
    r.completed[id]=(r.completed[id] or 0)+1
    local line=label.."  +"..xp.." XP  +"..cash.." cr"
    S.note(r,line)
    local new,name=S.rank(r)
    if new>old then return "Promoted to "..name.."  /  "..line end
    return line
end
function S.fleetLock(r,v)
    if not r.cert.basic then return "Complete basic training." end
    if v.tier and S.tier(r,v.path)<v.tier then return v.path.." tier "..v.tier.." required." end
    if v.cost>r.credits and not r.owned[v.id] then return "Need "..(v.cost-r.credits).." more credits." end
    return nil
end
function S.jobLock(r,id,vehicle)
    local j=S.jobs[id]
    if id=="basic" then return nil end
    if not r.cert.basic then return "Finish basic training." end
    if r.path~=j.path then return "Select the "..j.path.." career." end
    if S.tier(r,j.path)<(j.tier or 1) then return "Requires tier "..j.tier end
    if j.cert and r.cert[id] then return "Flight check complete." end
    if id=="sentry" or id=="relief" then return nil end
    if not vehicle then return "Issue a vehicle from Fleet." end
    if j.column then
        if vehicle.air or vehicle.id=="forklift" then return "Issue a road vehicle." end
        if id=="convoy" and vehicle.id~="utility" and vehicle.id~="brigade" then return "Issue a Bison or Brigade." end
        return nil
    end
    if id=="inspect" then
        if vehicle.air then return "Issue a ground vehicle." end
    elseif id=="fuel" then
        if not vehicle.air then return "Issue a plane or helicopter." end
    else
        local required=({recovery="utility",circuit="trainer",training="trainer",airlift="cargo",rescue="helo",intercept="jet"})[id]
        if required~=vehicle.id then return "Required vehicle: "..required end
        if j.path=="Pilot" and id~="circuit" and not r.cert.circuit then return "Complete basic flight." end
    end
    return nil
end
return S
