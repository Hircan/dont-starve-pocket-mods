-- Independent API6 adaptation; no gameplay changes. Info appears on Pocket's own
-- near-object label and in inventory tooltips; there is no button or tap mode.
local G=GLOBAL
local Values=G.require('mobile_showme_values')
local function context()
 local tuning=G.rawget(G,'TUNING')
 return {now=G.GetTime and G.GetTime(),daytime=tuning and tuning.TOTAL_DAY_TIME}
end
local function describe(item,owner)
 return Values.Describe(item,context())
end
local near_info=GetModConfigData and GetModConfigData('near_info')
if near_info==nil then near_info=true end
-- Pocket's own "near text" names the closest interactable object (radius 6,
-- refreshed every 0.3s). Append a short status under that name: walking up to
-- a tree or bush shows its state with no extra input.
local function decorate(controls)
 for _,label in ipairs(controls and controls.nearTexts or {})do
  local target=label.target
  if label._showme_offset==nil and label.GetScreenOffset then
   local x,y=label:GetScreenOffset();label._showme_offset={x=x or 0,y=y or 0}
  end
  local brief=''
  if near_info and target and (not target.IsValid or target:IsValid()) and label.text and label.text.GetString then
   local name=label.text:GetString() or ''
   if name~='' then
    local ok,value=G.pcall(Values.Brief,target,context())
    brief=ok and value or ''
    if brief~='' then label.text:SetString(name..'\n'..brief)end
   end
  end
  -- Text grows around its centre: lift multi-line labels so they clear the object.
  local base=label._showme_offset
  if base and label.SetScreenOffset then
   local _,lines=brief:gsub('\n','')
   local lift=brief~='' and (lines+1)*15 or 0
   if label._showme_lift~=lift then label._showme_lift=lift;label:SetScreenOffset(base.x,base.y+lift)end
  end
 end
end
G.rawset(G,'MOBILE_SHOWME_DECORATE_NEAR',decorate)
-- Shared inventory tooltip compositor appends this after Food Values. No duplicate
-- independent inventory overlay; readable itemtile description also works alone.
G.rawset(G,'MOBILE_SHOWME_DESCRIBE',describe)
AddClassPostConstruct('widgets/itemtile',function(tile)
 local old=tile.GetDescriptionString
 tile.GetDescriptionString=function(self,...)
  local base=old and old(self,...) or ''
  local info=describe(self.item,self.owner)
  return info~='' and ((base or '')..'\n'..info) or base
 end
end)
AddComponentPostInit('playercontroller',function(pc)
 local update=pc.UpdateNearTexts
 if update and not pc._showme_near then
  pc._showme_near=true
  pc.UpdateNearTexts=function(self,...)
   local result=update(self,...)
   local hud=self.inst and self.inst.HUD
   decorate(hud and hud.controls)
   return result
  end
 end
end)
