-- Pocket Fixes for Don't Starve: Pocket Edition 1.19.22 (API6).
local G=GLOBAL
-- The API6 mod env only exposes a few Lua builtins (no pcall/setmetatable).
local pcall=G.pcall
local M=G.require('mobile_pocketfixes')

local function config(key,default)
 local value=GetModConfigData(key)
 if value==nil then return default end
 return value
end
local language=config('language','KO')
if language~='KO' and language~='EN' then language='KO' end
local spacing=config('chest_spacing','compact')
local beefalo=config('beefalo_twigs',true)~=false
local save_button=config('pause_save_button',true)~=false
local pause_autosave=config('pause_autosave',false)==true
local AUTO_COOLDOWN=30

AddComponentPostInit('builder',function(builder)
 M.InstallBuilderSpacing(builder,spacing)
end)

if beefalo then
 AddPrefabPostInit('beefalo',function(inst)
  M.InstallBeefaloDiet(inst.components.eater)
 end)
end

if save_button or pause_autosave then
 AddClassPostConstruct('screens/pausescreen',function(screen)
  if screen.mobile_pocketfixes then return end
  screen.mobile_pocketfixes=true
  local button
  -- Screen may be popped before a save callback; a killed widget must not throw.
  local function alive(w) return w~=nil and not w.mobile_pocketfixes_dead end
  local function label(key,day)
   if not alive(button) then return end
   local text=M.Text(language,key)
   if day then text=string.format(text,day) end
   local ok,err=pcall(button.SetText,button,text)
   if not ok then G.print('[POCKET_FIXES] LABEL_FAILED '..tostring(err)) end
  end
  local function onresult(ok,reason)
   if ok then
    local clock=G.GetClock and G.GetClock()
    label('saved',clock and clock.numcycles and clock.numcycles+1 or 0)
   else
    label(reason=='unavailable' and 'unavailable' or 'failed')
   end
   if alive(button) then button:Enable() end
  end
  local function save()
   if M.state.saving then return end
   if alive(button) then label('saving');button:Disable() end
   M.SaveNow(G,onresult)
  end
  if save_button and screen.proot and M.CanSave(G) then
   local ImageButton=G.require('widgets/imagebutton')
   local factor=G.IPHONE_VERSION and 1.5 or 1
   button=screen.proot:AddChild(ImageButton())
   -- Same call order as native Menu:AddItem.
   label('save')
   button.text:SetColour(0,0,0,1)
   button:SetOnClick(save)
   button:SetFont(G.BUTTONFONT)
   button:SetTextSize(40)
   button:SetScale(factor*.85)
   -- Native menu row sits at y=-65; keep this below it, inside the dialog.
   button:SetPosition(0,-65-72*factor,0)
   local kill=button.Kill
   button.Kill=function(self,...) self.mobile_pocketfixes_dead=true;return kill(self,...) end
   G.print('[POCKET_FIXES] SAVE_BUTTON text='..tostring(button.text and button.text.GetString and button.text:GetString()))
   screen.mobile_pocketfixes_save=button
   if screen.menu then
    -- Controller/keyboard focus: menu row <-> save button.
    for _,item in ipairs(screen.menu.items or {}) do
     if item.SetFocusChangeDir then item:SetFocusChangeDir(G.MOVE_DOWN,button) end
    end
    local first=screen.menu.items and screen.menu.items[1]
    if first then button:SetFocusChangeDir(G.MOVE_UP,first) end
   end
  end
  if pause_autosave then
   -- The simulation is paused, so run once from the screen's own update.
   local pending=true
   local update=screen.OnUpdate
   screen.OnUpdate=function(self,dt,...)
    local result=update and update(self,dt,...)
    if pending then
     pending=false
     if M.ShouldAutoSave(G,AUTO_COOLDOWN) then
      M.state.last_auto=G.GetTime and G.GetTime() or 0
      save()
     end
    end
    return result
   end
  end
 end)
end

G.print('[POCKET_FIXES] READY spacing='..tostring(spacing)..' beefalo_twigs='..tostring(beefalo)..' save_button='..tostring(save_button)..' pause_autosave='..tostring(pause_autosave))
