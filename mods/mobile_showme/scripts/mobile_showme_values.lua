-- Independent single-player API6 information. No RPC, replica or gameplay writes.
local M={}
local function number(v)return type(v)=='number' and v==v and v~=math.huge and v~=-math.huge end
local function fmt(v)return (string.format('%.1f',v):gsub('%.0$','')) end
local function safe(fn,...)
 if type(fn)~='function' then return nil end
 local ok,v=pcall(fn,...);if ok then return v end
end
M.STAGE_NAMES={short='작음',normal='중간',tall='큼',old='고목',sapling='묘목',small='작음',med='중간',large='큼'}
-- Game seconds -> readable text. One day is TUNING.TOTAL_DAY_TIME (480 in API6).
function M.Duration(v,daytime)
 if not number(v)then return nil end
 v=math.max(0,v);daytime=number(daytime) and daytime>0 and daytime or 480
 if v>=daytime*.5 then return fmt(math.floor(v/daytime*10+.5)/10)..'일' end
 if v>=60 then
  local m,s=math.floor(v/60),math.floor(v%60+.5)
  if s==60 then m,s=m+1,0 end
  return s>0 and (m..'분 '..s..'초') or (m..'분')
 end
 return fmt(math.floor(v+.5))..'초'
end
function M.Fields(item,context)
 local rows={};local c=item and item.components;if not c then return rows end
 context=context or {};local now=context.now
 local function add(key,label,value)if value~=nil then rows[#rows+1]={key=key,label=label,value=tostring(value)}end end
 local function value(key,label,v)if number(v)then add(key,label,fmt(v))end end
 local function pair(key,label,a,b)if number(a) and number(b) and b>0 then add(key,label,fmt(a)..' / '..fmt(b))end end
 local function percent(key,label,a,b)if number(a) and number(b) and b>0 then add(key,label,fmt(math.floor(math.max(0,math.min(1,a/b))*100+.5))..'%')end end
 local function seconds(v)return M.Duration(v,context.daytime)end
 local function left(target)if number(target) and number(now)then return seconds(target-now)end end
 local health=c.health
 if health then
  local maximum=safe(health.GetMaxHealth,health) or health.maxhealth
  pair('health','체력',health.currenthealth,maximum)
 end
 if c.finiteuses then pair('uses','사용 횟수',c.finiteuses.current,c.finiteuses.total)end
 if c.weapon then
  -- API6 combat invokes variedmodefn(weapon), otherwise multiplies numeric damage.
  local w=c.weapon;local damage=w.damage
  if w.variedmodefn then local mode=safe(w.variedmodefn,item);damage=type(mode)=='table' and mode.damage or nil end
  value('damage','기본 무기 피해',damage)
 end
 if c.armor then
  pair('armor','갑옷 상태',c.armor.condition,c.armor.maxcondition)
  if number(c.armor.absorb_percent)then add('absorption','피해 흡수',fmt(c.armor.absorb_percent*100)..'%')end
 end
 if c.insulator then value('insulation','보온',c.insulator.insulation)end
 if c.fueled then
  local f=c.fueled;percent('fuel','연료',f.currentfuel,f.maxfuel)
  value('fuel_rate','연료 소모율',f.rate)
  add('fuel_state','연료 사용',f.consuming and '진행 중' or '중지')
  -- Custom update callbacks may change fuel or rate. Do not claim their duration.
  if f.consuming and number(f.rate) and f.rate>0 and number(f.currentfuel) and not f.updatefn then
   add('fuel_remaining','연료 남은 시간',seconds(f.currentfuel/f.rate)..' (현재 조건)')
  end
 end
 if c.growable then
  local g=c.growable
  local stages=type(g.stages)=='table' and g.stages or nil
  if number(g.stage) and stages and #stages>0 then
   local data=stages[g.stage];local name=data and M.STAGE_NAMES[data.name]
   local label=(name and (name..' ') or '')..fmt(g.stage)..'/'..#stages
   -- Looping trees (evergreen) give the most at "tall"; others peak at the last stage.
   local peak=(data and data.name=='tall') or (not g.loopstages and g.stage>=#stages)
   add('growth','생장 단계',label..(peak and ' (최대)' or ''))
  else value('growth','생장 단계',g.stage)end
  if number(g.pausedremaining)then add('growth_remaining','다음 생장','중지 ('..seconds(g.pausedremaining)..')')
  elseif number(g.targettime) and number(now)then add('growth_remaining','다음 생장',seconds(g.targettime-now))end
 end
 if c.pickable then
  local p=c.pickable
  local barren=safe(p.IsBarren,p);if barren==nil then barren=p.cycles_left==0 end
  if p.withered then add('regrowth','상태','시듦')
  elseif barren then add('regrowth','상태','비료 필요')
  elseif p.canbepicked then add('regrowth','수확','준비됨')
  elseif p.paused then add('regrowth','재생',number(p.pause_time) and ('중지 ('..seconds(p.pause_time)..')') or '중지')
  elseif number(p.targettime) and number(now) and (not number(p.cycles_left) or p.cycles_left>0)then add('regrowth','재생',seconds(p.targettime-now))end
  if not barren and (p.transplanted or p.cycles_left~=nil) then value('harvests','남은 수확 횟수',p.cycles_left)end
 end
 if c.crop then
  local cr=c.crop
  if cr.withered then add('crop','작물','시듦')
  elseif cr.matured then add('crop','작물','수확 준비')
  elseif number(cr.growthpercent) and cr.product_prefab then
   local text=fmt(math.floor(math.max(0,math.min(1,cr.growthpercent))*100+.5))..'%'
   -- Weather and season scale the native rate; label the estimate as approximate.
   if number(cr.rate) and cr.rate>0 then text=text..', 약 '..seconds((1-cr.growthpercent)/cr.rate)end
   add('crop','작물 성장',text)
  end
 end
 if c.dryer then
  local d=c.dryer
  if safe(d.IsDone,d) then add('dryer','건조','완료')
  elseif d.paused and number(d.remainingtime)then add('dryer','건조','중지 ('..seconds(d.remainingtime)..')')
  elseif left(d.targettime)then add('dryer','건조',left(d.targettime))end
 end
 if c.stewer then
  local s=c.stewer
  if s.done then add('stewer','요리','완료')
  elseif s.cooking and left(s.targettime)then add('stewer','요리',left(s.targettime))end
 end
 if c.harvestable then
  local h=c.harvestable
  pair('produce','수확물',h.produce,h.maxproduce)
  if number(h.produce) and number(h.maxproduce) and h.produce<h.maxproduce and left(h.targettime)then add('produce_next','다음 생산',left(h.targettime))end
 end
 -- Food Values owns edible/healer effects and edible freshness, regardless of eater.
 if c.perishable and not c.edible then
  local p=c.perishable;percent('freshness','남은 부패 수명',p.perishremainingtime,p.perishtime)
  if not p.updatetask then add('perish_state','부패','중지')end
  -- perishremainingtime is rate-weighted; no wall-clock estimate without context.
 end
 return rows
end
function M.Describe(item,context)
 local lines={};for _,row in ipairs(M.Fields(item,context))do lines[#lines+1]=row.label..': '..row.value end
 return table.concat(lines,'\n')
end
-- World objects near the player: short status for the floating name label.
-- Inventory-only stats (weapon, armor, insulation, item freshness) stay out.
M.BRIEF={growth=true,growth_remaining=true,regrowth=true,harvests=true,crop=true,dryer=true,stewer=true,produce=true,produce_next=true,fuel=true,fuel_remaining=true,health=true}
local BRIEF_LABEL={growth_remaining='다음 ',regrowth='',harvests='남은 수확 ',crop='',dryer='건조 ',stewer='요리 ',produce='수확물 ',produce_next='다음 ',fuel='연료 ',fuel_remaining='',health='체력 '}
function M.Brief(item,context)
 local parts={}
 for _,row in ipairs(M.Fields(item,context))do
  if M.BRIEF[row.key] then
   local value=row.value
   if row.key=='fuel_remaining' then value=value:gsub(' %(현재 조건%)','')end
   if row.key=='regrowth' and row.label=='재생' then value='재생 '..value end
   if row.key=='crop' and row.label=='작물 성장' then value='성장 '..value end
   if row.key=='harvests' then value=value..'회' end
   parts[#parts+1]=(BRIEF_LABEL[row.key] or '')..value
  end
 end
 -- Two short lines at most so the label never covers the object.
 local first,second={},{}
 for i,part in ipairs(parts)do if i<=2 then first[#first+1]=part elseif i<=4 then second[#second+1]=part end end
 local out=table.concat(first,', ')
 if #second>0 then out=out..'\n'..table.concat(second,', ')end
 return out
end
return M
