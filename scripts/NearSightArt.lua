-- Approved sea-board art: broad plaster planes, terracotta folds, olive topiary.
-- Decoration only. World retains collision, movement, interaction and save ownership.
---@class NearSightArt
---@field materials table<string, Material>
---@field models table<string, Model>
---@field shoreMaterials Material[]
---@field travellerMaterial Material
---@field travellerScale number
---@field travellerOffset Vector3
---@field travellerRotation Quaternion
local Art = {}
Art.__index = Art
local COLORS = {
    mortar = {0.72,0.76,0.48}, limestone = {0.94,0.85,0.70},
    limestoneLight = {1.0,0.94,0.81}, limestoneShade = {0.87,0.79,0.65},
    plaster = {0.99,0.92,0.78}, clayLight = {0.90,0.46,0.29},
    claySun = {0.94,0.50,0.31}, clayShade = {0.81,0.39,0.24},
    timber = {0.59,0.37,0.19}, timberLight = {0.76,0.50,0.26},
    timberHoney = {0.82,0.59,0.33}, timberDark = {0.43,0.29,0.18},
    leafLight = {0.64,0.70,0.44}, leafMid = {0.55,0.63,0.36},
    leafShade = {0.44,0.53,0.32}, moss = {0.54,0.65,0.34},
    windowAmber = {1.0,0.67,0.20}, windowCore = {1.0,0.82,0.38},
    aquaDeep = {0.28,0.64,0.65},
    skin = {.88,.67,.46}, skinLight = {.98,.79,.56}, hair = {.28,.20,.13},
    wine = {.40,.19,.16}, bottleGreen = {.27,.39,.21}, flowerPink={.91,.64,.56},
    travellerCloth = {.765,.40,.169},
    boatKeel = {.70,.34,.21}, boatTerra = {.84,.42,.28}, boatRail = {.87,.45,.30},
    boatDeckIvory = {.98,.89,.73}, boatFlax = {.99,.93,.80}, boatMast = {.71,.36,.23},
}
local function Group(parent, name, position)
    local node = parent:CreateChild(name)
    node.position = position
    return node
end
---@param materials table<string, Material>
---@param models table<string, Model>
---@return NearSightArt
function Art.New(materials, models)
    local self = setmetatable({}, Art)
    self.materials, self.models = materials, models
    models.facet = IcosahedronGeometry(.5,1):ToModel()
    models.octagon = CylinderGeometry(.5,.5,1,8):ToModel()
    models.coat = CylinderGeometry(.35,.48,1,8):ToModel()
    models.traveller = cache:GetResource("Model", "model/11f9f98765df417bb5f23e971c782184/Meshes/TravellerAnimated.mdl")
    self.travellerMaterial = cache:GetResource("Material", "Materials/NearSightTraveller.xml")
    -- Fit the delivered mesh to the existing foot-origin character root. Gameplay keeps its scale and position.
    local bounds = models.traveller.boundingBox
    self.travellerScale = 1.62 / bounds.size.y
    -- The generated character faces +Z; World.MovePlayer uses -Z as forward.
    self.travellerRotation = Quaternion(0, 180, 0)
    self.travellerOffset = self.travellerRotation * (Vector3(-bounds.center.x, -bounds.min.y, -bounds.center.z) * self.travellerScale)
    local technique = cache:GetResource("Technique", "Techniques/PBR/PBRNoTexture.xml")
    for name, c in pairs(COLORS) do
        local mat = Material:new()
        mat:SetTechnique(0, technique)
        mat:SetShaderParameter("MatDiffColor", Variant(Color(c[1],c[2],c[3],1)))
        mat:SetShaderParameter("Roughness", Variant(0.92))
        mat:SetShaderParameter("Metallic", Variant(0.0))
        materials[name] = mat
    end
    self.shoreMaterials = {}
    local shadow = Material:new()
    shadow:SetTechnique(0,cache:GetResource("Technique","Techniques/PBR/PBRNoTextureAlpha.xml"))
    shadow.vertexShaderDefines = "VERTEXCOLOR"
    shadow.pixelShaderDefines = "VERTEXCOLOR NOFOG"
    shadow:SetShaderParameter("MatDiffColor",Variant(Color(1,1,1,1)))
    shadow:SetShaderParameter("Roughness",Variant(1.0))
    shadow.cullMode = CULL_NONE
    self.shoreMaterials[1] = shadow
    models.boatHull = ConvexGeometry({
        Vector3(-0.95,0.13,-0.38),Vector3(0.80,0.13,-0.38),Vector3(1.20,0.13,0),
        Vector3(0.80,0.13,0.38),Vector3(-0.95,0.13,0.38),
        Vector3(-0.65,-0.23,-0.17),Vector3(0.55,-0.23,0),Vector3(-0.65,-0.23,0.17),
    }):ToModel()
    return self
