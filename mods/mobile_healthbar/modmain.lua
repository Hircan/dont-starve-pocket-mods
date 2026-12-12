-- Health Bar Mobile (Pocket API6): a small health bar with numbers over
-- ordinary creatures in a fight with you (bosses are left to Epic Healthbar),
-- and floating damage / healing numbers. The numbers stay off while the
-- built-in Damage Indicators mod is on, so nothing shows twice. Only the
-- game's own images and fonts are used.
local G=GLOBAL
local Core=G.require('mobile_healthbar_core')
local Widget=G.require('widgets/widget')
local Image=G.require('widgets/image')
local Text=G.require('widgets/text')

local W,H=64,7   -- bar size in HUD pixels at scale 1

local function now()return G.GetTime()end
local function player()local get=G.rawget(G,'GetPlayer');return get and get()end

local function numbers_on()
 local index=G.rawget(G,'KnownModIndex')
 if index and index.IsModEnabled and index:IsModEnabled('damage_indicators') then return false end
 return true
end

-- Floating number: a world label that rises and shrinks, then goes away.
local function float_number(target,amount)
 local text=Core.Number(amount)
 if not text then return end
 local inst=G.CreateEntity()
 inst.persists=false
 inst.entity:AddTransform()
 inst.Transform:SetPosition(target.Transform:GetWorldPosition())
 local label=inst.entity:AddLabel()
 label:SetFont(G.NUMBERFONT)
 label:SetFontSize(48)
 if amount<0 then label:SetColour(.85,.15,.1)else label:SetColour(.2,.8,.2)end
 label:SetText(text)
 local y=Core.Height(target)-.5
 label:SetPos(0,y,0)
 label:Enable(true)
 local t,life=0,.9
 inst:DoPeriodicTask(G.FRAMES or 1/30,function()
  t=t+(G.FRAMES or 1/30)
  if t>=life or not inst:IsValid() then inst:Remove();return end
  local k=t/life
  label:SetPos(0,y+1.6*k,0)
  label:SetFontSize(48*(1-.4*k))
 end)
end

AddComponentPostInit('health',function(health,inst)
 inst:ListenForEvent('healthdelta',function(e,data)
  local h=e.components.health
  if not h or not data or not data.newpercent or not data.oldpercent then return end
  local max=(h.GetMaxHealth and h:GetMaxHealth()) or h.maxhealth or 0
  local amount=(data.newpercent-data.oldpercent)*max
  if amount<0 then e.mobile_healthbar_hit=now()end
  local p=player()
  if not p or not numbers_on() then return end
  local px,_,pz=p.Transform:GetWorldPosition()
  local x,_,z=e.Transform:GetWorldPosition()
  if (x-px)^2+(z-pz)^2>Core.RANGE^2 then return end
  float_number(e,amount)
 end)
end)

-- One bar: dark frame, coloured fill from the left, numbers above.
local function NewBar(root)
 local bar=root:AddChild(Widget('mobile_healthbar'))
 bar:SetScaleMode(G.SCALEMODE_PROPORTIONAL)
 bar:SetClickable(false)
 bar.body=bar:AddChild(Widget('body'))
 bar.frame=bar.body:AddChild(Image('images/global.xml','square.tex'))
 bar.frame:SetSize(W+4,H+4);bar.frame:SetTint(0,0,0,.65);bar.frame:SetClickable(false)
 bar.fill=bar.body:AddChild(Image('images/global.xml','square.tex'))
 bar.fill:SetClickable(false)
 bar.text=bar.body:AddChild(Text(G.NUMBERFONT,22))
 bar.text:SetPosition(0,H+6,0);bar.text:SetClickable(false)
 function bar:Show_(e)
  local cur,max=Core.Values(e)
  local f=Core.Fraction(cur,max)
  local r,g,b=Core.Colour(f)
  self.fill:SetTint(r,g,b,1)
  local w=math.max(.01,W*f)
  self.fill:SetSize(w,H)
  self.fill:SetPosition(-(W-w)/2,0,0)
  self.text:SetString(Core.Label(cur,max))
  local x,y,z=e.Transform:GetWorldPosition()
  local sx,sy=G.TheSim:GetScreenPos(x,y+Core.Height(e),z)
  local s=G.TheFrontEnd:GetHUDScale()
  self.body:SetScale(s,s,s)
  self:SetPosition(sx,sy,0)
  self:Show()
 end
 return bar
end

AddClassPostConstruct('screens/playerhud',function(hud)
 local parent=hud.under_root or hud
 local root=parent:AddChild(Widget('mobile_healthbars'))
 root:SetClickable(false)
 local bars,shown,seen,wait={}, {}, {}, 0
 local update=root.OnUpdate
 root.OnUpdate=function(self,dt)
  local p=player()
  if not p or not p:IsValid() then for _,b in ipairs(bars)do b:Hide()end return end
  wait=wait-(dt or 0)
  if wait<=0 then
   wait=Core.SCAN
   local x,y,z=p.Transform:GetWorldPosition()
   local cands={}
   for _,e in ipairs(G.TheSim:FindEntities(x,y,z,Core.RANGE))do
    if e~=p and e.components and e.components.health and e.components.combat then
     local ex,_,ez=e.Transform:GetWorldPosition()
     cands[#cands+1]={e=e,d=math.sqrt((ex-x)^2+(ez-z)^2)}
    end
   end
   shown=Core.Pick(cands,p,now(),seen)
  end
  for i,e in ipairs(shown)do
   if not bars[i] then bars[i]=NewBar(self)end
   if Core.Eligible(e,p) then bars[i]:Show_(e)else bars[i]:Hide()end
  end
  for i=#shown+1,#bars do bars[i]:Hide()end
  if update then return update(self,dt)end
 end
 root:StartUpdating()
end)
