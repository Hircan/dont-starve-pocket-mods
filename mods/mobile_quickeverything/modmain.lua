-- Pocket API6: local locomotion and selected Wilson action states only.
local G=GLOBAL
-- Pocket's mod sandbox exposes these through GLOBAL only.
local getmetatable,setmetatable=G.getmetatable,G.setmetatable
local allowed={[.5]=true,[1]=true,[1.25]=true,[1.5]=true,[2]=true,[3]=true}
local function speed(key)
 local value=GetModConfigData(key..'_speed')
 return type(value)=='number' and allowed[value] and value or 1
end
local run=speed('run')
if run~=1 then
 AddComponentPostInit('locomotor',function(self)
  if self.mobile_quickeverything or not self.inst:HasTag('player') then return end
  self.mobile_quickeverything=true
  local multiplier,runspeed,walkspeed=self.GetSpeedMultiplier,self.GetRunSpeed,self.GetWalkSpeed
  -- OnUpdate computes velocity directly, whereas RunForward/path arrival use
  -- GetRunSpeed. Cover both without applying the multiplier twice.
  self.GetSpeedMultiplier=function(component,...)
   return multiplier(component,...)*(component.isrunning and run or 1)
  end
  self.GetRunSpeed=function(component,...)
   return runspeed(component,...)*(component.isrunning and 1 or run)
  end
  self.GetWalkSpeed=function(component,...)
   return walkspeed(component,...)/(component.isrunning and run or 1)
  end
 end)
end

local function copy(t)
 local result={};for k,v in pairs(t)do result[k]=v end
 return setmetatable(result,getmetatable(t))
end
-- Keep native event callbacks, work counts, and buffered-action semantics.
local function scaled(source,name,factor)
 local state=copy(source);state.name=name;state.timeline={}
 for i,event in ipairs(source.timeline or {})do
  local eventcopy=copy(event);eventcopy.time=event.time/factor;state.timeline[i]=eventcopy
 end
 local enter,exit=source.onenter,source.onexit
 state.onenter=function(inst,...)
  if enter then enter(inst,...) end
  if inst.sg.timeout then inst.sg:SetTimeout(inst.sg.timeout/factor) end
  inst.AnimState:SetDeltaTimeMultiplier(factor)
 end
 state.onexit=function(inst,...)
  inst.AnimState:SetDeltaTimeMultiplier(1)
  if exit then return exit(inst,...) end
 end
 return state
end

AddStategraphPostInit('wilson',function(graph)
 if graph.mobile_quickeverything then return end
 graph.mobile_quickeverything=true
 for _,category in ipairs({'chop','mine','dig','hammer'})do
  local factor=speed(category)
  if factor~=1 then
   for _,name in ipairs({category..'_start',category})do
    if graph.states[name] then graph.states[name]=scaled(graph.states[name],name,factor) end
   end
  end
 end
 -- Generic short/long actions are shared by fuel, traps, healing, etc.
 -- Clone them per selected action instead of speeding every user of the state.
 for action,category in pairs({PICKUP='pickup',PICK='plant',HARVEST='plant',BUILD='build',COOK='cook'})do
  local factor=speed(category)
  local handler=G.ACTIONS[action] and graph.actionhandlers[G.ACTIONS[action]]
  if factor~=1 and handler then
   local destinations={}
   for _,originalname in ipairs({'doshortaction','dolongaction'})do
    local source=graph.states[originalname]
    if source then
     local name='mobile_quickeverything_'..category..'_'..originalname
     graph.states[name]=scaled(source,name,factor);destinations[originalname]=name
    end
   end
   local original=handler.deststate
   local replacement=copy(handler)
   local croponly=action=='HARVEST'
   replacement.deststate=function(inst,buffered,...)
    local name=original(inst,buffered,...)
    if croponly and not (buffered and buffered.target and buffered.target.components.crop) then return name end
    return destinations[name] or name
   end
   graph.actionhandlers[G.ACTIONS[action]]=replacement
  end
 end
end)
