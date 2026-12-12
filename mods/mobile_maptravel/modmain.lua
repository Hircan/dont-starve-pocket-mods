-- Map Travel Mobile (Pocket API6): long-press a spot on the map, release, and
-- the character walks there leg by leg, stepping round objects in the way and
-- stopping when hit, in darkness, on a blocked path or on any joystick/tap movement.
local G=GLOBAL
local Core=G.require('mobile_maptravel_core')
local Text=G.require('widgets/text')
-- Pocket's MiniMap has no map->world call; this projection was measured on
-- 1.19.22 (see tests/maptravel-core.lua).
local CAL={k=.22,s=1,turn=0,flip=1}

local function realtime()
 local f=G.rawget(G,'GetTimeReal') or G.rawget(G,'GetTime')
 return f and f() or 0
end
local function player()local get=G.rawget(G,'GetPlayer');return get and get()end
local function heading()
 local cam=G.rawget(G,'TheCamera')
 if not cam then return 0 end
 if cam.GetHeadingTarget then return cam:GetHeadingTarget()end
 return cam.headingtarget or 0
end

-- HUD status line.
local status
local function say(text,seconds)
 if not status then return end
 status:SetString(text);status:Show()
 status.until_t=seconds and realtime()+seconds or nil
end
AddClassPostConstruct('widgets/controls',function(controls)
 -- Above the inventory bar, clear of the HUD minimap at the top.
 local root=controls.bottom_root or controls.top_root
 if not root then return end
 status=root:AddChild(Text(G.UIFONT,32))
 status:SetPosition(0,controls.bottom_root and 110 or -200,0);status:SetClickable(false);status:Hide()
 local update=controls.OnUpdate
 controls.OnUpdate=function(self,...)
  if status.until_t and realtime()>=status.until_t then status.until_t=nil;status:Hide()end
  local p=player();local run=p and p.mobile_travel
  if run and run.active then
   if run.planning then say(Core.MESSAGES.planning)
   else say('목적지로 이동 중 · 남은 거리 '..math.floor(run:Remaining()+.5))end
  end
  if update then return update(self,...)end
 end
end)

local function passable(x,z)
 local world=G.GetWorld()
 local map=world and world.Map
 if not map or not map.GetTileAtPoint then return true end
 local tile=map:GetTileAtPoint(x,0,z)
 local ground=G.rawget(G,'GROUND')
 return tile and tile~=0 and not (ground and (tile==ground.IMPASSABLE or tile==ground.INVALID))
end

-- Different landmasses (the engine numbers islands): no walking route exists.
local function otherisland(x0,z0,x1,z1)
 local world=G.GetWorld()
 local map=world and world.Map
 if not map or not map.GetIslandAtPoint then return false end
 local none=G.rawget(G,'NO_ISLAND')
 local ok,a=G.pcall(map.GetIslandAtPoint,map,x0,0,z0)
 local ok2,b=G.pcall(map.GetIslandAtPoint,map,x1,0,z1)
 if not ok or not ok2 or a==nil or b==nil then return false end
 return a~=none and b~=none and a~=b
end

local function stoptravel(p,reason)
 local run=p and p.mobile_travel
 if run and run.active then run:Finish(reason)end
end

