-- Map Travel core: map screen point -> world point, and the travel run with
-- its safety stops. No widgets here, so tests run it unchanged.
local M={}

M.HOLD=1           -- seconds without moving to count as a long press
M.CANCEL_SLOP=40   -- dragging this far after the hold fired cancels it and pans
M.HOLD_SLOP=14     -- pixels the finger may drift during the hold
M.HOLD_FRAMES=10   -- and at least this many frames (see the map widget hook)
M.LEG=30           -- pathfinder legs (native search range is 40)
M.ARRIVE=2.5
M.STEP=.25
M.STUCK_TIME=12   -- no progress along the route for this long ends the run
M.STALL=1         -- not moving for this long starts a side-step
M.MOVED=.6        -- distance that counts as moving
M.UNSTICK_TIME=1.2
M.LOOK=6          -- how far ahead to look for objects in the way
M.CLEAR=1         -- player radius plus a margin

-- Map projection. offset is the sum of MiniMap:Offset(d)*zoom since
-- ResetOffset (zoom-1 map units), zoom and rotation are the renderer's values, and
-- heading is the camera heading in degrees. cal.k: map units per pixel at the
-- screen centre; cal.s: world units per map unit at zoom 1; cal.turn: degrees
-- added to heading+rotation; cal.flip: -1 mirrors the map's vertical axis.
function M.ScreenToWorld(sx,sy,w,h,view,player,cal)
 local zoom=math.max(.01,view.zoom or 1)
 local mx=(sx-w/2)*cal.k-view.ox/zoom
 local my=((sy-h/2)*cal.k-view.oy/zoom)*(cal.flip or 1)
 local scale=cal.s*zoom
 local a=math.rad((view.heading or 0)+(view.rotation or 0)+(cal.turn or 0))
 local ca,sa=math.cos(a),math.sin(a)
 local lx,lz=mx*scale,my*scale
 return player.x+lx*ca-lz*sa,player.z+lx*sa+lz*ca
end

local function dist(ax,az,bx,bz)return math.sqrt((ax-bx)^2+(az-bz)^2)end
M.Dist=dist

-- Next waypoint at most LEG away along the straight line to the target.
function M.Leg(px,pz,tx,tz)
 local d=dist(px,pz,tx,tz)
 if d<=M.LEG then return tx,tz end
 local f=M.LEG/d
 return px+(tx-px)*f,pz+(tz-pz)*f
end

-- Route planning over the ground tiles. The native pathfinder only searches a
-- short range, so a lake or sea across the straight line stalls the walk. This
-- weighted A* runs on the tile grid (TILE world units per cell), a slice of
-- PLAN_BUDGET expansions per call so the game keeps drawing, and gives up after
-- PLAN_MAX. Then it hands back the way to the searched cell nearest the goal:
-- the run walks that far and searches again from there (up to REPLAN_MAX
-- times). Objects such as rocks are not tiles: see Avoid below.
M.TILE=4
M.PLAN_BUDGET=600
M.PLAN_MAX=80000
M.REPLAN_MAX=6
M.PLAN_WEIGHT=1.3
M.WAYPOINT=4       -- move on to the next waypoint this close to it

local SQ2=math.sqrt(2)
local DIRS={{1,0,1},{-1,0,1},{0,1,1},{0,-1,1},{1,1,SQ2},{1,-1,SQ2},{-1,1,SQ2},{-1,-1,SQ2}}

