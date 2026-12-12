-- Quick Swap button with a press-and-drag radial wheel. Stock widgets and
-- atlases only. Touch handling follows the ActionQueue toolbar: the native
-- ImageButton owns the touch, and its move/end/cancel are wrapped per owner.
local Widget=require 'widgets/widget'
local Image=require 'widgets/image'
local ImageButton=require 'widgets/imagebutton'
local Text=require 'widgets/text'
local QS=require 'mobile_quickswap'

local BUTTON=80
local PETAL=70
local RADIUS=140
local MOVE_CANCEL=24
local ARC_FROM,ARC_TO=60,205 -- degrees, y-up: opens up-left, clear of the action buttons and inventory bar

local function atan2(y,x)
 if math.atan2 then return math.atan2(y,x)end
 if x==0 then return y>=0 and math.pi/2 or -math.pi/2 end
 local a=math.atan(y/x);if x<0 then a=a+math.pi end;return a
end
local function angleDiff(a,b)
 local d=(a-b)%360;if d>180 then d=360-d end;return d
end
local function font()return BUTTONFONT or UIFONT end

local QuickSwapWheel=Class(Widget,function(self,player,options)
 Widget._ctor(self,'MobileQuickSwap')
 self.player=player
 self.options=options or {}
 self.G=self.options.G or _G
 self.language=self.options.language or 'KO'
 self.state=QS.NewState()
 self.touches={}
 self.notice=nil;self.noticeTime=0
 self.button=self:AddChild(ImageButton('images/hud.xml','stick_background.tex','stick_background.tex','stick_background.tex'))
 self.button.image:SetTint(.08,.08,.08,.85)
 self.button.image:SetSize(BUTTON,BUTTON)
 -- Native ImageButton swaps textures on focus/press, which restores the
 -- texture's own (large) size: keep the disk at button size.
 local image=self.button.image
 local setTexture=image.SetTexture
 image.SetTexture=function(img,...)setTexture(img,...);img:SetSize(BUTTON,BUTTON)end
 self.icon=self.button:AddChild(Image('images/hud.xml','equip_slot.tex'))
 self.icon:SetClickable(false);self.icon:SetSize(52,52)
 self.label=self:AddChild(Text(font(),22))
 self.label:SetPosition(0,-BUTTON/2-12,0);self.label:SetColour(1,1,1,1);self.label:SetClickable(false)
 self.wheel=self:AddChild(Widget('MobileQuickSwapWheel'))
 self.wheel:Hide()
 self.petals={}
 self:SetCategories(QS.Categories(self.G,self.options.bar))
 self.active=self.categories[1]
 self:InstallTouch()
 self:StartUpdating()
 self:Refresh()
end)

function QuickSwapWheel:SetCategories(list)
 self.categories=list
 for _,petal in ipairs(self.petals)do petal:Kill()end
 self.petals={}
 local n=#list
 for i,category in ipairs(list)do
  local petal=self.wheel:AddChild(Widget('MobileQuickSwapPetal'..i))
  petal.bg=petal:AddChild(Image('images/hud.xml','stick_background.tex'))
  petal.bg:SetSize(PETAL,PETAL);petal.bg:SetTint(.08,.08,.08,.9);petal.bg:SetClickable(false)
  petal.icon=petal:AddChild(Image(category.atlas or QS.FOOD_ICON[1],category.image or QS.FOOD_ICON[2]))
  petal.icon:SetPosition(0,6,0);petal.icon:SetSize(40,40);petal.icon:SetClickable(false)
  -- Label inside the disk so neighbouring petals never cover it.
  petal.text=petal:AddChild(Text(font(),18))
  petal.text:SetPosition(0,-PETAL/2+14,0);petal.text:SetString(QS.Text(self.language,category.id));petal.text:SetClickable(false)
  local deg=n>1 and ARC_FROM+(ARC_TO-ARC_FROM)*(i-1)/(n-1)or 90
  petal.angle=deg
  local r=math.rad and math.rad(deg)or deg*math.pi/180
  petal.home={x=math.cos(r)*RADIUS,y=math.sin(r)*RADIUS}
  petal:SetPosition(petal.home.x,petal.home.y,0)
  petal.category=category
  self.petals[i]=petal
 end
 if self.active then
  local keep
  for _,c in ipairs(list)do if c.id==self.active.id then keep=c end end
  self.active=keep or list[1]
 end
