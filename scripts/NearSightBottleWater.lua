-- A small animated lagoon inside the bottle, kept separate from the fading glass.
---@class NearSightBottleWater
---@field world table
---@field node Node
---@field mesh CustomGeometry
---@field vertices {x:number,z:number,surface:boolean,highlight:boolean,floorY:number}[]
---@field time number
---@field timer number
---@field lastAlpha number?
local Water={}
Water.__index=Water
local Sea=require("NearSightSea")
Water.LEVEL=-.85+(4.5+.85)/3
-- Inside dimensions: flat heel, straight dairy bottle, tapered shoulder, short rolled neck.
Water.PROFILE={
    {-5.62,-.64,4.29,2.26},{-5.45,-.82,4.47,2.42},{-5.22,-.85,4.50,2.46},
    {1.60,-.85,4.50,2.46},{2.05,-.79,4.44,2.40},{2.51,-.57,4.22,2.20},
    {3.75,.53,3.12,1.18},{4.18,.85,2.80,.90},{4.48,.96,2.69,.79},
    {5.29,.96,2.69,.79},{5.38,.92,2.73,.83},{5.58,.92,2.73,.83}}
Water.WALL=.16
local sides=16

function Water.CrossSection(s,pad)
    local x,lo,hi,w=s[1],s[2],s[3],s[4]
    local ring={}
    for i=0,sides-1 do
        local angle=i*2*math.pi/sides
        ring[#ring+1]=Vector3(x,(hi+lo)/2+((hi-lo)/2+(pad or 0))*math.cos(angle),
            (w+(pad or 0))*math.sin(angle))
    end
    return ring
end

-- Half width of the polygon at normalized height (also its depth at normalized width).
local function chord(t)
    local angle=math.acos(math.min(1,math.abs(t)))
    local arc=2*math.pi/sides
    return math.cos(arc/2)/math.sin((math.floor(angle/arc)+.5)*arc)
        -math.abs(t)/math.tan((math.floor(angle/arc)+.5)*arc)
end