-- walkable(x,z) -> bool for a world point (sampled once per cell).
function M.NewPlanner(sx,sz,tx,tz,walkable)
 local T=M.TILE
 local function cell(v)return math.floor(v/T+.5)end
 local sc,sr,gc,gr=cell(sx),cell(sz),cell(tx),cell(tz)
 local function key(c,r)return c*131072+r end
 local cache={}
 local function ok(c,r)
  if (c==sc and r==sr) or (c==gc and r==gr) then return true end
  local k=key(c,r);local v=cache[k]
  if v==nil then v=walkable(c*T,r*T) and true or false;cache[k]=v end
  return v
 end
 local function h(c,r)
  local dx,dr=math.abs(c-gc),math.abs(r-gr)
  return (math.max(dx,dr)+(SQ2-1)*math.min(dx,dr))*M.PLAN_WEIGHT
 end
 -- Binary heap of {f,c,r}.
 local heap,n={},0
 local function push(f,c,r)
  n=n+1;heap[n]={f,c,r};local i=n
  while i>1 do
   local pi=math.floor(i/2)
   if heap[pi][1]<=heap[i][1] then break end
   heap[pi],heap[i]=heap[i],heap[pi];i=pi
  end
 end
 local function pop()
  local top=heap[1];heap[1]=heap[n];heap[n]=nil;n=n-1
  local i=1
  while true do
   local l,rr,s=i*2,i*2+1,i
   if l<=n and heap[l][1]<heap[s][1] then s=l end
   if rr<=n and heap[rr][1]<heap[s][1] then s=rr end
   if s==i then break end
   heap[s],heap[i]=heap[i],heap[s];i=s
  end
  return top
 end
 local g,parent,closed={},{},{}
 g[key(sc,sr)]=0;push(h(sc,sr),sc,sr)
 local bestk,besth=key(sc,sr),h(sc,sr)
 local pl={status='running',expanded=0}
 -- Line of sight over cells, for trimming the grid path to few waypoints.
 local function clear(ax,az,bx,bz)
  local d=dist(ax,az,bx,bz)
  local steps=math.max(1,math.ceil(d/(T/2)))
  for i=1,steps do
   local f=i/steps
   if not ok(cell(ax+(bx-ax)*f),cell(az+(bz-az)*f)) then return false end
  end
  return true
 end
 -- partial: the route ends at cell k itself (nil when that is the start).
 local function build(k,partial)
  local cells={}
  while k do cells[#cells+1]=k;k=parent[k]end
  local pts={}
  for i=#cells-1,1,-1 do
   local kk=cells[i];local c=math.floor((kk+65536)/131072);local r=kk-c*131072
   pts[#pts+1]={x=c*T,z=r*T}
  end
  if partial then
   if #pts==0 then return nil end
  elseif #pts==0 then pts[1]={x=tx,z=tz}else pts[#pts]={x=tx,z=tz}end
  -- String-pull: from each anchor jump to the farthest point still in sight
  -- and within a leg, so the walk takes straight lines where it can.
  local route,ax,az,i={},sx,sz,1
  while i<=#pts do
   local j=i
   while j<#pts and clear(ax,az,pts[j+1].x,pts[j+1].z) and dist(ax,az,pts[j+1].x,pts[j+1].z)<=M.LEG do j=j+1 end
   route[#route+1]=pts[j];ax,az=pts[j].x,pts[j].z;i=j+1
  end
  return route
 end
 function pl:Run(budget)
  if self.status~='running' then return self.status end
  local goal=key(gc,gr)
  for _=1,budget or M.PLAN_BUDGET do
   if n==0 then self.status='none';return self.status end
   local top=pop();local c,r=top[2],top[3];local k=key(c,r)
   if not closed[k] then
    closed[k]=true
    if k==goal then self.route=build(k);self.status='found';return self.status end
    local hk=h(c,r)
    if hk<besth then besth=hk;bestk=k end
    self.expanded=self.expanded+1
    if self.expanded>=M.PLAN_MAX then
     self.route=build(bestk,true);self.partial=true
     self.status='limit';return self.status
    end
    local gk=g[k]
    for _,d in ipairs(DIRS)do
     local nc,nr=c+d[1],r+d[2]
     -- Diagonals only where both sides are walkable: no cutting a shore corner.
     if ok(nc,nr) and (d[3]==1 or (ok(c+d[1],r) and ok(c,r+d[2]))) then
      local nk=key(nc,nr)
      local ng=gk+d[3]
      if not closed[nk] and (g[nk]==nil or ng<g[nk]) then
       g[nk]=ng;parent[nk]=k;push(ng+h(nc,nr),nc,nr)
      end
     end
    end
   end
  end
  return self.status
 end
 return pl
end

-- Objects in the way. Boulders, trees, ponds and structures are physics
-- obstacles the tile route and the native pathfinder both ignore, so a
-- straight walk presses into them. blockers: list of {x,z,r}. Returns a point
-- beside the first one that sits on the line from p to g within LOOK, or nil
-- when the way is clear. A blocker at the final target (fx,fz) is left alone.
function M.Avoid(px,pz,gx,gz,blockers,fx,fz)
 local L=dist(px,pz,gx,gz)
 if L<.1 or not blockers then return nil end
 fx,fz=fx or gx,fz or gz
 local ux,uz=(gx-px)/L,(gz-pz)/L
 local nx,nz=-uz,ux
 local best
 for _,b in ipairs(blockers)do
  local bx,bz=b.x-px,b.z-pz
  local t,s=bx*ux+bz*uz,bx*nx+bz*nz
  local reach=(b.r or 1)+M.CLEAR
  if t>0 and t<math.min(L,M.LOOK)+reach and math.abs(s)<reach and dist(b.x,b.z,fx,fz)>reach
   and dist(px,pz,b.x,b.z)>(b.r or 1)*.5 and (not best or t<best.t) then
   best={b=b,t=t,s=s,reach=reach}
  end
 end
 if not best then return nil end
 local function free(x,z)
  for _,o in ipairs(blockers)do
   if dist(x,z,o.x,o.z)<(o.r or 1)+M.CLEAR*.8 then return false end
  end
  return true
 end
 -- Pass on the side the line already leans to; the other side, then wider.
 local first=best.s>0 and -1 or 1
 for _,extra in ipairs({.5,2.5})do
  for _,side in ipairs({first,-first})do
   local off=best.reach+extra
   local ax,az=best.b.x+nx*side*off,best.b.z+nz*side*off
   if free(ax,az) then return ax,az end
  end
 end
 return nil
end

-- hooks: pos() -> x,z; go(x,z); stop(); dark() -> bool;
-- (Monsters nearby and low health do not stop it; a hit does.)
-- blockers(x,z,radius) -> {{x,z,r},...} (optional: objects to walk round);
-- steering() -> bool (joystick/other movement); now() -> t;
-- done(reason) called once when the run ends; log(text) optional;
-- replan(x,z) -> NewPlanner from there to the target (optional). planner:
-- optional NewPlanner; with one the run waits in r.planning until r:Plan()
-- finishes the search.
function M.NewRun(tx,tz,hooks,planner)
 local r={tx=tx,tz=tz,active=true}
 local function finish(reason)
  if not r.active then return end
  r.active=false;r.reason=reason;r.planning=false
  if reason~='arrived' then hooks.stop()end
  if hooks.done then hooks.done(reason)end
 end
 function r:Finish(reason)finish(reason)end
 -- Current waypoint (the target itself without a route).
 local function waypoint()
  if r.route then local w=r.route[r.wi];return w.x,w.z end
  return r.tx,r.tz
 end
 function r:SetRoute(route)
  self.route=route;self.wi=1;self.tail={}
  -- A partial route stops short: count the rest as a straight line.
  local last=route[#route]
  local acc=dist(last.x,last.z,self.tx,self.tz)
  for i=#route,1,-1 do
   self.tail[i]=acc
   if i>1 then acc=acc+dist(route[i-1].x,route[i-1].z,route[i].x,route[i].z)end
  end
 end
 function r:Remaining()
  local px,pz=hooks.pos()
  if self.route then local wx,wz=waypoint();return dist(px,pz,wx,wz)+self.tail[self.wi]end
  return dist(px,pz,self.tx,self.tz)
 end
 -- Where to walk right now: a side-step while unsticking, else the leg end,
  -- bent round any object in the way. Issued only when it changes (or forced).
 function r:Aim(force)
  local px,pz=hooks.pos()
  local t=hooks.now()
  local gx,gz=self.lx,self.lz
  local u=self.unstick
  local bent=false
  if u then
   if t<u.t and dist(px,pz,u.x,u.z)>1 then gx,gz=u.x,u.z else self.unstick=nil;u=nil end
  end
  if not u and hooks.blockers then
   local list=hooks.blockers(px,pz,M.LOOK+4)
   local ax,az=M.Avoid(px,pz,gx,gz,list,self.tx,self.tz)
   if ax then
    -- The way to the side point may itself be blocked: bend once more.
    local bx,bz=M.Avoid(px,pz,ax,az,list,self.tx,self.tz)
    gx,gz=bx or ax,bz or az;bent=true
   end
  end
  if force or not self.gx or dist(gx,gz,self.gx,self.gz)>1 then
   self.gx,self.gz=gx,gz
   if bent then self.bends=(self.bends or 0)+1 end
   hooks.go(gx,gz)
   self.issued=t
  end
 end
 function r:Go()
  local px,pz=hooks.pos()
  local wx,wz=waypoint()
  self.lx,self.lz=M.Leg(px,pz,wx,wz)
  self:Aim(true)
 end
 -- Not moving although walking: step aside, alternating sides and wider each
 -- time, then carry on (the next Aim walks round what was hit).
 function r:Unstick()
  local px,pz=hooks.pos()
  self.tries=(self.tries or 0)+1
  self.sidesteps=(self.sidesteps or 0)+1
  local side=self.tries%2==1 and 1 or -1
  local mag=2.5+math.floor((self.tries-1)/2)*1.5
  local gx,gz=self.lx or self.tx,self.lz or self.tz
  local d=math.max(dist(px,pz,gx,gz),1e-6)
  local ux,uz=(gx-px)/d,(gz-pz)/d
  self.unstick={x=px-uz*side*mag-ux,z=pz+ux*side*mag-uz,t=hooks.now()+M.UNSTICK_TIME}
  if hooks.log then hooks.log(string.format('side-step %d at %.1f,%.1f',self.tries,px,pz))end
  self:Aim(true)
 end
 local function begin()
  r.planning=false
  r.lastprogress=hooks.now();r.best=r:Remaining()
  r.mx,r.mz=hooks.pos();r.moved=hooks.now()
  r:Go()
 end
 -- Runs one slice of the search; returns true once the run is walking or over.
 function r:Plan(budget)
  if not self.planning then return true end
  local st=planner:Run(budget)
  if st=='running' then return false end
  if st=='none' then finish('noroute');return true end
  if hooks.log then hooks.log(string.format('plan %s after %d cells',st,planner.expanded))end
  self.route=nil;self.partial=false
  if planner.route then self:SetRoute(planner.route);self.partial=st=='limit' end
  begin()  -- a 'limit' with no progress at all walks straight legs
  return true
 end
 function r:Step()
  if not self.active then return end
  if self.planning then
   if hooks.steering()then finish('cancelled')end
   return
  end
  local px,pz=hooks.pos()
  local d=dist(px,pz,self.tx,self.tz)
  if d<=M.ARRIVE then return finish('arrived')end
  if hooks.steering()then return finish('cancelled')end
  if hooks.dark()then return finish('dark')end
  local advanced=false
  if self.route and self.wi<#self.route then
   local wx,wz=waypoint()
   if dist(px,pz,wx,wz)<=M.WAYPOINT then self.wi=self.wi+1;advanced=true end
  end
  -- End of a partial route: search on from here.
  if self.partial and self.wi==#self.route and hooks.replan and (self.replans or 0)<M.REPLAN_MAX then
   local wx,wz=waypoint()
   if dist(px,pz,wx,wz)<=M.WAYPOINT then
    self.replans=(self.replans or 0)+1
    planner=hooks.replan(px,pz)
    self.route=nil;self.partial=false;self.lx=nil;self.unstick=nil
    self.planning=true
    return
   end
  end
  local t=hooks.now()
  -- Progress is measured along the route, so a detour is not "stuck".
  local rem=self:Remaining()
  if rem<self.best-.5 then self.best=rem;self.lastprogress=t;self.tries=0
  elseif t-self.lastprogress>=M.STUCK_TIME then return finish('stuck')end
  if dist(px,pz,self.mx,self.mz)>=M.MOVED then self.mx,self.mz=px,pz;self.moved=t
  elseif t-self.moved>=M.STALL and not self.unstick then
   self.moved=t
   return self:Unstick()
  end
  -- New leg when the current one is nearly done, or re-issue periodically
  -- so a finished or dropped native walk keeps going.
  if advanced or not self.lx or dist(px,pz,self.lx,self.lz)<=4 or t-(self.issued or 0)>=3 then self:Go()
  else self:Aim(false)end
 end
 if planner then r.planning=true else begin()end
 return r
end

M.MESSAGES={
 arrived='도착했습니다',
 cancelled='이동을 멈췄습니다',
 attacked='공격받아 멈췄습니다',
 dark='어두워서 멈췄습니다',
 stuck='길이 막혀 멈췄습니다',
 blocked='갈 수 없는 곳입니다',
 noroute='이어진 길이 없어 갈 수 없습니다',
 island='다른 섬이라 걸어서 갈 수 없습니다',
 planning='경로 계산 중…',
}

return M
