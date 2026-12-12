-- Quick Swap: one button beside the action buttons. Tap runs the active
-- category, hold opens a radial wheel to pick another category.
local G=GLOBAL
local function config(key,default)local v=GetModConfigData(key);if v==nil then return default end;return v end
local options={
 language=config('language','KO'),
 x=config('offset_x',0),y=config('offset_y',0),scale=config('scale',1),
}
-- Native sidepanel coordinates: the punch button sits at (10,-260).
local BASE_X,BASE_Y=-110,-262

local function attach(player)
 if not player or not player.HUD or not player.HUD.controls then return end
 if G.GetPlayer and G.GetPlayer()~=player then return end
 local controls=player.HUD.controls
 local parent=controls.sidepanel or controls.bottomright_root
 if not parent then return end
 local wheel=player.mobile_quickswap
 if not wheel then
  local Wheel=G.require('widgets/mobile_quickswapwheel')
  wheel=parent:AddChild(Wheel(player,{G=G,language=options.language,bar=controls.inv}))
  wheel:SetPosition(BASE_X+options.x,BASE_Y+options.y,0)
  wheel:SetScale(options.scale,options.scale,options.scale)
  player.mobile_quickswap=wheel
  player:ListenForEvent('onremove',function()wheel:CancelAll();wheel:Kill()end)
  print('[QUICKSWAP] READY categories='..#wheel.categories)
 end
 local pc=player.components.playercontroller
 if pc then wheel:BindController(pc)end
 return wheel
end

AddClassPostConstruct('widgets/controls',function(controls)
 -- Controls' constructor runs before HUD.controls is assigned. Wait one tick.
 if controls.owner then controls.owner:DoTaskInTime(0,function(player)attach(player)end)end
end)
AddComponentPostInit('playercontroller',function(pc)
 pc.inst:DoTaskInTime(0,function(player)attach(player)end)
end)
AddClassPostConstruct('screens/playerhud',function(hud)
 local hide=hud.Hide
 hud.Hide=function(self,...)
  local player=G.GetPlayer and G.GetPlayer()
  if player and player.mobile_quickswap then player.mobile_quickswap:CancelAll()end
  return hide(self,...)
 end
end)
