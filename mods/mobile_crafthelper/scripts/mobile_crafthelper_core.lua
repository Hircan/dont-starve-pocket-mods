-- Craft Helper core: repeat crafting and pinned recipes. No widgets here, so it
-- runs unchanged in tests. Pocket API6: Builder:MakeRecipe only queues a BUILD
-- action; the item exists after Builder:DoBuild pushes "builditem".
local M={}

M.MAX=99
M.FAVORITES_MAX=6
M.STEP=.15
-- An issued build that never completes (interrupted) ends the run after this.
M.STALL=1.2

local function busy(player)
 if player.bufferedaction then return true end
 local loco=player.components and player.components.locomotor
 if loco and loco.bufferedaction then return true end
 local sg=player.sg
 return sg and sg.HasStateTag and (sg:HasStateTag('busy') or sg:HasStateTag('doing')) or false
end
local function moving(player)
 local sg=player.sg
 return sg and sg.HasStateTag and sg:HasStateTag('moving') or false
end

function M.NewRepeater(player,now)
 local r={player=player,remaining=0,made=0}
 local function time()return now and now() or 0 end
 function r:Active()return self.recipe~=nil end
 function r:Stop(reason)
  if self.task then self.task:Cancel();self.task=nil end
  self.recipe=nil;self.remaining=0;self.waiting=false;self.reason=reason
  if self.onchange then self.onchange(self)end
 end
 function r:Step()
  local recipe=self.recipe
  if not recipe then return end
  local p=self.player
  if not p:IsValid() then return self:Stop('removed')end
  if self.remaining<=0 then return self:Stop('done')end
  if self.waiting then
   -- The joystick moves the player: that cancels the queued build and the run.
   if moving(p)then return self:Stop('moved')end
   if busy(p)then self.idle=nil;return end
   self.idle=self.idle or time()
   if time()-self.idle>=M.STALL then return self:Stop('interrupted')end
   return
  end
  if busy(p)then return end
  local builder=p.components.builder
  if not builder or not builder:CanBuild(recipe.name)then return self:Stop('materials')end
  if builder:MakeRecipe(recipe)then self.waiting=true;self.idle=nil
  else self:Stop('refused')end
 end
 function r:OnBuilt(data)
  local recipe=self.recipe
  if not recipe or not data or not data.recipe or data.recipe.name~=recipe.name then return end
  self.remaining=self.remaining-1;self.made=self.made+1;self.waiting=false;self.idle=nil
  if self.onchange then self.onchange(self)end
 end
 -- Only inventory recipes repeat; structures go through placement instead.
 function r:Start(recipe,count)
  if not recipe or recipe.placer then return false end
  local builder=self.player.components.builder
  if not builder or not builder:KnowsRecipe(recipe.name) or not builder:CanBuild(recipe.name)then return false end
  self:Stop('restart')
  self.recipe=recipe;self.remaining=math.max(1,math.min(M.MAX,count or 1));self.made=0;self.reason=nil
  if not self.listening then
   self.listening=true
   self.player:ListenForEvent('builditem',function(_,data)self:OnBuilt(data)end)
  end
  self.task=self.player:DoPeriodicTask(M.STEP,function()self:Step()end)
  self:Step()
  if self.onchange then self.onchange(self)end
  return true
 end
 return r
end

-- Pinned recipe names, persisted as "axe,rope,torch".
function M.Favorites(list)
 local f={names={}}
 function f:Has(name)for _,n in ipairs(self.names)do if n==name then return true end end;return false end
 function f:Toggle(name)
  if type(name)~='string' or name=='' then return false end
  for i,n in ipairs(self.names)do if n==name then table.remove(self.names,i);return false end end
  if #self.names>=M.FAVORITES_MAX then table.remove(self.names,1)end
  self.names[#self.names+1]=name
  return true
 end
 function f:Load(text)
  self.names={}
  if type(text)~='string' then return end
  for name in text:gmatch('[%w_]+')do if not self:Has(name) and #self.names<M.FAVORITES_MAX then self.names[#self.names+1]=name end end
 end
 function f:Save()return table.concat(self.names,',')end
 f:Load(list)
 return f
end

-- HUD buttons own their touch release: Pocket can hand a synthesized ACCEPT to
-- another focused HUD child, so click on our own release (no drag).
function M.BindButton(button)
 local start=button.OnTouchStart
 local touches={}
 button.OnTouchStart=function(self,id,x,y)
  local owner=start and start(self,id,x,y) or self
  if owner~=self then return owner end
  touches[id]={x=x,y=y}
  return self
 end
 local move,finish,cancel=button.OnTouchMove,button.OnTouchEnd,button.OnTouchCancel
 button.OnTouchMove=function(self,id,x,y,...)
  local t=touches[id]
  if t then if (x-t.x)^2+(y-t.y)^2>144 then t.cancelled=true end;return end
  if move then return move(self,id,x,y,...)end
 end
 button.OnTouchEnd=function(self,id,...)
  local t=touches[id]
  if not t then if finish then return finish(self,id,...)end;return end
  touches[id]=nil
  self.down=false;if self.o_pos then self:SetPosition(self.o_pos)end
  if not t.cancelled and self.onclick then self.onclick()end
  return true
 end
 button.OnTouchCancel=function(self,id,...)
  if touches[id]then touches[id]=nil;self.down=false;return end
  if cancel then return cancel(self,id,...)end
 end
end

return M
