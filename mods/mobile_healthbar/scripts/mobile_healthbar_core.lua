-- Health Bar core: which creatures get a bar, and what it shows. No widgets
-- here, so tests run it unchanged.
local M={}

M.RANGE=20         -- world units from the player
M.LINGER=8         -- seconds a bar stays after the last hit or targeting
M.MAX=6            -- bars shown at once (nearest first)
M.SCAN=.25         -- seconds between rescans
M.NUMBER_MIN=.5    -- smallest health change shown as a number

local function has(e,tag)return e.HasTag and e:HasTag(tag)end

-- A creature that can fight and is not a boss (Epic Healthbar shows those)
-- or the player.
function M.Eligible(e,player)
 if not e or e==player then return false end
 if e.IsValid and not e:IsValid() then return false end
 local c=e.components
 if not c or not c.health or not c.combat then return false end
 if c.health.IsDead and c.health:IsDead() then return false end
 if has(e,'epic') or has(e,'player') or has(e,'INLIMBO') or has(e,'wall') then return false end
 return true
end

-- In the fight: it targets the player, the player targets it, or it was hit
-- or targeting within LINGER seconds (seen holds the last such time).
function M.Involved(e,player,now,seen)
 local tc=e.components.combat
 local pc=player.components and player.components.combat
 if tc.target==player or (pc and pc.target==e) then return true end
 local hit=e.mobile_healthbar_hit
 if hit and now-hit<=M.LINGER then return true end
 return seen~=nil and now-seen<=M.LINGER
end

function M.Values(e)
 local h=e.components.health
 local max=(h.GetMaxHealth and h:GetMaxHealth()) or h.maxhealth or 1
 local cur=h.currenthealth or 0
 if max<=0 then max=1 end
 return cur,max
end

function M.Fraction(cur,max)return math.max(0,math.min(1,cur/max))end

function M.Label(cur,max)return string.format('%d/%d',math.ceil(math.max(0,cur)-1e-6),math.ceil(max-1e-6))end

function M.Colour(frac)
 if frac>.6 then return .35,.8,.3 end
 if frac>.3 then return .9,.75,.2 end
 return .85,.2,.15
end

-- World height of the bar above the creature's feet.
function M.Height(e)
 if has(e,'largecreature') then return 5 end
 local r=e.Physics and e.Physics.GetRadius and e.Physics:GetRadius() or .5
 return 2.6+math.min(2,r)
end

-- Number text for a health change, or nil when too small to show.
function M.Number(amount)
 if math.abs(amount)<M.NUMBER_MIN then return nil end
 if math.abs(amount)<10 and math.abs(amount-math.floor(amount+.5))>.05 then
  return string.format('%+.1f',amount)
 end
 local n=math.floor(math.abs(amount)+.5)
 return (amount<0 and '-' or '+')..n
end

-- Pick the bars to show from candidates {e=entity,d=distance}. seen maps an
-- entity to the last time it was involved and is updated in place.
function M.Pick(cands,player,now,seen)
 local keep={}
 for _,c in ipairs(cands)do
  local e=c.e
  if c.d<=M.RANGE and M.Eligible(e,player) then
   local tc=e.components.combat
   local pc=player.components and player.components.combat
   if tc.target==player or (pc and pc.target==e) then seen[e]=now end
   if M.Involved(e,player,now,seen[e]) then keep[#keep+1]=c end
  end
 end
 table.sort(keep,function(a,b)return a.d<b.d end)
 local out={}
 for i=1,math.min(M.MAX,#keep)do out[i]=keep[i].e end
 for e,t in pairs(seen)do if now-t>M.LINGER then seen[e]=nil end end
 return out
end

return M