end
---@param parent Node
---@param name string
---@param position Vector3
---@param size Vector3
---@param material string|Material
---@param kind? string
---@return Node
function Art:Mesh(parent, name, position, size, material, kind)
    local node = Group(parent,name,position)
    node.scale = size
    local sm = node:CreateComponent("StaticModel")
    sm.model = self.models[kind or "box"]
    sm.material = type(material) == "string" and self.materials[material] or material
    sm.castShadows = true
    return node
end
---@param parent Node
---@param name string
---@param a Vector3
---@param b Vector3
---@param width number
---@param material string|Material
function Art:Beam(parent, name, a, b, width, material)
    local delta = b-a
    local node = self:Mesh(parent,name,(a+b)*0.5,Vector3(width,delta:Length(),width),material,"cylinder")
    node.rotation = Quaternion(Vector3.UP,delta:Normalized())
    return node
end
-- Contact color lives below the walk surface; it never changes collision or bridge gaps.
function Art:ShoreShadow(parent,x1,x2,z1,z2)
    local sx,sz=x2-x1,z2-z1
    if sx < 2 or sz < 1.5 then return end
    local mesh=parent:CreateChild("SoftWaterContact"):CreateComponent("CustomGeometry")
    mesh:BeginGeometry(0,TRIANGLE_LIST)
    local function vertex(p,alpha)
        mesh:DefineVertex(Vector3(p[1],-0.69,p[2]))
        mesh:DefineNormal(Vector3.UP)
        mesh:DefineColor(Color(0.14,0.44,0.44,alpha))
    end
    local inner={{x1,z1},{x2,z1},{x2,z2},{x1,z2}}
    local outer={{x1-0.5,z1-0.5},{x2+0.5,z1-0.5},{x2+0.5,z2+0.5},{x1-0.5,z2+0.5}}
    for i=1,4 do
        local j=i%4+1
        vertex(inner[i],0.22) vertex(outer[i],0) vertex(outer[j],0)
        vertex(inner[i],0.22) vertex(outer[j],0) vertex(inner[j],0.22)
    end
    mesh:Commit()
    mesh:SetMaterial(assert(self.shoreMaterials[1]))
    mesh.castShadows=false
end
function Art:Ground(parent,x1,x2,z1,z2,surface)
    local sx,sz=x2-x1,z2-z1
    local center=Vector3((x1+x2)*0.5,-0.018,(z1+z2)*0.5)
    if surface == "wood" then
        self:WoodPlanks(parent,center+Vector3(0,0.063,0),Vector3(sx,0.05,sz))
    else
        local top=surface == "grass" and "leafLight" or "cream"
        self:Mesh(parent,"QuietTerraceTop",center,Vector3(sx,0.05,sz),top)
        self:Mesh(parent,"LimestoneEdge",center-Vector3(0,0.065,0),Vector3(sx+0.025,0.08,sz+0.025),"limestoneLight")
    end
    self:ShoreShadow(parent,x1,x2,z1,z2)
end
function Art:Sea(parent) end -- NearSightSea owns the ocean.
function Art:WoodPlanks(parent,position,size)
    local count=math.max(2,math.ceil(size.z/0.42))
    for i=1,count do
        self:Mesh(parent,"BroadDockPlank",position+Vector3(0,0,-size.z/2+(i-0.5)*size.z/count),
            Vector3(size.x,size.y,size.z/count-0.012),i%3==0 and "timberHoney" or "timberLight")
    end