function Water.SectionAt(x)
    for i=2,#Water.PROFILE do
        local a,b=Water.PROFILE[i-1],Water.PROFILE[i]
        if x<=b[1] then
            local t=math.max(0,(x-a[1])/(b[1]-a[1]))
            return {x,a[2]+(b[2]-a[2])*t,a[3]+(b[3]-a[3])*t,a[4]+(b[4]-a[4])*t}
        end
    end
    return Water.PROFILE[#Water.PROFILE]
end
local function height(x,z,t)
    return Water.LEVEL+.025*math.sin(x*1.3+t*1.15)+.010*math.cos(z*2.2+t*.9)
end
function Water:FloatHeight(x) return height(x,0,self.time)+.18 end
---@param world table
---@return NearSightBottleWater
function Water.New(world)
    local self=setmetatable({world=world,time=0,timer=0,vertices={}},Water) --[[@as NearSightBottleWater]]
    self.node=world.bottleCarrier:CreateChild("WaterInsideBottle")
    self.mesh=self.node:CreateComponent("CustomGeometry") self.mesh:SetDynamic(true)
    self.mesh:BeginGeometry(0,TRIANGLE_LIST)
    local function vertex(x,z,surface,highlight,floorY)
        floorY=floorY or -.74
        self.vertices[#self.vertices+1]={x=x,z=z,surface=surface,highlight=highlight or false,floorY=floorY}
        self.mesh:DefineVertex(Vector3(x,surface and height(x,z,0) or floorY,z))
        self.mesh:DefineNormal(Vector3.UP) self.mesh:DefineColor(Color.WHITE)
    end
    local function tile(x1,x2,z1,z2,highlight)
        vertex(x1,z1,true,highlight) vertex(x1,z2,true,highlight) vertex(x2,z2,true,highlight)
        vertex(x1,z1,true,highlight) vertex(x2,z2,true,highlight) vertex(x2,z1,true,highlight)
    end
    local function column(x,z)
        local s=Water.SectionAt(x)
        local mid,r=(s[2]+s[3])/2,(s[3]-s[2])/2
        local width=s[4]*chord((Water.LEVEL-.05-mid)/r)-.035
        local pz=z*width
        return {x=x,z=pz,baseZ=pz,floor=mid-r*chord(pz/s[4])+.012}
    end
    local function top(p) vertex(p.x,p.z,true) end
    local function base(p) vertex(p.x,p.baseZ,false,false,p.floor) end
    local function side(a,b)
        base(a) top(a) top(b) base(a) top(b) base(b)
    end
    local startX=Water.PROFILE[1][1]+.045
    for i=2,#Water.PROFILE do
        local prev,nextSection=Water.PROFILE[i-1],Water.PROFILE[i]
        local wetLimit=Water.LEVEL-.08
        if prev[2]>=wetLimit then break end
        local endX=nextSection[1]
        if nextSection[2]>wetLimit then
            endX=prev[1]+(endX-prev[1])*(wetLimit-prev[2])/(nextSection[2]-prev[2])
        end
        local steps=math.ceil((endX-startX)/.5)
        for j=1,steps do
            local x1=startX+(endX-startX)*(j-1)/steps
            local x2=startX+(endX-startX)*j/steps
            for k=0,5 do
                local left,right=-1+k/3,-1+(k+1)/3
                local a,b,c,d=column(x1,left),column(x1,right),column(x2,right),column(x2,left)
                top(a) top(b) top(c) top(a) top(c) top(d)
                base(a) base(c) base(b) base(a) base(d) base(c)
                if j==1 and i==2 then side(b,a) end
                if j==steps and nextSection[2]>=wetLimit then side(d,c) end
                if k==0 then side(a,d) elseif k==5 then side(c,b) end
            end
        end
        startX=endX
    end
    for _,r in ipairs({{-3.5,-1.27,.65},{-1.2,-1.32,.75},{.7,1.26,.55},{-3.6,1.23,.5}}) do
        tile(r[1],r[1]+r[3],r[2],r[2]+.025,true)
        tile(r[1]+.18,r[1]+r[3]*.75,r[2]+.13,r[2]+.145,true)
    end
    self.mesh:Commit() self.mesh:SetMaterial(world.seaBackdrop.material) self.mesh.castShadows=false
    self:Update(0,true)
    return self
end
function Water:Update(dt,force)
    local w=self.world
    if w.seaBackdrop.motion then self.time=self.time+dt end
    self.timer=self.timer+dt
    local alpha=w.bottleAlpha or 1
    if not force and self.timer<1/30 and self.lastAlpha==alpha then return end
    self.timer=0 self.lastAlpha=alpha
    local boatX=-1.2+8*w.sailProgress
    local seaTime=self.time
    local buoyancy=w.storyEnding and 0 or (1-w.sailProgress)
    local swell=Sea.CoverSwell
    local heave=swell(0,0,seaTime)
    local lengthSlope=(swell(4,0,seaTime)-swell(-4,0,seaTime))/8
    local widthSlope=(swell(0,2,seaTime)-swell(0,-2,seaTime))/4
    w.bottleCarrier.position=Vector3(0,heave*buoyancy,0)
    w.bottleCarrier.rotation=Quaternion(-math.deg(widthSlope)*.55*buoyancy,0,math.deg(lengthSlope)*.78*buoyancy)
    if w.openSea and (self.seaFrame==nil or math.abs(self.seaFrame-seaTime)>=1/18 or force or w.storyEnding or w.sailProgress>0) then
        self.seaFrame=seaTime
        local fade=w.storyEnding and math.max(0,(w.storyEnding.progress-.82)/.18) or (1-w.sailProgress)
        Sea.UpdateOpenWater(w.openSea,w.camera,seaTime,fade)
    end
    for i,v in ipairs(self.vertices) do
        local x=v.x+(v.highlight and .07*math.sin(self.time*.55+v.z) or 0)
        local y=v.surface and height(x,v.z,self.time) or v.floorY
        if v.highlight then y=y+.012 end
        local position=Vector3(x,y,v.z)
        local t=math.max(0,math.min(1,w.camera:WorldToScreenPoint(self.node:LocalToWorld(position)).y))
        -- A slightly deeper teal separates the one-third water line from the sea.
        -- The shared screen-space gradient still dissolves seamlessly on departure.
        local shade=v.surface and (.006*math.sin(x*1.3+self.time*1.15)-.034)*alpha or -.070*alpha
        if v.highlight then shade=(.035+.010*math.sin(self.time*.9+v.x))*alpha end
        local c=Sea.ColorAt(t,shade)
        if not v.surface then
            local depth=math.max(0,math.min(1,(Water.LEVEL-y)/1.78))*alpha
            c.r=c.r-.20*depth c.g=c.g-.105*depth c.b=c.b-.045*depth
        end
        if not v.highlight then c.r=c.r-.022*alpha c.b=c.b+.006*alpha end
        if v.surface then
            -- The reflected hull sits in the near-side water and travels with the boat.
            local dx=(x-boatX)/2.45
            local dz=(v.z+1.0)/.67
            local weight=math.max(0,1-dx*dx-dz*dz)*alpha
            local contact=math.max(0,1-dx*dx-((v.z+.50)/.70)^2)*alpha
            local ripple=.78+.22*math.cos(9*v.z+.9*self.time+2*x)
            c.r=c.r+.33*weight*ripple-.062*contact
            c.g=c.g-.07*weight-.11*contact
            c.b=c.b-.16*weight*ripple-.09*contact
        end
        local p=self.mesh:GetVertex(0,i-1) p.position=position p.color=c:ToUInt()
    end
    self.mesh:Commit()
    if w.boat then
        w.boat.position=Vector3(boatX,self:FloatHeight(boatX),0)
        w.boat.rotation=Quaternion(0,0,.55*math.sin(self.time*.85)*(1-w.sailProgress))
    end
end
return Water
