-- Inventory Drop Mobile (Pocket API6): the item tap menu gets 1개 버리기 /
-- 전부 버리기 / 줄지어 놓기 next to the stock actions. Pocket routes every
-- touch to the hoverer while its menu is open (FrontEnd:OnTouchStart/End), so
-- the buttons join its hit test and DoMenu instead of taking touches.
local G=GLOBAL
local Core=G.require('mobile_invdrop_core')
local Image=G.require('widgets/image')
local Text=G.require('widgets/text')
local FIRST=10
local DARK,LIGHT=.25,.75
local SCALE_X=1.45
local GAP=12

local function player()local get=G.rawget(G,'GetPlayer');return get and get()end
local function menuitem(hover)
 local slot=hover.item
 local tile=slot and slot.tile
 return tile and tile.item
end
local function colour(name,fallback)
 local c=G.rawget(G,name)
 if c then return c[1],c[2],c[3],c[4] end
 return fallback,fallback,fallback,1
end
local function drop(item,whole,x,z)
 local p=player()
 local inv=p and p.components and p.components.inventory
 if not inv then return nil end
 local _,y=p.Transform:GetWorldPosition()
 return inv:DropItem(item,whole,false,G.Vector3(x,y or 0,z))
end

AddClassPostConstruct('widgets/hoverer',function(hover)
 hover.mobile_drop={}
 local function button()
  local b={}
  b.bg=hover:AddChild(Image('images/ui.xml','button.tex'))
  b.bg:SetScale(SCALE_X,1,1);b.bg:SetTint(DARK,DARK,DARK,1);b.bg:SetClickable(false)
  b.text=hover:AddChild(Text(G.UIFONT,30));b.text:SetClickable(false)
  b.bg:Hide();b.text:Hide()
  return b
 end
 for i=1,3 do hover.mobile_drop[i]=button()end
 local shown={}
 local function hide()
  for _,b in ipairs(hover.mobile_drop)do b.bg:Hide();b.text:Hide();b.id=nil end
  shown={}
 end
 -- Native rows: bg, bg2, bg3. Our column sits beside the lowest shown row and
 -- grows upward (the inventory bar is below), on whichever side has room.
 local function layout()
  if #shown==0 then return end
  local rows={hover.bg}
  if hover.bg2.shown then rows[#rows+1]=hover.bg2 end
  if hover.bg3.shown then rows[#rows+1]=hover.bg3 end
  -- Pocket stacks bg (first action) at the bottom and bg2/bg3 above it.
  local low=rows[1]:GetPosition()
  for _,r in ipairs(rows)do local p=r:GetPosition();if p.y<low.y then low=p end end
  local top=hover.bg:GetPosition()
  local step=hover.bg2:GetPosition().y-top.y
  step=math.abs(step)>1 and math.abs(step) or 75
  local w=hover.bg:GetSize()
  local s=hover.bg:GetScale().x
  local half=w*s/2
  local ours=w*SCALE_X/2
  local sw=G.TheSim:GetScreenSize()
  local side=hover:GetWorldPosition().x>sw*.55 and -1 or 1
  local x=top.x+side*(half+GAP+ours)
  for i,b in ipairs(shown)do
   local y=low.y+(#shown-i)*step
   b.bg:SetPosition(x,y,0);b.text:SetPosition(x,y-2,0)
  end
  -- Food Values puts its tooltip beside the menu at title height; move it
  -- past this column (or to the other side) so they never overlap.
  local tip=hover.mobile_food_tooltip
  if tip and tip.shown then
   local tw=tip:GetRegionSize()
   local hs=hover:GetScale().x
   local hx=hover:GetWorldPosition().x
   local ty=tip:GetPosition().y
   local beyond=x+side*(ours+GAP+tw/2)
   local edge=hx+(beyond+side*tw/2)*hs
   if hs>0 and (edge<16 or edge>sw-16) then beyond=top.x-side*(half+GAP+tw/2)end
   tip:SetPosition(beyond,ty,0)
  end
 end
 local start=hover.StartMenu
 hover.StartMenu=function(self,...)
  hide()
  local item=menuitem(self)
  local result=start(self,...)
  for i,spec in ipairs(Core.Buttons(item))do
   local b=self.mobile_drop[i]
   b.id=spec.id;b.text:SetString(spec.label);b.bg:Show();b.text:Show()
   shown[#shown+1]=b
  end
  layout()
  return result
 end
 local finish=hover.EndMenu
 hover.EndMenu=function(self,...)hide();return finish(self,...)end
 local highlight=hover.UpdateHighlightedActions
 hover.UpdateHighlightedActions=function(self,x,y,...)
  local result=highlight(self,x,y,...)
  if result~=-1 or not self.inMenu then return result end
  for i,b in ipairs(shown)do
   local w,h=b.bg:GetSize()
   local sc=b.bg:GetScale()
   local p=b.bg:GetWorldPosition()
   if Core.Hit(x,y,p.x,p.y,w*sc.x,h*sc.y)then self.highlightedAction=FIRST+i;return FIRST+i end
  end
  return result
 end
 local domenu=hover.DoMenu
 hover.DoMenu=function(self,...)
  local b=shown[(self.highlightedAction or -1)-FIRST]
  if not b then return domenu(self,...)end
  local item,p=menuitem(self),player()
  if item and p then
   local x,_,z=p.Transform:GetWorldPosition()
   local cam=G.rawget(G,'TheCamera')
   local axes
   if cam and cam.GetRightVec and cam.GetDownVec then local r,d=cam:GetRightVec(),cam:GetDownVec();axes={r.x,r.z,d.x,d.z}end
   if Core.Run(b.id,item,x,z,drop,axes)>0 and p.SoundEmitter then p.SoundEmitter:PlaySound('dontstarve/HUD/click_object')end
  end
 end
 local update=hover.OnUpdate
 hover.OnUpdate=function(self,...)
  local result=update(self,...)
  if #shown>0 then
   if not self.inMenu then hide();return result end
   layout()
   for i,b in ipairs(shown)do
    local on=self.highlightedAction==FIRST+i
    local t=on and LIGHT or DARK
    b.bg:SetTint(t,t,t,1)
    if on then b.text:SetColour(colour('MENU_HIGHLIGHT_TEXT_COLOUR',0))else b.text:SetColour(colour('MENU_TEXT_COLOUR',1))end
   end
  end
  return result
 end
end)
