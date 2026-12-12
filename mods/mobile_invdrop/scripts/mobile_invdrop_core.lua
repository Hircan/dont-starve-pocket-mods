-- Inventory Drop core: which drop buttons an item gets and where line-up
-- drops land. No widgets, so tests run it as is.
local M={}

M.LINE_MAX=40
M.LINE_COLUMNS=5
M.LINE_SPACING=.9

local function stacksize(item)
 local s=item.components and item.components.stackable
 return s and s.StackSize and s:StackSize() or 1
end
M.StackSize=stacksize

-- Buttons for an inventory item: {id,label}. "one" only for stacks.
function M.Buttons(item)
 if not item or not item.components or not item.components.inventoryitem then return {} end
 local n=stacksize(item)
 local out={}
 if n>1 then out[#out+1]={id='one',label='1개 버리기'} end
 out[#out+1]={id='all',label=n>1 and '전부 버리기' or '버리기'}
 if n>1 then out[#out+1]={id='line',label='줄지어 놓기'} end
 return out
end

-- Grid offsets {across,down}: rows of LINE_COLUMNS centred on the player,
-- starting one step below them on screen.
function M.LineOffsets(count)
 count=math.min(count,M.LINE_MAX)
 local out={}
 for i=0,count-1 do
  local col,row=i%M.LINE_COLUMNS,math.floor(i/M.LINE_COLUMNS)
  out[#out+1]={(col-(M.LINE_COLUMNS-1)/2)*M.LINE_SPACING,(row+1)*M.LINE_SPACING}
 end
 return out
end

-- Run one button. drop(item,wholestack,x,z) wraps Inventory:DropItem.
-- axes={rx,rz,dx,dz}: the camera's screen-right and screen-down vectors.
function M.Run(id,item,px,pz,drop,axes)
 axes=axes or {1,0,0,1}
 if not item or not item:IsValid() then return 0 end
 if id=='one' then return drop(item,false,px,pz) and 1 or 0 end
 if id=='all' then return drop(item,true,px,pz) and 1 or 0 end
 if id=='line' then
  local done=0
  for _,o in ipairs(M.LineOffsets(stacksize(item)))do
   if not item:IsValid() then break end
   -- The last unit is the item itself; dropping it empties the slot.
   if not drop(item,false,px+axes[1]*o[1]+axes[3]*o[2],pz+axes[2]*o[1]+axes[4]*o[2]) then break end
   done=done+1
  end
  return done
 end
 return 0
end

-- Axis-aligned hit test in screen space.
function M.Hit(x,y,cx,cy,w,h)
 return x>=cx-w/2 and x<=cx+w/2 and y>=cy-h/2 and y<=cy+h/2
end

return M
