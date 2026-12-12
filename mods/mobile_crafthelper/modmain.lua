-- Craft Helper Mobile (Pocket API6): craft 5 / max from the recipe popup and
-- pin up to six recipes to a top-left bar. Stock widgets and atlases only.
local G=GLOBAL
local Core=G.require('mobile_crafthelper_core')
local Widget=G.require('widgets/widget')
local Image=G.require('widgets/image')
local ImageButton=G.require('widgets/imagebutton')
local Text=G.require('widgets/text')
local function config(key,default)
 local value=GetModConfigData and GetModConfigData(key)
 if value==nil then return default end
 return value
end
local repeat_count=config('repeat_count',5)
local show_bar=config('favorites_bar',true)
local KEY='mobile_crafthelper_favorites_v1'
local favorites=Core.Favorites('')
local loaded=false
local bars={}
local function refreshbars()for bar in pairs(bars)do if bar.Rebuild then bar:Rebuild()end end end
local function save()
 if G.TheSim and G.TheSim.SetPersistentString then G.TheSim:SetPersistentString(KEY,favorites:Save(),false)end
 refreshbars()
end
local function load()
 if loaded then return end
 loaded=true
 if G.TheSim and G.TheSim.GetPersistentString then
  G.TheSim:GetPersistentString(KEY,function(ok,text)if ok then favorites:Load(text);refreshbars()end end)
 end
end
local function now()local t=G.rawget(G,'GetTime');return t and t() or 0 end
local function repeater(player)
 if not player then return end
 if not player.mobile_craft_repeater then player.mobile_craft_repeater=Core.NewRepeater(player,now)end
 return player.mobile_craft_repeater
end
local function getplayer()local get=G.rawget(G,'GetPlayer');return get and get()end
local function closecrafting(owner)
 local controls=owner and owner.HUD and owner.HUD.controls
 if controls and controls.crafttabs and controls.crafttabs.Close then controls.crafttabs:Close()end
end
local function smallbutton(parent,label)
 local b=parent:AddChild(ImageButton(G.UI_ATLAS,'button.tex','button_over.tex','button_disabled.tex'))
 b:SetScale(.55,.55,.55);b:SetFont(G.UIFONT);b:SetText(label);b:SetTextSize(50)
 return b
end
AddClassPostConstruct('widgets/recipepopup',function(popup)
 load()
 local contents=popup.contents or popup
 popup.mobile_craft_more=smallbutton(contents,tostring(repeat_count)..'개')
 popup.mobile_craft_more:SetPosition(518,-80,0)
 popup.mobile_craft_max=smallbutton(contents,'최대')
 popup.mobile_craft_max:SetPosition(518,-134,0)
 popup.mobile_craft_pin=smallbutton(contents,'고정')
 popup.mobile_craft_pin:SetPosition(122,-107,0)
 local function run(count)
  local recipe,owner=popup.recipe,popup.owner
  local r=repeater(owner)
  if r and r:Start(recipe,count)then closecrafting(owner)end
  if popup.Refresh then popup:Refresh()end
 end
 popup.mobile_craft_more:SetOnClick(function()run(repeat_count)end)
 popup.mobile_craft_max:SetOnClick(function()run(Core.MAX)end)
 popup.mobile_craft_pin:SetOnClick(function()
  local recipe=popup.recipe
  if recipe then favorites:Toggle(recipe.name);save()end
  if popup.Refresh then popup:Refresh()end
 end)
 local refresh=popup.Refresh
 popup.Refresh=function(self,...)
  local result=refresh(self,...)
  local recipe,owner=self.recipe,self.owner
  local builder=owner and owner.components and owner.components.builder
  local input=G.rawget(G,'TheInput')
  local controller=input and input.ControllerAttached and input:ControllerAttached()
  local knows=recipe and builder and builder:KnowsRecipe(recipe.name)
  local repeatable=knows and not recipe.placer and not controller
  for _,b in ipairs({self.mobile_craft_more,self.mobile_craft_max})do
   if repeatable then
    b:Show()
    if builder:CanBuild(recipe.name)then b:Enable()else b:Disable()end
   else b:Hide()end
  end
  if knows and not controller then
   self.mobile_craft_pin:Show();self.mobile_craft_pin:SetText(favorites:Has(recipe.name)and '해제' or '고정')
  else self.mobile_craft_pin:Hide()end
  return result
 end
end)
local SLOT=56
local function pinbar(controls)
 local owner=controls.owner
 local bar=controls.left_root:AddChild(Widget('MobileCraftPins'))
 controls.mobile_craft_pins=bar
 bar.buttons={}
 function bar:Rebuild()
  for _,b in ipairs(self.buttons)do b:Kill()end
  self.buttons={}
  local getrecipe=G.rawget(G,'GetRecipe')
  for _,name in ipairs(favorites.names)do
   local recipe=getrecipe and getrecipe(name)
   if recipe and recipe.atlas and recipe.image then
    local b=self:AddChild(ImageButton('images/hud.xml','craft_slot.tex','craft_slot.tex','craft_slot.tex'))
    -- Focus re-sets the texture; keep the slot size and avoid the 1.2x pop.
    local size,scale,texture=b.image.SetSize,b.image.SetScale,b.image.SetTexture
    b.image.SetScale=function(img)return scale(img,1,1,1)end
    b.image.SetTexture=function(img,...)local r=texture(img,...);size(img,SLOT,SLOT);return r end
    b.image:SetSize(SLOT,SLOT)
    b.icon=b:AddChild(Image(recipe.atlas,recipe.image));b.icon:SetSize(SLOT-12,SLOT-12);b.icon:SetClickable(false)
    b.recipe=recipe
    b:SetOnClick(function()
     local click=G.rawget(G,'DoRecipeClick')
     if click then click(owner,recipe)end
    end)
    Core.BindButton(b)
    b:SetPosition((#self.buttons)*(SLOT+6),0,0)
    self.buttons[#self.buttons+1]=b
   end
  end
  self:Refresh()
 end
 function bar:Refresh()
  local builder=owner and owner.components and owner.components.builder
  for _,b in ipairs(self.buttons)do
   local can=builder and (builder:CanBuild(b.recipe.name) or builder:IsBuildBuffered(b.recipe.name))
   b.icon:SetTint(can and 1 or .35,can and 1 or .35,can and 1 or .35,1)
  end
 end
 local elapsed=0
 bar.OnUpdate=function(self,dt)
  local tabs=controls.crafttabs
  local crafting=tabs and tabs.crafting
  if #self.buttons==0 or (crafting and crafting.open)then self:Hide();return end
  self:Show()
  elapsed=elapsed+(dt or 0)
  if elapsed>=.5 then elapsed=0;self:Refresh()end
  -- Top-left corner, right of the crafting tab column, under the screen edge.
  local w,h=G.TheSim:GetScreenSize()
  local p,s=controls.left_root:GetWorldPosition(),controls.left_root:GetScale()
  if s.x>0 and s.y>0 then self:SetPosition((90-p.x)/s.x+SLOT/2,(h-p.y)/s.y-SLOT/2-18,0)end
 end
 bar:StartUpdating()
 bars[bar]=true
 local kill=bar.Kill
 bar.Kill=function(self,...)bars[self]=nil;return kill(self,...)end
 bar:Rebuild()
end
AddClassPostConstruct('widgets/controls',function(controls)
 load()
 if controls.owner then repeater(controls.owner)end
 if show_bar and controls.left_root and not controls.mobile_craft_pins then pinbar(controls)end
end)