end

function QuickSwapWheel:Notice(reason)
 if reason then self.notice=QS.Text(self.language,reason);self.noticeTime=1.5 end
 self:Refresh()
end

function QuickSwapWheel:Refresh()
 local category=self.active
 local item,reason=QS.Target(self.state,self.player,category)
 local invitem=item and item.components.inventoryitem
 if invitem then
  self.icon:SetTexture(invitem:GetAtlas(),invitem:GetImage())
 elseif category then
  self.icon:SetTexture(category.atlas or QS.FOOD_ICON[1],category.image or QS.FOOD_ICON[2])
 end
 self.icon:SetSize(52,52)
 local ready=item~=nil
 self.icon:SetTint(1,1,1,ready and 1 or .4)
 self.label:SetString(self.notice or(category and QS.Text(self.language,category.id)or ''))
 for _,petal in ipairs(self.petals)do
  local target=QS.Target(self.state,self.player,petal.category)
  local selected=petal==self.selected
  petal.icon:SetTint(1,1,1,target and 1 or .4)
  petal.bg:SetTint(selected and .25 or .08,selected and .2 or .08,selected and .05 or .08,.9)
  petal:SetScale(selected and 1.2 or 1)
  local push=selected and 1.12 or 1
  petal:SetPosition(petal.home.x*push,petal.home.y*push,0)
 end
end

function QuickSwapWheel:Execute(category)
 local ok,reason=QS.Perform(self.G,self.state,self.player,category)
 if ok then self.notice=nil else self:Notice(reason)end
 self:Refresh()
 return ok,reason
end

-- Keep the open wheel inside the screen: shift it by any overflow.
function QuickSwapWheel:ClampWheel()
 self.wheel:SetPosition(0,0,0)
 local sim=TheSim
 if not(sim and sim.GetScreenSize and self.wheel.GetWorldPosition)then return end
 local w,h=sim:GetScreenSize()
 local centre=self.wheel:GetWorldPosition()
 local first=self.petals[1]
 if not(w and h and centre and first)then return end
 local fp=first:GetWorldPosition()
 local dx,dy=fp.x-centre.x,fp.y-centre.y
 local scale=math.sqrt(dx*dx+dy*dy)/RADIUS
 if scale<=0 then return end
 local margin=(PETAL/2+24)*scale
 local sx,sy=0,0
 for _,petal in ipairs(self.petals)do
  local p=petal:GetWorldPosition()
  if p.x+margin>w then sx=math.min(sx,w-margin-p.x)end
  if p.x-margin<0 then sx=math.max(sx,margin-p.x)end
  if p.y+margin>h then sy=math.min(sy,h-margin-p.y)end
  if p.y-margin<0 then sy=math.max(sy,margin-p.y)end
 end
 if sx~=0 or sy~=0 then self.wheel:SetPosition(sx/scale,sy/scale,0)end
end

function QuickSwapWheel:Open(touch)
 if self.options.bar then self:SetCategories(QS.Categories(self.G,self.options.bar))end
 touch.held=true
 self.selected=nil
 self.isopen=true
 self.wheel:Show()
 self:ClampWheel()
 local centre=self.wheel.GetWorldPosition and self.wheel:GetWorldPosition()
 touch.cx=centre and centre.x or touch.x0
 touch.cy=centre and centre.y or touch.y0
 self:Select(touch,touch.x,touch.y)
end

function QuickSwapWheel:Close()
 self.selected=nil
 self.isopen=false
 self.wheel:Hide()
 self:Refresh()
end

function QuickSwapWheel:IsOpen()return self.isopen==true end

function QuickSwapWheel:DeadZone()
 local h=TheSim and TheSim.GetScreenSize and select(2,TheSim:GetScreenSize())
 return math.max(30,(h or 900)*.05)
end

-- Sector by drag angle from the wheel centre; nearest petal angle wins, so
-- there are no gaps between sectors. Inside the dead zone nothing is chosen.
function QuickSwapWheel:Select(touch,x,y)
 local dx,dy=x-(touch.cx or touch.x0),y-(touch.cy or touch.y0)
 local chosen
 if dx*dx+dy*dy>=self:DeadZone()^2 then
  local deg=atan2(dy,dx)*180/math.pi
  local best
  for _,petal in ipairs(self.petals)do
   local d=angleDiff(deg,petal.angle)
   if not best or d<best then best,chosen=d,petal end
  end
 end
 if chosen~=self.selected then self.selected=chosen;self:Refresh()end