end
function Art:StoneWall(parent,position,size)
    self:Mesh(parent,"UnbrokenPlasterFace",position+Vector3(0,0,-size.z*0.5-0.008),
        Vector3(size.x,size.y,0.025),"plaster")
    self:Mesh(parent,"SimpleWallCornice",position+Vector3(0,size.y*0.5+0.035,0),
        Vector3(size.x+0.10,0.10,size.z+0.10),"limestoneLight")
end
-- v0.13 reference silhouettes: stacked voxels, never sloped tile strips.
function Art:Roof(parent,position,width,depth,rise)
    local roof=Group(parent,"SteppedTerracottaRoof",position)
    for row=0,3 do
        self:Mesh(roof,"RoofTier",Vector3(row*.045,(row+0.5)*rise/4,row%2==0 and -.04 or .05),
            Vector3(width-row*0.22,rise/4,depth-row*depth*0.21),row==0 and "clayShade" or "clayLight")
    end
    return roof
end
function Art:Window(parent,position,width,height)
    local n=Group(parent,"FourPaneWindow",position)
    self:Mesh(n,"InsetFrame",Vector3.ZERO,Vector3(width+0.16,height+0.16,0.16),"timberDark")
    self:Mesh(n,"AmberGlass",Vector3(0,0,-0.09),Vector3(width,height,0.04),"windowAmber")
    self:Mesh(n,"VerticalMullion",Vector3(0,0,-0.13),Vector3(0.075,height,0.04),"timber")
    self:Mesh(n,"HorizontalMullion",Vector3(0,0,-0.13),Vector3(width,0.075,0.04),"timber")
end
local OLIVE_CROWNS={
    {-.18,1.87,.02,1.62,1.46,1.51,"leafMid",-12},
    {-.66,1.89,.10,.95,.95,1.05,"leafShade",14},
    {.49,2.17,-.12,1.12,1.10,1.10,"leafMid",25},
    {-.20,2.56,.11,1.15,.91,1.12,"leafLight",-18},
    {.15,2.07,.49,.95,.90,.74,"leafMid",10},
}
function Art:OliveTree(parent,position,scale,yaw)
    if not self.models.oliveCrown then
        self.models.oliveTrunk=CylinderGeometry(.39,.5,1,7):ToModel()
        -- Broad cut planes rather than a stack of cubes or a cloud of tiny leaves.
        self.models.oliveCrown=ConvexGeometry({
            Vector3(-.28,-.5,-.25),Vector3(.26,-.48,-.34),Vector3(.43,-.35,.19),Vector3(-.27,-.42,.34),
            Vector3(-.49,-.05,-.15),Vector3(-.34,.08,-.43),Vector3(.22,.04,-.46),
            Vector3(.49,.02,-.12),Vector3(.42,.08,.31),Vector3(.02,.04,.47),Vector3(-.43,.03,.30),
            Vector3(-.31,.32,-.19),Vector3(.12,.47,-.23),Vector3(.32,.32,.15),Vector3(-.12,.39,.29),
        }):ToModel()
    end
    local tree=Group(parent,"OliveTree",position)
    tree:SetScale(scale)
    tree.rotation=Quaternion(0,yaw,0)
    self:Mesh(tree,"RootedTrunk",Vector3(0,.70,0),Vector3(.35,1.4,.35),"timber","oliveTrunk")
    local branch=self:Mesh(tree,"Fork",Vector3(.15,1.28,0),Vector3(.18,.67,.18),"timberLight","oliveTrunk")
    branch.rotation=Quaternion(0,0,-28)
    for i,c in ipairs(OLIVE_CROWNS) do
        local n=self:Mesh(tree,"OliveCrown"..i,Vector3(c[1],c[2],c[3]),Vector3(c[4],c[5],c[6]),c[7],"oliveCrown")
        n.rotation=Quaternion(0,c[8],0)
    end
    return tree
end

