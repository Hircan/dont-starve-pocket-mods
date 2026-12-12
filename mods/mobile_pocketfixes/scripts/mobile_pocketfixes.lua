-- Pocket Fixes: small, independently switchable corrections for Pocket 1.19.22.
-- Every installer is idempotent and keeps the native implementation in charge;
-- it only adjusts the inputs or adds a guard around the native result.
local M={}

M.TEXT={
 KO={save='지금 저장',saving='저장 중...',saved='저장됨 (%d일차)',failed='저장 실패',unavailable='저장할 수 없음'},
 EN={save='Save now',saving='Saving...',saved='Saved (day %d)',failed='Save failed',unavailable='Cannot save'},
}
function M.Text(language,key)
 local t=M.TEXT[language] or M.TEXT.EN
 return t[key] or M.TEXT.EN[key]
end

-- Storage structures whose recipe spacing is the intended footprint. Pocket's
-- Builder:CanBuildAtPoint adds 1.2 to every recipe spacing, so a chest with
-- recipe spacing 1 needs 2.2 units of clearance. Only these recipes are changed.
M.COMPACT_STORAGE={treasurechest=true,icebox=true,dragonflychest=true}
M.NATIVE_SPACING_BONUS=1.2

function M.InstallBuilderSpacing(builder,mode)
 if mode~='compact' or not builder or builder.mobile_pocketfixes_spacing then return false end
 local native=builder.CanBuildAtPoint
 if type(native)~='function' then return false end
 builder.mobile_pocketfixes_spacing=true
 builder.CanBuildAtPoint=function(self,pt,recipe,...)
  if type(recipe)=='table' and M.COMPACT_STORAGE[recipe.name] and type(recipe.min_spacing)=='number' then
   -- Proxy keeps recipe.name (native pond exception) and every other field.
   -- Native radius becomes exactly recipe.min_spacing after its +1.2.
   local proxy=setmetatable({min_spacing=recipe.min_spacing-M.NATIVE_SPACING_BONUS},{__index=recipe})
   return native(self,pt,proxy,...)
  end
  return native(self,pt,recipe,...)
 end
 return true
end

-- RoG twigs are edible WOOD (for Woodie's beaver) while the Pocket beefalo
-- domestication port only accepts VEGGIE/ROUGHAGE. Accept WOOD for twigs only.
function M.InstallBeefaloDiet(eater)
 if not eater or eater.mobile_pocketfixes_diet then return false end
 eater.mobile_pocketfixes_diet=true
 local function ensure(list)
  if type(list)~='table' then return end
  for _,v in ipairs(list) do if v=='WOOD' then return end end
  table.insert(list,'WOOD')
 end
 ensure(eater.foodprefs)
 ensure(eater.ablefoods)
 local native=eater.caneattest
 eater.caneattest=function(inst,food,...)
  local edible=food and food.components and food.components.edible
  if edible and edible.foodtype=='WOOD' and food.prefab~='twigs' then return false end
  if native then return native(inst,food,...) end
  return true
 end
 return true
end

-- Same conditions as the native PauseScreen "Save and quit" path.
function M.CanSave(G)
 local player=G.GetPlayer and G.GetPlayer()
 if not (player and player:IsValid() and player.components.health and not player.components.health:IsDead()) then return false end
 if G.IsGamePurchased and not G.IsGamePurchased() then return false end
 return G.inGamePlay~=false and G.SaveGameIndex~=nil and G.GetWorld and G.GetWorld()~=nil
end

M.state={saving=false,last_auto=nil}

-- Saves through SaveGameIndex:SaveCurrent, the same call the native autosaver
-- and Android focus-loss handler use. onresult(ok, reason) is always called once.
function M.SaveNow(G,onresult)
 local done=false
 local function finish(ok,reason)
  if done then return end
  done=true
  M.state.saving=false
  if G.TheFrontEnd and G.TheFrontEnd.HideSavingIndicator then pcall(G.TheFrontEnd.HideSavingIndicator,G.TheFrontEnd) end
  if onresult then onresult(ok,reason) end
 end
 if M.state.saving then if onresult then onresult(false,'busy') end return false end
 if not M.CanSave(G) then if onresult then onresult(false,'unavailable') end return false end
 M.state.saving=true
 if G.TheFrontEnd and G.TheFrontEnd.ShowSavingIndicator then pcall(G.TheFrontEnd.ShowSavingIndicator,G.TheFrontEnd) end
 if G.TheSystemService and G.TheSystemService.EnableStorage then pcall(G.TheSystemService.EnableStorage,G.TheSystemService,true) end
 local ok,err=pcall(function() G.SaveGameIndex:SaveCurrent(function() finish(true) end) end)
 if not ok then
  if G.print then G.print('[POCKET_FIXES] SAVE_FAILED '..tostring(err)) end
  finish(false,'error')
  return false
 end
 return true
end

function M.ShouldAutoSave(G,cooldown)
 if M.state.saving or not M.CanSave(G) then return false end
 local now=G.GetTime and G.GetTime() or 0
 if M.state.last_auto and now-M.state.last_auto<cooldown then return false end
 return true
end

return M
