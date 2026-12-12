-- Geometric Place core: grid spacing, snapping and the marker lattice.
-- No game objects here, so tests run it unchanged.
local M={}

M.RANGE=3        -- marker cells each way round the placer (7x7)
M.REFRESH=.15    -- seconds between marker tests

-- Grid size for one placer. setting: 'auto' or a number (world units).
-- auto: what the game itself needs between neighbours, so every free dot
-- next to a placed one is still a valid spot.
--   deploy (plants, cones, traps...): deployable.min_spacing (0 -> 0.5)
--   build (structures): recipe.min_spacing+1.2, the builder's own clearance
function M.Spacing(setting,deploy_spacing,recipe_spacing)
 if type(setting)=='number' and setting>0 then return setting end
 local s
 if deploy_spacing~=nil then s=deploy_spacing
 elseif recipe_spacing~=nil then s=recipe_spacing+1.2
 else s=1 end
 if s<=0 then return .5 end
 -- Round up to half units so the grid stays tidy (4.4 -> 4.5).
 return math.ceil(s*2-1e-6)/2
end

function M.Snap(v,s)return math.floor(v/s+.5)*s end

function M.SnapPoint(x,z,s)return M.Snap(x,s),M.Snap(z,s)end

-- Lattice points round a snapped centre, nearest first is not needed:
-- the markers are drawn all at once.
function M.Points(cx,cz,s,range)
 range=range or M.RANGE
 local out={}
 for i=-range,range do
  for j=-range,range do out[#out+1]={x=cx+i*s,z=cz+j*s,centre=(i==0 and j==0)}end
 end
 return out
end

return M