-- A folded leaf grows from y=0. Its midrib and bent tip catch different light.
function Art:GrassBlade(parent,position,width,height,depth,yaw,material)
    if not self.models.grassBlade then
        self.models.grassBlade=ConvexGeometry({
            Vector3(-.32,0,-.20),Vector3(.30,0,-.20),Vector3(0,0,.44),
            Vector3(-.49,.37,-.20),Vector3(.51,.35,-.20),Vector3(.05,.39,.46),
            Vector3(-.26,.69,-.18),Vector3(.47,.67,-.20),
            Vector3(.40,1,-.46),
        }):ToModel()
    end
    local leaf=self:Mesh(parent,"GrassBlade",position,Vector3(width,height,depth),material,"grassBlade")
    leaf.rotation=Quaternion(0,yaw,0)
    return leaf
end

function Art:GrassTuft(parent,position,scale,seed)
    local tuft=Group(parent,"GrassTuft",position)
    tuft:SetScale(scale)
    local turn=seed*47
    self:GrassBlade(tuft,Vector3.ZERO,.28,.40+(seed%3)*.065,.17,turn,"leafMid")
    self:GrassBlade(tuft,Vector3(-.12,0,.045),.19,.32,.15,turn+149,"leafShade")
    self:GrassBlade(tuft,Vector3(.10,0,-.055),.20,.34+(seed%2)*.08,.14,turn-104,"leafLight")
end

