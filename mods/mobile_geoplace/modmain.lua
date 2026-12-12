-- Geometric Place Mobile (Pocket API6): while planting or building, the
-- preview snaps to an even grid and dots round it show where the next ones
-- fit (green) or not (red), so rows come out evenly spaced.
local G=GLOBAL
local Core=G.require('mobile_geoplace_core')
local Image=G.require('widgets/image')

local function config(key,default)local v=GetModConfigData(key);if v==nil then return default end;return v end
local GRID=config('grid','auto')
local MARKERS=config('markers',true)
local RANGE=config('range',Core.RANGE)
if GRID==0 or GRID==false then GRID=nil end

local function player()local get=G.rawget(G,'GetPlayer');return get and get()end
local function realtime()
 local f=G.rawget(G,'GetTimeReal') or G.rawget(G,'GetTime')
 return f and f() or 0
end

-- Walls and fences (snap_to_meters) and turf (snap_to_tile) already sit on
-- the game's own grid.
local function spacing(placer)
 if not GRID or placer.snap_to_meters or placer.snap_to_tile then return nil end
 local item=placer.invobject
 local dep=item and item.components and item.components.deployable
 if dep then return Core.Spacing(GRID,dep.min_spacing or 2,nil)end
 if placer.recipe then return Core.Spacing(GRID,nil,placer.recipe.min_spacing or 3.2)end
 return Core.Spacing(GRID,nil,nil)
end

-- Action Queue builds its own lattice: leave its placements alone.
local function queueing(p)
 local q=p and p.components and p.components.mobile_actionqueuer
 return q and q.action_thread~=nil
end

local function test(placer,x,z)
 if not placer.testfn then return true end
 local ok,res=G.pcall(placer.testfn,G.Vector3(x,0,z))
 return ok and res and true or false
end

-- Markers: plain HUD images projected from the ground each refresh.
local function markers(placer)
 local m=placer.mobile_geoplace_marks
 if not m then m={dots={},t=-1};placer.mobile_geoplace_marks=m end
 return m
end
local function hidemarks(placer)
 local m=placer.mobile_geoplace_marks
 if m then for _,d in ipairs(m.dots)do d:Hide()end;m.shown=false end
end
local function killmarks(placer)
 local m=placer.mobile_geoplace_marks
 if m then for _,d in ipairs(m.dots)do d:Kill()end;placer.mobile_geoplace_marks=nil end
end
local function drawmarks(placer,cx,cz,s)
 local m=markers(placer)
 local now=realtime()
 -- Re-test only when the centre moved or every REFRESH seconds; projection
 -- is cheap and follows the camera every frame.
 if m.cx~=cx or m.cz~=cz or m.s~=s or now-m.t>=Core.REFRESH then
  m.cx,m.cz,m.s,m.t=cx,cz,s,now
  m.points=Core.Points(cx,cz,s,RANGE)
  for _,pt in ipairs(m.points)do pt.ok=test(placer,pt.x,pt.z)end
 end
 local sim=G.TheSim
 for i,pt in ipairs(m.points)do
  local d=m.dots[i]
  if not d then
   d=Image('images/global.xml','square.tex');d:SetClickable(false);m.dots[i]=d
  end
  local sx,sy=sim:GetScreenPos(pt.x,0,pt.z)
  if sx and sy then
   d:SetPosition(sx,sy,0)
   local size=pt.centre and 12 or 8
   d:SetSize(size,size)
   if pt.ok then d:SetTint(.35,1,.35,pt.centre and .95 or .75)else d:SetTint(1,.3,.3,.6)end
   d:Show()
  else d:Hide()end
 end
 for i=#m.points+1,#m.dots do m.dots[i]:Hide()end
 m.shown=true
end

AddComponentPostInit('placer',function(placer)
 local update,place=placer.OnUpdate,placer.DoPlace
 placer.OnUpdate=function(self,dt,...)
  local result=update(self,dt,...)
  local s=spacing(self)
  local p=player()
  if not s or not p or queueing(p) then hidemarks(self);return result end
  local inst=self.inst
  local x,_,z=inst.Transform:GetWorldPosition()
  local sx,sz=Core.SnapPoint(x,z,s)
  -- The game parents an idle placer to the player (1 unit ahead); take it
  -- off so it can sit on the grid. The game re-parents it next frame anyway.
  if inst.parent then inst.parent:RemoveChild(inst)end
  inst.Transform:SetPosition(sx,0,sz)
  self.mobile_geoplace_pos={x=sx,z=sz}
  self.can_build=test(self,sx,sz)
  if inst.AnimState then
   if self.can_build then inst.AnimState:SetAddColour(.25,.75,.25,0)else inst.AnimState:SetAddColour(.75,.25,.25,0)end
  end
  local visible=not (inst.entity and inst.entity.IsVisible) or inst.entity:IsVisible()
  if MARKERS and visible then drawmarks(self,sx,sz,s)else hidemarks(self)end
  return result
 end
 -- Placing by tap or the action button: use the snapped spot.
 placer.DoPlace=function(self,pt,...)
  local s=spacing(self)
  if s and not queueing(player()) then
   if pt then
    local sx,sz=Core.SnapPoint(pt.x,pt.z,s);pt=G.Vector3(sx,0,sz)
   elseif self.mobile_geoplace_pos then
    pt=G.Vector3(self.mobile_geoplace_pos.x,0,self.mobile_geoplace_pos.z)
   end
  end
  return place(self,pt,...)
 end
 placer.inst:ListenForEvent('onremove',function()killmarks(placer)end)
end)

-- Pocket's touch release also sends its own DEPLOY at the raw touch point
-- (after the placer's), and the last one wins. Snap any planting action for
-- the item whose preview is up, whichever path built it.
AddComponentPostInit('locomotor',function(loco)
 local push=loco.PushAction
 loco.PushAction=function(self,ba,...)
  local deploy=G.rawget(G,'ACTIONS') and G.ACTIONS.DEPLOY
  if ba and deploy and ba.action==deploy and ba.pos then
   local pc=self.inst.components and self.inst.components.playercontroller
   local placer=pc and pc.deployplacer and pc.deployplacer.components.placer
   if placer and placer.invobject==ba.invobject and not queueing(self.inst) then
    local s=spacing(placer)
    if s then local sx,sz=Core.SnapPoint(ba.pos.x,ba.pos.z,s);ba.pos=G.Vector3(sx,0,sz)end
   end
  end
  return push(self,ba,...)
 end
end)

-- Building on touch release uses the raw touch point, not the preview: snap
-- it the same way while that recipe's preview is up.
AddComponentPostInit('builder',function(builder)
 local make=builder.MakeRecipe
 builder.MakeRecipe=function(self,recipe,pt,...)
  local pc=self.inst.components.playercontroller
  local placer=pc and pc.placer and pc.placer_recipe==recipe and pc.placer.components.placer
  if pt and placer and not queueing(self.inst) then
   local s=spacing(placer)
   if s then local sx,sz=Core.SnapPoint(pt.x,pt.z,s);pt=G.Vector3(sx,0,sz)end
  end
  return make(self,recipe,pt,...)
 end
end)
