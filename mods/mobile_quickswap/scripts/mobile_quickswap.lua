-- Quick Swap logic: categories, candidate choice and native actions.
-- Every change goes through the stock inventory actions (EQUIP / EAT), the
-- same path a tap on an inventory tile uses, so animations and busy states
-- stay native.
local M={}

M.HOLD=.45

M.TEXT={
 KO={hands='손',body='몸',head='머리',back='가방',neck='목',food='음식',
  none='없음',busy='잠시 후',drop='떨어짐 방지',full='칸 부족',dead='불가'},
 EN={hands='Hands',body='Body',head='Head',back='Back',neck='Neck',food='Food',
  none='None',busy='Busy',drop='Would drop',full='No room',dead='Unavailable'},
}
function M.Text(language,key)
 local t=M.TEXT[language]or M.TEXT.KO
 return t[key]or M.TEXT.KO[key]or key
end

-- Edible but never something a one-tap button should feed you.
M.BLOCKED_FOOD={mandrake=true,cookedmandrake=true,mandrakesoup=true}

local DEFAULT_ICONS={
 hands={'images/hud.xml','equip_slot.tex'},
 body={'images/hud.xml','equip_slot_body.tex'},
 head={'images/hud.xml','equip_slot_head.tex'},
}
M.FOOD_ICON={'images/inventoryimages.xml','berries.tex'}

-- Equip slots exactly as the inventory bar shows them (stock HANDS/BODY/HEAD,
-- plus BACK/NECK when Extra Equip Slots registered them), then food.
function M.Categories(G,bar)
 local list,seen={},{}
 local function add(slot,atlas,image)
  if slot and not seen[slot]then
   seen[slot]=true
   local icon=DEFAULT_ICONS[slot]
   list[#list+1]={id=slot,kind='equip',atlas=atlas or icon and icon[1],image=image or icon and icon[2]}
  end
 end
 local info=bar and bar.equipslotinfo
 if info and #info>0 then
  for _,v in ipairs(info)do add(v.slot,v.atlas,v.image)end
 else
  local slots=G.EQUIPSLOTS or {}
  for _,key in ipairs({'HANDS','BODY','HEAD','BACK','NECK'})do add(slots[key])end
 end
 list[#list+1]={id='food',kind='food',atlas=M.FOOD_ICON[1],image=M.FOOD_ICON[2]}
 return list
end

-- Main inventory left to right, then the worn backpack.
function M.Items(player)
 local inv=player.components.inventory;local out={}
 if not inv then return out end
 for i=1,inv.maxslots or 0 do local item=inv.itemslots[i];if item then out[#out+1]=item end end
 local over=inv.overflow
 local container=over and over.components and over.components.container
 if container then
  for i=1,container.numslots or 0 do local item=container.slots[i];if item then out[#out+1]=item end end
 end
 return out
end

local function valid(item)return item and(not item.IsValid or item:IsValid())end

function M.EquipCandidates(player,slot)
 local inv=player.components.inventory
 local current=inv and inv:GetEquippedItem(slot)
 local out,prefabs={},{}
 for index,item in ipairs(M.Items(player))do
  local eq=item.components.equippable
  if eq and eq.equipslot==slot and item~=current and valid(item)
   and not(current and current.prefab==item.prefab)and not prefabs[item.prefab]then
   prefabs[item.prefab]=true
   out[#out+1]={item=item,index=index}
  end
 end
 return out,current
end

function M.FoodCandidates(player)
 local eater=player.components.eater;local out={}
 if not eater then return out end
 for index,item in ipairs(M.Items(player))do
  local edible=item.components.edible
  if edible and valid(item)and not M.BLOCKED_FOOD[item.prefab]and eater:CanEat(item)then
   local health=edible:GetHealth(player)or 0
   local sanity=edible:GetSanity(player)or 0
   local hunger=edible:GetHunger(player)or 0
   if health>=0 and sanity>=0 and health+sanity+hunger>0 then
    local perishable=item.components.perishable
    local fresh=perishable and perishable.GetPercent and perishable:GetPercent()or 2
    out[#out+1]={item=item,index=index,fresh=fresh}
   end
  end
 end
 -- Closest to spoiling first; slot order breaks ties.
 table.sort(out,function(a,b)if a.fresh~=b.fresh then return a.fresh<b.fresh end;return a.index<b.index end)
 return out
end

function M.NewState()return {used={},clock=0}end

-- By prefab: a second spear is the same choice as the first one.
local function key(item)return item.prefab or item.GUID or item end

-- Least recently swapped first, so three items rotate A->B->C->A.
function M.PickEquip(state,candidates)
 local best,bestUsed
 for _,c in ipairs(candidates)do
  local used=state.used[key(c.item)]or 0
  if not best or used<bestUsed or(used==bestUsed and c.index<best.index)then best,bestUsed=c,used end
 end
 return best and best.item
end

-- Reasons a swap would push something out of the inventory onto the ground.
function M.EquipBlock(player,item,current)
 if not current then return nil end
 local inv=player.components.inventory
 local invitem=current.components.inventoryitem
 if invitem and invitem.cangoincontainer==false and not inv.ignorescangoincontainer then return 'drop'end
 local stack=item.components.stackable
 local size=stack and(stack.StackSize and stack:StackSize()or stack.stacksize)or 1
 if size>1 and not item.components.equippable.equipstack and inv:IsFull()then return 'full'end
 return nil
end

function M.Target(state,player,category)
 if not category then return nil,'none'end
 if category.kind=='food'then
  local c=M.FoodCandidates(player)[1]
  if c then return c.item end
  return nil,'none'
 end
 local candidates,current=M.EquipCandidates(player,category.id)
 local item=M.PickEquip(state,candidates)
 if not item then return nil,'none'end
 local block=M.EquipBlock(player,item,current)
 if block then return nil,block,item end
 return item,nil,current
end

local function findAction(G,player,item,action)
 local picker=player.components.playeractionpicker
 local ok,actions=G.pcall(function()return picker and picker:GetInventoryActions(item)end)
 if ok then for _,a in ipairs(actions or {})do if a.action==action then return a end end end
 if G.BufferedAction then return G.BufferedAction(player,nil,action,item)end
end

function M.Perform(G,state,player,category)
 if not player or not player.components.inventory then return false,'dead'end
 local health=player.components.health
 if health and health.IsDead and health:IsDead()then return false,'dead'end
 if player.sg and player.sg:HasStateTag('busy')then return false,'busy'end
 local inv=player.components.inventory
 if inv:GetActiveItem()then return false,'busy'end
 local item,reason,current=M.Target(state,player,category)
 if not item then return false,reason end
 local actions=G.ACTIONS or {}
 local action=category.kind=='food'and actions.EAT or actions.EQUIP
 local act=action and findAction(G,player,item,action)
 local locomotor=player.components.locomotor
 if not act or not locomotor then return false,'busy'end
 locomotor:PushAction(act,true)
 if category.kind~='food'then
  state.clock=state.clock+1
  state.used[key(item)]=state.clock
  if current then state.used[key(current)]=state.clock end
 end
 return true,item
end

return M