local function travel(p,tx,tz)
 stoptravel(p,'cancelled')
 if not passable(tx,tz)then say(Core.MESSAGES.blocked,2.5);return end
 local sx,_,sz=p.Transform:GetWorldPosition()
 if otherisland(sx,sz,tx,tz)then say(Core.MESSAGES.island,2.5);return end
 local loco=p.components.locomotor
 local run
 local hooks={
  pos=function()local x,_,z=p.Transform:GetWorldPosition();return x,z end,
  go=function(x,z)p.mobile_travel_issuing=true;loco:GoToPoint(G.Vector3(x,0,z),nil,true);p.mobile_travel_issuing=false end,
  stop=function()loco:Stop()end,
  replan=function(x,z)return Core.NewPlanner(x,z,tx,tz,passable)end,
  log=function(msg)print('[MAPTRAVEL] '..msg)end,
  now=function()return G.GetTime()end,
  blockers=function(x,z,radius)
   local list={}
   local sim=G.rawget(G,'TheSim')
   if not (sim and sim.FindEntities) then return list end
   for _,e in ipairs(sim:FindEntities(x,0,z,radius,{'blocker'}) or {})do
    if e~=p and e.Transform and e.Physics and not (e.components and e.components.locomotor) then
     local ex,_,ez=e.Transform:GetWorldPosition()
     local r=e.Physics.GetRadius and e.Physics:GetRadius() or 1
     list[#list+1]={x=ex,z=ez,r=r}
    end
   end
   return list
  end,
  dark=function()
   local clock=G.rawget(G,'GetClock') and G.GetClock()
   local lw=p.LightWatcher
   return clock and clock:IsNight() and lw and lw.IsInLight and not lw:IsInLight() or false
  end,
  steering=function()
   local pc=p.components.playercontroller
   if pc and pc.directwalking then return true end
   if p.bufferedaction or loco.bufferedaction then return true end
   local dest=loco.dest
   if run and run.gx and dest and dest.GetPoint then
    -- Dest:GetPoint returns x,y,z (or a point on some builds).
    local dx,_,dz=dest:GetPoint()
    if type(dx)=='table' then dx,dz=dx.x,dx.z end
    if dx and dz and Core.Dist(dx,dz,run.gx,run.gz)>1 then return true end
   end
   return false
  end,
  done=function(reason)
   if p.mobile_travel_task then p.mobile_travel_task:Cancel();p.mobile_travel_task=nil end
   if p.mobile_travel_plan then p.mobile_travel_plan:Cancel();p.mobile_travel_plan=nil end
   local px,_,pz=p.Transform:GetWorldPosition()
   print(string.format('[MAPTRAVEL] %s at %.1f,%.1f target %.1f,%.1f (bends %d, side-steps %d, replans %d)',tostring(reason),px,pz,tx,tz,run.bends or 0,run.sidesteps or 0,run.replans or 0))
   say(Core.MESSAGES[reason] or Core.MESSAGES.cancelled,2.5)
  end,
 }
 local planner=Core.NewPlanner(sx,sz,tx,tz,passable)
 run=Core.NewRun(tx,tz,hooks,planner)
 p.mobile_travel=run
 -- First slice now (short trips start walking at once), the rest a slice
 -- per frame so a long search never freezes the game. The task stays for the
 -- whole run: a partial route searches again on the way.
 run:Plan()
 if not run.active then return end
 p.mobile_travel_plan=p:DoPeriodicTask(G.rawget(G,'FRAMES') or 1/30,function()run:Plan()end)
 p.mobile_travel_task=p:DoPeriodicTask(Core.STEP,function()run:Step()end)
 if not p.mobile_travel_listening then
  p.mobile_travel_listening=true
  -- Any joystick or tap-to-walk cancels at once; the periodic check alone
  -- can miss a short joystick push.
  local rid,gtp=loco.RunInDirection,loco.GoToPoint
  loco.RunInDirection=function(self,...)stoptravel(p,'cancelled');return rid(self,...)end
  loco.GoToPoint=function(self,...)
   if not p.mobile_travel_issuing then stoptravel(p,'cancelled')end
   return gtp(self,...)
  end
  p:ListenForEvent('attacked',function(inst)stoptravel(inst,'attacked')end)
 end
end

AddClassPostConstruct('widgets/mapwidget',function(w)
 local real=w.minimap
 if not real then return end
 local view={ox=0,oy=0}
 w.mobile_travel_view=view
 -- Track pan offset: every MapWidget path goes through self.minimap.
 local proxy=G.setmetatable({},{__index=function(_,key)
  local v=real[key]
  if type(v)=='function' then return function(_,...)return v(real,...)end end
  return v
 end})
 local hold
 -- The engine applies an Offset scaled by the zoom at call time, so keep
 -- the running total in zoom-1 units (this is what makes pinch pivot work).
 proxy.Offset=function(_,dx,dy)
  local z=real:GetZoom() or 1
  view.ox=view.ox+(dx or 0)*z;view.oy=view.oy+(dy or 0)*z
  if hold and not hold.fired then
   -- Offset is 0.1 per dragged pixel: past ~10 px of panning it is a drag.
   hold.pan=(hold.pan or 0)+math.abs(dx or 0)+math.abs(dy or 0)
   if hold.pan>1 then hold=nil end
  end
  return real:Offset(dx,dy)
 end
 proxy.ResetOffset=function(_)view.ox,view.oy=0,0;return real:ResetOffset()end
 w.minimap=proxy
 local start,finish,move,update=w.OnTouchStart,w.OnTouchEnd,w.OnTouchMove,w.OnUpdate
 local label=w:AddChild(Text(G.UIFONT,34));label:SetClickable(false);label:Hide()
 w.OnTouchStart=function(self,id,x,y,...)
  if (self.numTouches or 0)==0 then hold={id=id,x=x,y=y,t=realtime()}else hold=nil;label:Hide()end
  return start(self,id,x,y,...)
 end
 w.OnTouchMove=function(self,id,x,y,...)
  if hold and id==hold.id then
   local d2=(x-hold.x)^2+(y-hold.y)^2
   if not hold.fired and d2>Core.HOLD_SLOP^2 then hold=nil
   elseif hold.fired and d2>Core.CANCEL_SLOP^2 then
    -- A clear drag after the hold fired means the player wanted to pan:
    -- drop the target and let the map move again.
    hold=nil;label:Hide()
   end
  end
  if hold and hold.fired then return end
  return move(self,id,x,y,...)
 end
 w.OnUpdate=function(self,dt,...)
  if hold and not hold.fired then hold.frames=(hold.frames or 0)+1 end
  -- Frames as well as time: after a load hitch the drag's move events arrive
  -- late, and a time-only check would fire before seeing them.
  if hold and not hold.fired and (self.numTouches or 0)==1 and (hold.frames or 0)>=Core.HOLD_FRAMES and realtime()-hold.t>=Core.HOLD then
   local p=player()
   if p then
    local sw,sh=G.TheSim:GetScreenSize()
    local px,_,pz=p.Transform:GetWorldPosition()
    local v={ox=view.ox,oy=view.oy,zoom=real:GetZoom(),rotation=real.GetRotation and real:GetRotation() or 0,heading=heading()}
    hold.tx,hold.tz=Core.ScreenToWorld(hold.x,hold.y,sw,sh,v,{x=px,z=pz},CAL)
    hold.fired=true
    label:SetString(passable(hold.tx,hold.tz) and '손을 떼면 이동 · 끌면 취소' or '갈 수 없는 곳')
    local s=self:GetScale()
    label:SetPosition((hold.x-sw/2)/math.max(.01,s.x),(hold.y-sh/2)/math.max(.01,s.y)+40,0);label:Show()
   end
  end
  if update then return update(self,dt,...)end
 end
 w.OnTouchEnd=function(self,id,...)
  local h=hold
  if h and id==h.id then hold=nil end
  local result=finish(self,id,...)
  if h and h.fired and id==h.id then
   label:Hide()
   local p=player()
   if p and p.components.locomotor then
    G.TheFrontEnd:PopScreen()
    travel(p,h.tx,h.tz)
   end
  end
  return result
 end
end)