end

function QuickSwapWheel:CancelAll()
 for _,touch in pairs(self.touches)do touch.cancelled=true end
 if self.selected or self.isopen then self:Close()end
end

function QuickSwapWheel:InstallTouch()
 local wheel=self
 local nativeStart=self.button.OnTouchStart
 local function bindOwner(owner)
  if owner._mobile_quickswap_owner==wheel then return end
  owner._mobile_quickswap_owner=wheel
  local move,finish,cancel=owner.OnTouchMove,owner.OnTouchEnd,owner.OnTouchCancel
  owner.OnTouchMove=function(widget,id,x,y)
   local touch=wheel.touches[id]
   if not touch then if move then return move(widget,id,x,y)end;return end
   touch.x,touch.y=x,y
   if touch.cancelled then return end
   if touch.held then wheel:Select(touch,x,y)
   elseif (x-touch.x0)^2+(y-touch.y0)^2>MOVE_CANCEL^2 then touch.cancelled=true end
  end
  owner.OnTouchEnd=function(widget,id)
   local touch=wheel.touches[id]
   if not touch then if finish then return finish(widget,id)end;return false end
   wheel.touches[id]=nil
   widget.down=false
   if widget.o_pos then widget:SetPosition(widget.o_pos)end
   if touch.cancelled then wheel:Close();return true end
   if touch.held then
    local chosen=wheel.selected
    wheel:Close()
    if chosen then wheel.active=chosen.category;wheel.notice=nil;wheel:Execute(chosen.category)end
   elseif widget:IsEnabled()then
    wheel:Execute(wheel.active)
   end
   -- FrontEnd must not synthesize another click-up after this owned release.
   return true
  end
  owner.OnTouchCancel=function(widget,id,...)
   if wheel.touches[id]then wheel.touches[id]=nil;widget.down=false;wheel:Close();return end
   if cancel then return cancel(widget,id,...)end
  end
 end
 self.button.OnTouchStart=function(button,id,x,y)
  local owner=nativeStart(button,id,x,y)
  if not owner then return end
  bindOwner(owner)
  local touch={x0=x,y0=y,x=x,y=y,elapsed=0,owner=owner,cancelled=not owner:IsEnabled()}
  if next(wheel.touches)then
   touch.cancelled=true
   for _,other in pairs(wheel.touches)do other.cancelled=true end
   wheel:Close()
  end
  wheel.touches[id]=touch
  return owner
 end
 self.button:SetOnClick(function()end)
end

-- Any other finger while the button is pressed cancels it, and that finger's
-- world touch is swallowed so it cannot move or act behind the open wheel.
function QuickSwapWheel:BindController(pc)
 if self.controller==pc then return end
 self.controller=pc
 local wheel=self
 local start,finish,move=pc.OnTouchStart,pc.OnTouchEnd,pc.OnTouchMove
 local swallowed={}
 pc.OnTouchStart=function(controller,id,x,y)
  if wheel.touches[id]then return start(controller,id,x,y)end
  if next(wheel.touches)then
   wheel:CancelAll();swallowed[id]=true;return
  end
  return start(controller,id,x,y)
 end
 pc.OnTouchMove=function(controller,id,...)
  if swallowed[id]then return end
  if move then return move(controller,id,...)end
 end
 pc.OnTouchEnd=function(controller,id,...)
  if swallowed[id]then swallowed[id]=nil;return end
  return finish(controller,id,...)
 end
end

function QuickSwapWheel:OnUpdate(dt)
 local owners=0
 local frontend=TheFrontEnd
 for _ in pairs(frontend and frontend.touchwidget or {})do owners=owners+1 end
 for _,touch in pairs(self.touches)do
  if owners>1 and not touch.held then touch.cancelled=true end
  if not touch.cancelled and not touch.held then
   touch.elapsed=touch.elapsed+dt
   if touch.elapsed>=QS.HOLD then self:Open(touch)end
  end
 end
 if self.noticeTime>0 then
  self.noticeTime=self.noticeTime-dt
  if self.noticeTime<=0 then self.notice=nil end
 end
 self.refreshTime=(self.refreshTime or 0)+dt
 if self.refreshTime>=.25 then self.refreshTime=0;self:Refresh()end
end

return QuickSwapWheel
