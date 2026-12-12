-- Pocket API6: move the existing native button; do not replace its input hooks.
local G=GLOBAL
local function config(key,default)
 local value=GetModConfigData(key)
 if value==nil then return default end
 return value
end
local target=config('target','clock')
if target~='clock' and target~='weather' then target='clock' end
local function offset(key)
 local n=config(key,0)
 return type(n)=='number' and n==n and n>=-1000 and n<=1000 and n or 0
end
local dx,dy=offset('offset_x'),offset('offset_y')
-- GetScale includes ancestors; divide to recover each local scale. Stop at
-- the chosen root so native proportional scaling/anchors stay with the root.
local function inroot(widget,root)
 local x,y=0,0
 while widget and widget~=root do
  if not widget.parent then return end
  local p=widget:GetPosition()
  local s,ps=widget:GetScale(),widget.parent:GetScale()
  if ps.x==0 or ps.y==0 then return end
  x,y=p.x+x*s.x/ps.x,p.y+y*s.y/ps.y
  widget=widget.parent
 end
 if widget==root then return x,y end
end
AddClassPostConstruct('widgets/controls',function(controls)
 if controls.mobile_pauseposition then return end
 local map=controls.mapcontrols
 local button=map and map.pauseBtn
 local root=controls.topright_root
 if not button or not root or not controls.clock then return end
 -- Both native bottomright_root and topright_root use the same proportional
 -- mode and HUD scale. AddChild detaches the old parent without recreating art,
 -- changing the button scale, or touching its callback/OnTouchEnd.
 root:AddChild(button)
 controls.mobile_pauseposition=true
 local function place()
  local anchor=target=='weather' and controls.status and controls.status.temperature or controls.clock
  local x,y=inroot(anchor,root)
  if not x then x,y=inroot(controls.clock,root) end
  if not x then return end
  x,y=x-104+dx,y+dy
  local rs=root:GetScale()
  local bw,bh=button:GetSize()
  local bs=button:GetScale()
  if rs.x<=0 or rs.y<=0 then return end
  -- ImageButton focus enlarges its image to 1.2 times the native size.
  local rx,ry=bw*bs.x/rs.x*.6,bh*bs.y/rs.y*.6
  if target=='clock' then
   -- The moon is drawn left of its animation origin, including transitions.
   -- Keep this reservation even while its native animation is hidden.
   local moon=controls.clock.moonanim or controls.clock
   local mx=inroot(moon,root)
   if mx then x=math.min(x,mx-95*moon:GetScale().x/rs.x-rx-8+dx) end
  end
  -- While wet, the moisture badge sits left of hunger; never overlap it.
  local wet=controls.status and controls.status.moisturemeter
  if wet then
   local wx,wy=inroot(wet,root)
   if wx then
    local ws=wet:GetScale()
    -- The drawn badge disk is about 36 units in radius.
    local hw,hh=36*ws.x/rs.x,36*ws.y/rs.y
    if y-ry<wy+hh+4 and y+ry>wy-hh-4 then x=math.min(x,wx-hw-rx-8) end
   end
  end
  -- Publish the preferred rectangle before map avoidance. The map must not
  -- chase the displaced button, or the two OnUpdate wrappers can drift.
  controls.mobile_pauseposition_bounds={left=x-rx,right=x+rx,bottom=y-ry,top=y+ry}
  local panel=controls.mobile_minimap_panel
  if panel and not panel.removed and panel.mapsize and controls.top_root and panel.parent==controls.top_root then
   local scale=controls.top_root:GetScale()
   local rs=root:GetScale()
   local width=G.TheSim:GetScreenSize()
   if scale.x>0 and rs.x>0 and rs.y>0 then
    -- Minimap uses top_root (middle/top), pause uses right/top. Convert its
    -- logical rectangle to the right root, including different HUD scales.
    local p=panel:GetPosition()
    local cx=(p.x*scale.x-width/2)/rs.x
    local cy=p.y*scale.y/rs.y
    local hw=panel.mapsize.w*scale.x/rs.x/2
    local hh=panel.mapsize.h*scale.y/rs.y/2
    local bw,bh=button:GetSize()
    local bs=button:GetScale()
    -- Native ImageButton focus grows its image 1.2x. Reserve that footprint.
    local rx,ry=bw*bs.x/rs.x*.6,bh*bs.y/rs.y*.6
    local gap=8
    if x+rx+gap>cx-hw and x-rx-gap<cx+hw and y+ry+gap>cy-hh and y-ry-gap<cy+hh then
     local left=cx-hw-rx-gap
     if left-rx-gap >= -width/rs.x then
      x=left
     else
      -- On a narrow viewport there may be no left-side gap. Keep the
      -- button visible at the left edge and below the map instead.
      x=-width/rs.x+rx+gap
      y=cy-hh-ry-gap
     end
    end
   end
  end
  button:SetPosition(x,y,0)
 end
 local update=controls.OnUpdate
 controls.OnUpdate=function(self,dt,...)
  local result=update and update(self,dt,...)
  place()
  return result
 end
 place()
end)