-- Small planted pockets on paving. Both the turf and the blades start at the ground.
function Art:GrassPatch(parent,position,width,depth,seed)
    if not self.models.grassPatch then
        local points={}
        for _,v in ipairs({{-.50,-.18},{-.34,-.48},{.11,-.50},{.43,-.31},
            {.50,.07},{.27,.44},{-.09,.50},{-.44,.26}}) do
            points[#points+1]=Vector3(v[1],0,v[2])
            points[#points+1]=Vector3(v[1]*.97,1,v[2]*.97)
        end
        self.models.grassPatch=ConvexGeometry(points):ToModel()
    end
    local bed=Group(parent,"GrassPatch",position)
    self:Mesh(bed,"Turf",Vector3.ZERO,Vector3(width,.018,depth),"leafLight","grassPatch")
    local scale=math.min(1,math.min(width,depth)*.72)
    self:GrassTuft(bed,Vector3(-width*.26,.018,depth*.09),scale,seed)
    self:GrassTuft(bed,Vector3(width*.20,.018,-depth*.19),scale*.81,seed+3)
    self:GrassTuft(bed,Vector3(width*.12,.018,depth*.26),scale*.68,seed+5)
end

-- Broad interlocking shoulders below the walking surface; authored offsets, no noise texture.
function Art:TerrainEdge(parent,r,surface)
    local sx,sz=r.x2-r.x1,r.z2-r.z1
    if sx<1.5 or sz<1.5 then return end
    local y=r.y
    self:Mesh(parent,"OffsetFrontShoulder",Vector3(r.x1+sx*.28,y-.43,r.z1-.10),
        Vector3(math.min(2.1,sx*.48),.36,.36),surface)
    self:Mesh(parent,"InsetStoneFoot",Vector3(r.x1+sx*.62,-.87,r.z1+.03),
        Vector3(math.min(2.7,sx*.58),.42,.34),"limestoneShade")
    self:Mesh(parent,"OffsetSideShoulder",Vector3(r.x1-.10,y-.56,r.z1+sz*.68),
        Vector3(.34,.52,math.min(1.9,sz*.4)),"limestoneLight")
end
function Art:Person(parent,name,position,coat,traveller)
    local p=Group(parent,name,position)
    if traveller then
        local visual=Group(p,"TravellerModel",self.travellerOffset)
        visual:SetScale(self.travellerScale)
        visual.rotation=self.travellerRotation
        local model=visual:CreateComponent("AnimatedModel")
        model.model=self.models.traveller
        model.material=self.travellerMaterial
        model.castShadows=true
        return p
    end
    local elder=name=="PatronB"
    for _,s in ipairs({-1,1}) do
        self:Mesh(p,"Trouser",Vector3(s*.15,.35,0),Vector3(.24,.48,.25),"timberDark","octagon")
        self:Mesh(p,"Boot",Vector3(s*.15,.12,-.08),Vector3(.28,.25,.42),"timberDark","facet")
    end
    self:Mesh(p,"TailoredCoat",Vector3(0,.80,0),Vector3(.76,.70,.58),coat or "teal","coat")
    self:Mesh(p,"Shoulders",Vector3(0,1.05,0),Vector3(.66,.30,.42),coat or "teal","facet")
    self:Mesh(p,"Neck",Vector3(0,1.18,0),Vector3(.19,.23,.19),"skin","octagon")
    -- Same broad head / compact body language as the traveller, at adult height.
    self:Mesh(p,"Face",Vector3(0,1.48,-.035),Vector3(.82,.86,.74),elder and "skin" or "skinLight","facet")
    self:Mesh(p,"HairCap",Vector3(0,1.78,.015),Vector3(.90,.47,.78),elder and "limestoneShade" or "hair","facet")
    self:Mesh(p,"HairBack",Vector3(0,1.50,.23),Vector3(.76,.59,.26),elder and "limestoneShade" or "hair","facet")
    self:Mesh(p,"Nose",Vector3(0,1.44,-.40),Vector3(.13,.14,.12),"skin","facet")
    for _,s in ipairs({-1,1}) do
        self:Mesh(p,"Ear",Vector3(s*.39,1.47,0),Vector3(.15,.21,.17),"skin","facet")
        self:Mesh(p,"Eye",Vector3(s*.17,1.54,-.369),Vector3(.047,.066,.025),"hair","facet")
        local arm=Group(p,s==1 and "RightArm" or "LeftArm",Vector3(s*.30,1.03,0))
        arm.rotation=Quaternion(0,0,s*8)
        self:Mesh(arm,"Sleeve",Vector3(0,-.18,0),Vector3(.23,.42,.23),coat or "teal","coat")
        self:Mesh(arm,"Hand",Vector3(0,-.43,-.035),Vector3(.18,.23,.18),"skinLight","facet")
    end
    self:Mesh(p,"Neckerchief",Vector3(0,1.075,-.22),Vector3(.20,.20,.06),elder and "paper" or "clayLight","facet")
    for _,y in ipairs({.75,.93}) do self:Mesh(p,"CoatButton",Vector3(0,y,-.26),Vector3(.045,.045,.025),"timberHoney","facet") end
    return p
end

function Art:Bottle(parent,position,material,scale)
    local n=Group(parent,"WineBottle",position) n:SetScale(scale or 1)
    self:Mesh(n,"BottleBody",Vector3(0,.17,0),Vector3(.20,.34,.20),material or "bottleGreen","octagon")
    self:Mesh(n,"BottleShoulder",Vector3(0,.35,0),Vector3(.19,.12,.19),material or "bottleGreen","facet")
    self:Mesh(n,"BottleNeck",Vector3(0,.43,0),Vector3(.075,.16,.075),material or "bottleGreen","octagon")
    self:Mesh(n,"BottleCork",Vector3(0,.52,0),Vector3(.08,.035,.08),"timberHoney","octagon")
    self:Mesh(n,"CreamLabel",Vector3(0,.18,-.102),Vector3(.12,.14,.012),"paper")
    return n
end
function Art:Mug(parent,position)
    local n=Group(parent,"AleMug",position)
    self:Mesh(n,"Cup",Vector3(0,.115,0),Vector3(.20,.23,.20),"limestoneLight","octagon")
    self:Mesh(n,"Drink",Vector3(0,.235,0),Vector3(.15,.012,.15),"timberHoney","octagon")
    self:Mesh(n,"Handle",Vector3(.13,.13,0),Vector3(.07,.12,.065),"limestoneLight","facet")
    return n
end
function Art:SteppedSail(parent,position,height,width)
    local n=Group(parent,"SteppedSail",position)
    self:Mesh(n,"SquareMast",Vector3(0,height/2,0),Vector3(0.16,height,0.16),"timber")
    for i=0,5 do
        local w=width*(6-i)/6
        self:Mesh(n,"SailRow",Vector3(w/2+0.10,0.42+(i+0.5)*(height-0.5)/6,0),
            Vector3(w,(height-0.5)/6,0.10),"paper")
    end
    return n
end
function Art:Boat(parent,position)
    local n=Group(parent,"VoxelSailBoat",position)
    self:Mesh(n,"HullKeel",Vector3(0,-0.12,0),Vector3(2.25,0.44,0.9),"clayShade")
    self:Mesh(n,"HullShoulder",Vector3(0,0.06,0),Vector3(2.8,0.35,1.16),"clayLight")
    self:Mesh(n,"DeckWell",Vector3(0,0.26,0),Vector3(2.42,0.05,0.78),"timberHoney")
    for _,s in ipairs({-1,1}) do self:Mesh(n,"Gunwale",Vector3(0,0.39,s*0.52),Vector3(2.8,0.26,0.18),"clayLight") end
    self:Mesh(n,"Stern",Vector3(-1.3,0.39,0),Vector3(0.2,0.26,1.16),"clayLight")
    for i=0,2 do self:Mesh(n,"SteppedProw",Vector3(1.18+i*0.17,0.30+i*0.14,0),Vector3(0.36,0.28,1.16-i*0.30),"clayLight") end
    self:SteppedSail(n,Vector3(-0.20,0.28,0),2.15,1.25)
    return n
end
-- The reference boat is assembled from long squared timbers. X runs from
-- the raised transom to the upturned stem; widths are measured from centre.
-- Each horizontal course has one continuous face between changes in breadth.
local heelFootprint={{-4.36,1.35},{-3.52,1.52},{2.14,1.43},{2.96,1.21},{3.65,.85},{4.18,.49}}
local floorFootprint={{-4.64,1.62},{-3.50,1.79},{2.55,1.67},{3.28,1.49},{3.99,1.17},{4.44,.83}}
local sideFootprint={{-4.84,1.97},{-3.30,2.00},{2.55,1.91},{3.32,1.82}}
local bowBlocks={
    -- Forward end, half width, underside, foredeck height, gunwale height.
    {4.46,1.46,.18,.75,1.15},{4.90,1.12,.30,.83,1.25},
    {5.30,.81,.46,.93,1.35},{5.69,.48,.66,1.05,1.47}
}

local function hullCourse(art,root,name,stations,finish,bottom,top,material)
    if not art.models[name] then
        local edge={}
        for i,s in ipairs(stations) do
            if i>1 then edge[#edge+1]=Vector2(s[1],stations[i-1][2]) end
            edge[#edge+1]=Vector2(s[1],s[2])
        end
        edge[#edge+1]=Vector2(finish,stations[#stations][2])
        local outline={}
        for _,v in ipairs(edge) do outline[#outline+1]=v end
        for i=#edge,1,-1 do outline[#outline+1]=Vector2(edge[i].x,-edge[i].y) end
        art.models[name]=ExtrudeGeometry(outline,top-bottom):ToModel()
    end
    local piece=art:Mesh(root,name,Vector3(0,bottom,0),Vector3.ONE,material,name)
    piece.rotation=Quaternion(-90,0,0)
end

function Art:KeepsakeHull(parent,walkable)
    local root=Group(parent,"TimberHull",Vector3.ZERO)
    if not walkable then
        -- The miniature floats from a point above the water; keep the deck at
        -- the traveller's feet and immerse the bottom timber below the waves.
        local vertical=.39
        root.scale=Vector3(.31,vertical,.31)
        root.position=Vector3(0,.285-.75*vertical,0)
    end
    local function block(name,x1,x2,y1,y2,z1,z2,material)
        return self:Mesh(root,name,Vector3((x1+x2)/2,(y1+y2)/2,(z1+z2)/2),
            Vector3(x2-x1,y2-y1,z2-z1),material)
    end
    local function rails(x1,x2,inner,outer,y1,y2)
        block("PortGunwale",x1,x2,y1,y2,inner,outer,"boatRail")
        block("StarboardGunwale",x1,x2,y1,y2,-outer,-inner,"boatRail")
    end
    hullCourse(self,root,"KeepsakeKeel",heelFootprint,4.43,-.61,-.19,"boatKeel")
    hullCourse(self,root,"KeepsakeFloorTimber",floorFootprint,4.46,-.19,.18,"boatTerra")
    hullCourse(self,root,"KeepsakeSideTimber",sideFootprint,4,.18,.62,"boatTerra")

    -- The square stern wraps the landing on three sides. L1 supplies the
    -- visible deck and steps with its walk surfaces; the miniature supplies its own.
    block("SternTransom",-4.84,-4.50,.62,1.55,-.75,1.97,"boatRail")
    block("SternTransom",-4.84,-4.50,.62,1.20,-1.97,-.75,"boatRail")
    block("PortGunwale",-4.50,-2.75,.62,1.55,1.60,1.97,"boatRail")
    block("StarboardGunwale",-4.50,-2.75,.62,1.20,-1.97,-1.60,"boatRail")
    rails(-2.75,-2.42,1.60,2.00,.62,1.10)
    rails(-2.42,2.55,1.60,2.00,.62,1.08)
    rails(2.55,3.32,1.60,1.91,.62,1.11)
    rails(3.32,4,1.60,1.82,.62,1.15)
    if not walkable then
        local map=require("NearSightMaps")[1]
        for _,p in ipairs(map.platforms) do
            if p.tier=="low" or p.tier=="high" then
                block(p.name,-p.z2,-p.z1,.62,p.y,p.x1,p.x2,"boatDeckIvory")
            end
        end
        local s=map.stairs[1]
        local midX=(s.x1+s.x2)/2
        block("SternStepLow",-s.z2,-s.z1,s.low,(s.low+s.high)/2,s.x1,midX,"boatDeckIvory")
        block("SternStepHigh",-s.z2,-s.z1,s.low,s.high,midX,s.x2,"boatDeckIvory")
    end

    -- Step the sides both in plan and elevation. At each inward turn, the
    -- short square cheek pieces close the gap between the two lengths of rail.
    local startX,priorWidth,priorDeck,priorRail=4.0,1.82,.75,1.15
    for _,s in ipairs(bowBlocks) do
        local finish,width,underside,deck,rail=s[1],s[2],s[3],s[4],s[5]
        local inner=width-.29
        block("BowTimber",startX,finish,underside,deck-.08,-width,width,"boatTerra")
        block("Foredeck",startX,finish,deck-.08,deck,-inner,inner,"boatDeckIvory")
        rails(startX,finish,inner,width,deck-.08,rail)
        -- This crosswise end grain sits outboard of the next rail. It joins
        -- the previous square end without trespassing on the playable deck.
        rails(startX,startX+.18,width,priorWidth,priorDeck,priorRail)
        startX,priorWidth,priorDeck,priorRail=finish,width,deck,rail
    end
    block("ForeStem",5.69,5.96,.99,1.60,-.29,.29,"boatTerra")
    block("SquaredProw",5.69,6.13,1.60,1.83,-.29,.29,"boatRail")
end

function Art:KeepsakeRig(parent,position,height,width,folds)
    local n=Group(parent,"SteppedSail",position)
    local footHeight=height*.095
    local mastWidth=height*.061
    self:Mesh(n,"MastFoot",Vector3(0,footHeight/2,0),Vector3(height*.142,footHeight,height*.142),"boatTerra")
    self:Mesh(n,"SquareMast",Vector3(0,(height+footHeight)*.5,0),
        Vector3(mastWidth,height-footHeight,mastWidth),"boatMast")
    self:Mesh(n,"MastCrossbar",Vector3(0,height*.908,0),Vector3(height*.185,mastWidth,mastWidth*1.14),"boatMast")
    local foot=height*.405
    local step=height*.465/5
    local hemParent=n
    if folds then
        local hinge=Group(n,"SailLuff",Vector3(mastWidth/2,foot,0))
        hemParent=hinge
        for i=1,5 do
            if i>1 then hinge=Group(hinge,"SailFold",Vector3(width/5,0,0)) end
            folds[i]=hinge
            local h=(6-i)*step
            self:Mesh(hinge,"SailCloth",Vector3(width/10,h/2,0),Vector3(width/5,h,mastWidth*.60),"boatFlax")
        end
    else
      for row=0,4 do
        local span=width*(5-row)/5
        self:Mesh(n,"SailRow",Vector3((mastWidth+span)/2,foot+(row+.5)*step,0),
            Vector3(span,step,mastWidth*.60),"boatFlax")
      end
    end
    -- Only the close view reveals the mended lower hem, on both cloth faces.
    local seam=Group(hemParent,"StorySailMending",folds and Vector3.ZERO or Vector3(mastWidth/2,foot,0))
    for i=1,3 do
        local thread=self:Mesh(seam,"ClothStitch",Vector3(width*(.07+i*.045),step*.28,0),
            Vector3(width*.009,step*.25,mastWidth*.62),"limestoneShade")
        thread.rotation=Quaternion(0,0,-18)
    end
end
function Art:GlassBottle(parent,glass,rim,reflection,facet,jade)
    local water=require("NearSightBottleWater")
    local node=Group(parent,"GlassVessel",Vector3.ZERO)
    local shell=node:CreateComponent("CustomGeometry")
    shell:BeginGeometry(0,TRIANGLE_LIST)
    local bevel=Group(parent,"GlassShoulderReflections",Vector3.ZERO):CreateComponent("CustomGeometry")
    bevel:BeginGeometry(0,TRIANGLE_LIST)
    local depth=Group(parent,"GlassHeelAndRolledLip",Vector3.ZERO):CreateComponent("CustomGeometry")
    depth:BeginGeometry(0,TRIANGLE_LIST)
    local surface=shell
    ---@param a Vector3
    ---@param b Vector3
    ---@param c Vector3
    local function triangle(a,b,c)
        local ab=b-a --[[@as Vector3]]
        local n=ab:CrossProduct(c-a):Normalized()
        for _,v in ipairs({a,b,c}) do surface:DefineVertex(v) surface:DefineNormal(n) end
    end
    local function quad(a,b,c,d) triangle(a,b,c) triangle(a,c,d) end
    ---@param a Vector3
    ---@param b Vector3
    local function edge(a,b,material,width)
        local ab=b-a --[[@as Vector3]]
        local name=ab:Length()>.46 and "GlassOutline" or "GlassLipDetail"
        local part=self:Beam(parent,name,a,b,width,material)
        part:GetComponent("StaticModel").castShadows=false
    end
    local rings,inside={},{}
    for i,s in ipairs(water.PROFILE) do
        inside[i]=water.CrossSection(s)
        local x=s[1]
        if i==1 then x=x-water.WALL elseif i==#water.PROFILE then x=x+.07 end
        rings[i]=water.CrossSection({x,s[2],s[3],s[4]},water.WALL)
    end
    for i=1,#rings-1 do
        local left,right=rings[i],rings[i+1]
        for j=1,#left do
            local k=j%#left+1
            surface=(j==15 or j==16 or j==6 or j==7) and bevel or shell
            quad(left[j],right[j],right[k],left[k])
            surface=((i==1 or i==#rings-1) or (i>=9 and j>=8 and j<=12)) and depth or shell
            quad(inside[i][k],inside[i+1][k],inside[i+1][j],inside[i][j])
            if j==1 or j==10 then edge(left[j],right[j],rim,.032)
            elseif j==15 and (i==2 or i==5 or i==8) then edge(left[j],right[j],reflection,.045) end
        end
    end
    local bottom,mouth=rings[1],rings[#rings]
    local first=water.PROFILE[1]
    local baseCenter=Vector3(first[1]-water.WALL,(first[2]+first[3])*.5,0)
    surface=shell
    for j=1,#mouth do
        local k=j%#mouth+1
        surface=shell
        triangle(baseCenter,bottom[j],bottom[k])
        triangle(baseCenter+Vector3(water.WALL,0,0),inside[1][k],inside[1][j])
        surface=depth
        quad(bottom[j],bottom[k],inside[1][k],inside[1][j])
        edge(bottom[j],bottom[k],rim,.042)
        local innerA,innerB=inside[#rings][j],inside[#rings][k]
        quad(mouth[j],mouth[k],innerB,innerA)
        edge(mouth[j],mouth[k],j>=14 and reflection or rim,.051)
        edge(innerA,innerB,rim,.036)
    end
    shell:Commit() shell:SetMaterial(glass) shell.castShadows=false
    bevel:Commit() bevel:SetMaterial(facet) bevel.castShadows=false
    depth:Commit() depth:SetMaterial(jade) depth.castShadows=false
end
return Art
