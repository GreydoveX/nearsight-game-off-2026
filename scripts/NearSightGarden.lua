-- Three connected dioramas. Visual geometry and movement use the same authored footprints.
local R=require("NearSightGardenRules")
local G={}
local function rect(name,x1,x2,z1,z2,y,tier)return {name=name,x1=x1,x2=x2,z1=z1,z2=z2,y=y,tier=tier or "mid"}end
local function point(x,z,y)return {x=x,y=y or .6,z=z}end
G.maps={
 [7]={title="荷叶之间",platforms={rect("近岸",-5.2,-2,-3.6,1.6,.6),rect("近岸错台",-4.4,-2,1.6,3,.6),rect("远岸",2,5.2,-1.6,3.4,.6),rect("远岸肩台",3.3,4.8,3.4,4.2,.6)},stairs={},objects={I=point(-4,-2),E=point(4,2.8)}},
 [8]={title="画中的门",platforms={rect("画园前肩",-4.8,3.8,-3.8,-1.9,.6),rect("画园中庭",-4.3,4.5,-1.9,1.5,.6),rect("画园后肩",-4.8,4.1,1.5,3.4,.6),rect("墙后",-.8,3.6,3.4,4.4,.6),rect("树下伸台",-5.4,-4.3,-1.5,1.1,.6)},stairs={},objects={I=point(-3.8,-2.1),E=point(1.8,2.8)}},
 [9]={title="温室花海",platforms={rect("温室基座",-4.5,4.5,-2.4,4.8,.6),rect("前庭",-3.5,3.4,-4.5,-2.4,.6),rect("侧边错台",-5.1,-4.5,.7,3.4,.6)},stairs={},objects={I=point(-1.8,-3.5),E=point(1.4,2.8)}}
}
---@type Vector3[]
G.slots={Vector3(-2.6,.6,-1.5),Vector3(-.5,.6,-1.5),Vector3(1.8,.6,-1.5),Vector3(1.8,.6,1.8)}
local function box(w,p,n,x,y,z,sx,sy,sz,m)return w:Mesh(p,n,"box",Vector3(x,y,z),Vector3(sx,sy,sz),m)end
local function group(p,n,pos)local o=p:CreateChild(n) o.position=pos return o end
local function material(rgb,alpha)
    local m=Material:new() m:SetTechnique(0,cache:GetResource("Technique",alpha and "Techniques/PBR/PBRNoTextureAlpha.xml" or "Techniques/PBR/PBRNoTexture.xml"))
    m:SetShaderParameter("MatDiffColor",Variant(Color(rgb[1],rgb[2],rgb[3],alpha or 1)))
    m:SetShaderParameter("Roughness",Variant(.84)) m:SetShaderParameter("Metallic",Variant(0)) return m
end
local function rocks(w,x,z)
    for i,v in ipairs({{0,0,.9,.48,.7},{.55,.13,.55,.31,.48},{-.3,.48,.45,.24,.38}}) do
        box(w,w.root,"ShoreStone",x+v[1],.6+v[4]/2,z+v[2],v[3],v[4],v[5],i==1 and "limestoneShade" or "limestone")
    end
end

-- Unit outline in the XZ plane. The two lobes meet in an open slit toward -Z.
-- The four extrema preserve each leaf's authored diameter and centre.
local LILY_OUTLINE={
    {.02,-.22},{.31,-.91},{.51,-1},{.75,-.87},{.93,-.65},{1,-.34},
    {.96,-.10},{.85,.20},{.72,.54},{.49,.81},{.24,.96},{0,1},
    {-.34,.94},{-.59,.74},{-.79,.44},{-.89,.17},{-.97,-.10},
    {-1,-.36},{-.91,-.69},{-.66,-.93},{-.44,-.99},{-.26,-.87},
}
-- Seat the path just under the shore cap where the end leaves meet the bank.
local PAD_RADIUS,PATH_Y,JOIN_HALF,JOIN_INSET=.33,.594,.15,.16
local WATER_Y=PATH_Y-.020
local VEINS={[3]=true,[6]=true,[9]=true,[12]=true,[15]=true,[18]=true,[20]=true}
local function lilyPad(parent,name,center,radius,yaw,mat,curled)
    local leaf=group(parent,name,center)
    leaf.rotation=Quaternion(0,yaw,0)
    local mesh=leaf:CreateComponent("CustomGeometry")
    mesh:BeginGeometry(0,TRIANGLE_LIST)
    ---@param a Vector3
    ---@param b Vector3
    ---@param c Vector3
    ---@param tint Color
    local function triangle(a,b,c,tint)
        local ab=b-a --[[@as Vector3]]
        local n=ab:CrossProduct(c-a):Normalized()
        for _,v in ipairs({a,b,c}) do
            mesh:DefineVertex(v) mesh:DefineNormal(n) mesh:DefineColor(tint)
            -- Planar projections for both the leaf face and its narrow edge.
            if math.abs(n.y)>.5 then mesh:DefineTexCoord(Vector2(v.x,v.z))
            elseif math.abs(n.x)>.5 then mesh:DefineTexCoord(Vector2(v.z,v.y))
            else mesh:DefineTexCoord(Vector2(v.x,v.y)) end
        end
    end
    local edge,base={},{}
    local hub=Vector3.ZERO
    local depth=Vector3(0,radius*.105,0)
    for i,v in ipairs(LILY_OUTLINE) do
        local rise=curled and radius*(.045+.04*math.sin(i*.78)) or 0
        edge[i]=Vector3(v[1]*radius,rise,v[2]*radius)
        base[i]=edge[i]-depth
    end
    local vein=Color(.80,.88,.70)
    local rim=Color(.76,.82,.66)
    local underside=Color(.68,.75,.63)
    for i,a in ipairs(edge) do
        local j=i%#edge+1 local b=edge[j]
        local value=.975+.025*math.cos(i*.8)
        local tint=Color(value,value,value)
        if VEINS[i] then
            -- Partition the blade itself so its tapering veins never float or flicker.
            local tip=a*.76 --[[@as Vector3]]
            local shoulder=(a*.20+b*.24) --[[@as Vector3]]
            triangle(hub,shoulder,tip,vein)
            triangle(tip,b,a,tint)
            triangle(tip,shoulder,b,tint)
            triangle(hub,b,shoulder,tint)
        else
            triangle(hub,b,a,tint)
        end
        triangle(a,b,base[i],rim)
        triangle(b,base[j],base[i],rim)
        triangle(hub-depth,base[i],base[j],underside)
    end
    mesh:GenerateTangents() mesh:Commit() mesh:SetMaterial(mat) mesh.castShadows=true
    return leaf
end

-- The same triangle fan bounds the visible blade and the walkable surface.
local function onLily(x,z)
    if math.abs(x)>1 or math.abs(z)>1 then return false end
    for i,a in ipairs(LILY_OUTLINE) do
        local b=LILY_OUTLINE[i%#LILY_OUTLINE+1]
        if a[1]*z-a[2]*x>=-1e-7 and x*b[2]-z*b[1]>=-1e-7
            and (b[1]-a[1])*(z-a[2])-(b[2]-a[2])*(x-a[1])>=-1e-7 then return true end
    end
    return false
end

local function buildLilies(w)
    local g=w.garden
    local bed=.06
    box(w,w.root,"QuietLilyWater",0,(WATER_Y+bed)*.5,0,4.35,WATER_Y-bed,5.7,"sea")
    box(w,w.root,"OffsetPondShore",-.9,-.16,-2.8,2.65,.34,.48,"limestone")
    box(w,w.root,"FarPondShore",.8,-.12,2.8,2.6,.42,.4,"limestoneShade")
    g.lilies=group(w.root,"SeparateLilyPads",Vector3.ZERO)
    g.leafCenters={} g.leafFacing={} g.links={}
    local green=material({.48,.66,.40})
    local lightGreen=material({.60,.72,.44})
    for _,m in ipairs({green,lightGreen}) do
        m.vertexShaderDefines="VERTEXCOLOR" m.pixelShaderDefines="VERTEXCOLOR"
        m.cullMode=CULL_CCW
    end
    for i=0,6 do
        local x=-1.8+i*.60 local z=({-.12,.18,-.14,.12,-.05,.18,-.08})[i+1]
        local p=Vector3(x,PATH_Y,z)
        local facing=z>0 and -1 or 1
        g.leafCenters[i+1]=p g.leafFacing[i+1]=facing
        lilyPad(g.lilies,"LilyPad",p,PAD_RADIUS,facing==-1 and 180 or 0,i%3==0 and lightGreen or green,false)
    end
    g.meadow=group(w.root,"JoinedMeadow",Vector3.ZERO)
    for i=1,6 do
        ---@type Vector3
        local a=g.leafCenters[i]
        ---@type Vector3
        local b=g.leafCenters[i+1]
        local d=b-a --[[@as Vector3]]
        local p=(a+b)*.5 --[[@as Vector3]]
        -- Ends tuck beneath the pads. The six short strips only show in the water gaps.
        local length=d:Length()
        local half=length*.5-JOIN_INSET
        local top=PATH_Y-.003
        g.links[i]={x=p.x,z=p.z,dx=d.x/length,dz=d.z/length,half=half,top=top}
        local join=box(w,g.meadow,"ClosedWaterGap",p.x,top-.014,p.z,half*2,.028,JOIN_HALF*2,i%3==1 and "leafLight" or "leafMid")
        join.rotation=Quaternion(0,-math.deg(math.atan(d.z,d.x)),0)
    end
    local decor=group(w.root,"ScatteredPondLilies",Vector3.ZERO)
    if not w.art.models.waterLilyPetal then
        w.art.models.waterLilyPetal=ConvexGeometry({
            Vector3(0,-.01,0),Vector3(-.055,.014,.07),Vector3(.055,.014,.07),
            Vector3(-.052,.046,.115),Vector3(.052,.046,.115),
            Vector3(0,.075,.156),Vector3(0,.008,.107),
        }):ToModel()
    end
    for i,v in ipairs({{-1.5,-1.3,.72},{-.65,-1.8,.61},{.3,-1.25,.68},{1.45,-2.05,.74},
        {1.15,1.65,.70},{.2,2.25,.62},{-1.2,1.55,.73},{-.8,2.45,.53},{1.7,.95,.58},{-1.8,-2.3,.55}}) do
        local leaf=lilyPad(decor,"DecorativeLily",Vector3(v[1],WATER_Y+.009,v[2]),v[3]/2,i*43,i%3==0 and lightGreen or green,true)
        if i==2 or i==5 or i==7 then
            local flower=group(leaf,"WaterLilyFlower",Vector3(0,.011,.025))
            for petal=0,5 do
                local pet=w.art:Mesh(flower,"Petal",Vector3.ZERO,Vector3.ONE,i==5 and "paper" or "flowerPink","waterLilyPetal")
                pet.rotation=Quaternion(0,petal*60,0)
            end
            w.art:Mesh(flower,"Pollen",Vector3(0,.032,0),Vector3(.078,.065,.078),"gold","facet")
        end
    end
    g.meadow:SetEnabledRecursive(false)
    w.art:OliveTree(w.root,Vector3(-4.3,.6,1.3),.9,-32)
    w.art:OliveTree(w.root,Vector3(4.6,.6,3.3),.65,58)
    w.art:GrassTuft(w.root,Vector3(-4.69,.6,1.03),.82,2)
    w.art:GrassTuft(w.root,Vector3(-3.82,.6,1.47),.68,8)
    w.art:GrassTuft(w.root,Vector3(4.16,.6,3.62),.80,5)
    rocks(w,-4.4,-3) rocks(w,4.5,-1)
    -- 远岸的小船作为下一站目的地；靠近点保留在安全草地上。
    local boat=w:Boat(w.root,Vector3(6.35,-.55,2.1))
    boat:SetScale(.78)
    w.objects.lilyDestinationBoat=boat
    w.art:WoodPlanks(w.root,Vector3(4.95,.62,2.1),Vector3(.9,.08,.85))
    for _,x in ipairs({4.7,5.22}) do
        box(w,w.root,"LilyMooringPost",x,.75,1.7,.13,.42,.13,"timberHoney")
    end
    w.art:Beam(w.root,"LilyMooringRope",Vector3(5.22,.88,1.7),
        boat:LocalToWorld(Vector3(-1.3,.39,-.52)),.035,"timberLight")
    w:Hotspot("lilies","荷叶之间",Vector3(-1.6,.75,0),g.lilies,1,Vector3(-2.5,.6,0))
    w:Hotspot("exit","前往小镇的小船",boat:LocalToWorld(Vector3(0,1.0,0)),boat,1.2,w:MapPoint("E"))
end
local function buildEasel(w)
    local g=w.garden
    local wall=group(w.root,"IncompleteGardenWall",Vector3(1.8,.6,2.55))
    g.wallParts={
        box(w,wall,"LeftPier",-1.23,1.55,0,.58,3.1,.6,"limestone"),
        box(w,wall,"RightPier",1.28,1.37,.05,.65,2.74,.68,"limestoneShade"),
        box(w,wall,"UnevenLintel",.02,3.0,0,3.12,.46,.68,"cream"),
        box(w,wall,"Coping",-.46,3.31,.03,1.72,.22,.75,"limestoneLight"),
    }
    g.sealedWall=box(w,wall,"UnbrokenWall",0,1.4,.08,1.9,2.8,.50,"limestoneShade")
    g.wallParts[#g.wallParts+1]=g.sealedWall
    local e=group(w.root,"PushableEasel",G.slots[1]) g.easel=e
    -- The painted face points toward -Z. Keep every upright behind the paper's
    -- back face (+.15), with real clearance instead of piercing the canvas.
    for _,x in ipairs({-.7,.7}) do
        w:Beam(e,"EaselLeg",Vector3(x,0,.25),Vector3(x*.65,2.72,.25),.13,"timberHoney")
    end
    w:Beam(e,"BackSupport",Vector3(0,0,.38),Vector3(0,2.7,.25),.13,"timber")
    box(w,e,"CanvasBack",0,1.8,.08,1.8,2.3,.14,"paper")
    local paintedDoor=box(w,e,"PaintedDoor",0,1.55,-.015,1.42,1.8,.045,"aquaDeep")
    box(w,e,"PaintedArch",0,2.51,-.018,1.05,.3,.045,"aquaDeep")
    box(w,e,"PaintedThreshold",0,.61,-.02,1.6,.12,.05,"limestone")
    box(w,e,"PaintRest",0,.53,0,2.15,.16,.70,"timberHoney")
    -- The painted surface stays the same object at every focus level. Low
    -- clarity changes its meaning, never deletes the canvas or wooden stand.
    g.portal=paintedDoor g.spots={}
    for i,p in ipairs(G.slots) do
        local n=group(w.root,"EaselPosition"..i,p)
        for _,dx in ipairs({-.30,.30}) do box(w,n,"FloorMark",dx,.02,0,.12,.04,.62,"timberHoney") end
        g.spots[i]=n n:SetEnabledRecursive(false)
        w:Hotspot("easelSpot"..i,"推到这里",p+Vector3(0,.05,0),n,.6,p+Vector3(0,0,-1))
    end
    w:Hotspot("easel","画架",G.slots[1]+Vector3(0,1.5,0),e,.8,G.slots[1]+Vector3(0,0,-1.55))
    w:Hotspot("portal","画中的门",Vector3(1.8,2.15,1.7625),g.portal,1,Vector3(1.8,.6,.55))
    w.art:OliveTree(w.root,Vector3(-4.2,.6,2.4),1.0,32)
    w.art:GrassTuft(w.root,Vector3(-4.52,.6,2.05),.90,7)
    w.art:GrassTuft(w.root,Vector3(-3.83,.6,2.76),.80,3)
    w.art:GrassTuft(w.root,Vector3(-3.34,.6,2.91),.65,8)
    rocks(w,-4.6,-3.2) rocks(w,3,-2.8)
    -- Beside the drawings at the end of the worktable, outside all easel slots.
    w:PlaceFamilyMember("daughter", "daughterGarden", "小满", Vector3(-1.38,.6,2.79), 38, Vector3(-.70,.6,1.40))
end
-- Individual flowers suggest the opening boat: terracotta hull, mast and stepped ivory sail.
-- Their physical stems/petals remain present at every clarity; no map replaces them.
local FLOWERS={
    "    moo        ",
    "    mooo       ",
    "    moooo      ",
    "    mooooo     ",
    "    moooooo    ",
    "    mooooooo   ",
    "    moooooooo  ",
    "    m          ",
    "c   m        cc",
    "ccccccccccccccc",
    " ccccccccccccc ",
    "  ccccccccccc  ",
}
local function buildGreenhouse(w)
    local g=w.garden
    local frame=group(w.root,"GreenhouseFrame",Vector3(0,.6,1.5))
    local glassMat=material({.57,.79,.75},.14)
    g.glass=group(frame,"GlassPanels",Vector3.ZERO)
    for _,x in ipairs({-3,0,3}) do
        for _,z in ipairs({-2.5,2.5}) do box(w,frame,"SlenderPost",x,1.7,z,.10,3.4,.10,"timberHoney") end
        w:Beam(frame,"RoofSlope",Vector3(x,3.4,-2.5),Vector3(x,4.55,0),.10,"timberHoney")
        w:Beam(frame,"RoofSlope",Vector3(x,4.55,0),Vector3(x,3.4,2.5),.10,"timberHoney")
    end
    for _,z in ipairs({-2.5,2.5}) do
        box(w,frame,"HorizontalFrame",0,3.4,z,6.1,.10,.1,"timberHoney")
        if z<0 then
            -- A permanent doorway between the existing timber posts. Glass is
            -- glass at every focus level; entry never depends on deleting it.
            box(w,g.glass,"FrontGlassLeft",-1.125,1.7,z,3.75,3.4,.035,glassMat)
            box(w,g.glass,"FrontGlassRight",2.625,1.7,z,.75,3.4,.035,glassMat)
            box(w,g.glass,"DoorTransomGlass",1.5,3.0,z,1.5,.8,.035,glassMat)
            for _,x in ipairs({.70,2.30}) do box(w,frame,"SlenderPost",x,1.3,z,.1,2.6,.1,"timberHoney") end
            box(w,frame,"DoorHeader",1.5,2.6,z,1.7,.1,.1,"timberHoney")
        else box(w,g.glass,"BackGlass",0,1.7,z,6,3.4,.035,glassMat) end
    end
    for _,x in ipairs({-3,3}) do
        box(w,g.glass,"SideGlass",x,1.7,0,.035,3.4,5,glassMat)
        box(w,frame,"SideRail",x,1.2,0,.08,.08,5,"timberHoney")
    end
    box(w,frame,"RoofRidge",0,4.55,0,6.15,.10,.10,"timber")
    for _,z in ipairs({-1.25,1.25}) do
        local roof=box(w,g.glass,"RoofGlass",0,3.98,z,6,.035,2.75,glassMat) roof.rotation=Quaternion(z<0 and -24.7 or 24.7,0,0)
    end
    g.flowerMaterials={material({.88,.38,.18}),material({.98,.92,.72}),material({.64,.40,.19})}
    g.bedMaterial=material({.55,.63,.36})
    g.flowers={}
    g.flowerRoot=group(w.root,"FlowerBoatArrangement",Vector3.ZERO)
    -- A permanent planted bed gives the ivory flowers contrast against the stone floor.
    box(w,g.flowerRoot,"PlantedGardenBed",0,.607,1.58,5.5,.014,4.08,material({.38,.49,.31}))
    for row,line in ipairs(FLOWERS) do for col=1,#line do local ch=line:sub(col,col)
        if ch~=" " then
            local p=Vector3((col-8)*.36,.6,3.34-(row-1)*.32)
            local plant=group(g.flowerRoot,"MapFlower",p)
            local generation=math.min(3,math.floor((math.abs(col-6)+math.abs(row-7))/3))
            local bed=box(w,g.flowerRoot,"SpreadingFlowerBed",p.x,.63,p.z,.31,.06,.28,g.bedMaterial)
            local petal=g.flowerMaterials[2]
            if ch=="c" then petal=g.flowerMaterials[1] elseif ch=="m" then petal=g.flowerMaterials[3] end
            box(w,plant,"Stem",0,.22,0,.055,.44,.055,"leafShade")
            box(w,plant,"Petals",0,.47,0,.34,.13,.21,petal)
            box(w,plant,"PetalsCross",0,.47,0,.21,.13,.30,petal)
            box(w,plant,"Pollen",0,.54,0,.09,.06,.09,"gold")
            g.flowers[#g.flowers+1]={node=plant,bed=bed,stage=generation,phase=(row*17+col*11)%13,part=ch}
        end
    end end
    g.mapMark=group(w.root,"FlowerDestination",Vector3(1.4,1.25,2.8))
    box(w,g.mapMark,"MapDot",0,0,0,.42,.08,.42,"orange")
    box(w,g.mapMark,"MapHalo",0,-.05,0,.68,.06,.68,"paper") g.mapMark:SetEnabledRecursive(false)
    g.mapWater=box(w,w.root,"FlowerMapSea",.2,.625,1.53,5.75,.04,4.5,"aquaDeep")
    g.mapWater:SetEnabledRecursive(false)
    local entry=box(w,w.root,"EntryStep",1.5,.53,-1.35,1.5,.14,.65,"limestoneLight")
    w:Hotspot("greenhouse","温室入口",Vector3(1.5,.85,-1.35),entry,1,Vector3(1.5,.6,-2))
    w:Hotspot("flowerMap","花海里的小船",Vector3(0,1.3,1.5),g.flowerRoot,1.5,Vector3(0,.6,-.3))
    rocks(w,-4,-1.6) rocks(w,3.6,4)
    w.art:GrassPatch(w.root,Vector3(-3.92,.6,3.8),1.10,1.22,4)
    w.art:OliveTree(w.root,Vector3(-4,.6,3.8),.65,-53)
    -- Unplanted rear corner of the bed. Its top is .607 + half its .014 thickness.
    -- Parent to the island so she leaves with the garden when the glass becomes a bottle.
    w:PlaceFamilyMember("mother", "motherGarden", "妈妈", Vector3(-2.14,.614,3.11), -18, Vector3(-2.10,.6,1.75))
end
function G.Build(w,level)
    w.garden={selected=false,menuOpen=false,linked=false,portalReady=false,mapReady=false}
    w.defaultYaw=30 w.pitch=32 w.target=Vector3(0,1.5,0) w:SetViewSize(level==9 and 13.8 or 13)
    w.spawn=w:MapPoint("I") w:MapPlatforms()
    if level==7 then buildLilies(w) elseif level==8 then buildEasel(w) else buildGreenhouse(w) end
end
function G.ApplyEasel(w,f)
    local g=w.garden if not g or not g.easel then return end
    local slot,turn=f.easelSlot or 1,f.easelTurn or 1
    if not G.CanPlaceEasel(w,G.slots[slot],turn) then
        -- Older saves allowed a sideways canvas inside the wall. Return it to
        -- the nearest open slot, retaining its orientation and all puzzle flags.
        slot=3 f.easelSlot=slot
    end
    g.slot=slot g.easel.position=G.slots[slot] g.easel.rotation=Quaternion(0,turn*90,0)
    for _,h in ipairs(w.hotspots) do if h.id=="easel" then
        h.position=g.easel.position+Vector3(0,1.5,0) h.approach=G.FrontOfEasel(g.easel.position,turn)
    end end
end
-- Test the existing mesh bounds at a proposed pose against the visible wall.
-- Push and turn share this rule; the wall never disappears to make a pose fit.
function G.CanPlaceEasel(w,position,turn)
    local g=w.garden
    if not g or not g.easel then return false end
    local rotation=Quaternion(0,turn*90,0)
    for _,node in ipairs(g.easel:GetChildren(true)) do
        local mesh=node:GetComponent("StaticModel")
        if mesh then
            local bounds=mesh.model.boundingBox
            local lo,hi=Vector3(math.huge,math.huge,math.huge),Vector3(-math.huge,-math.huge,-math.huge)
            for _,x in ipairs({bounds.min.x,bounds.max.x}) do
                for _,y in ipairs({bounds.min.y,bounds.max.y}) do
                    for _,z in ipairs({bounds.min.z,bounds.max.z}) do
                        local p=g.easel:WorldToLocal(node:LocalToWorld(Vector3(x,y,z)))
                        local candidate=position+rotation*p --[[@as Vector3]]
                        local q=w.root:LocalToWorld(candidate)
                        lo=Vector3(math.min(lo.x,q.x),math.min(lo.y,q.y),math.min(lo.z,q.z))
                        hi=Vector3(math.max(hi.x,q.x),math.max(hi.y,q.y),math.max(hi.z,q.z))
                    end
                end
            end
            for _,part in ipairs(g.wallParts) do
                local wall=part:GetComponent("StaticModel").worldBoundingBox
                if lo.x<wall.max.x+.02 and hi.x>wall.min.x-.02 and lo.y<wall.max.y+.02
                    and hi.y>wall.min.y-.02 and lo.z<wall.max.z+.02 and hi.z>wall.min.z-.02 then return false end
            end
        end
    end
    return true
end
---@param position Vector3
---@param turn number
---@return Vector3
function G.FrontOfEasel(position,turn)
    local offset=Quaternion(0,turn*90,0)*Vector3(0,0,-1.55) --[[@as Vector3]]
    return position+offset
end
---@param from Vector3
---@param to Vector3
---@param turn number
---@return boolean
function G.CanPushEasel(w,from,to,turn)
    local distance=to-from --[[@as Vector3]]
    local steps=math.max(1,math.ceil(distance:Length()/.12))
    for step=0,steps do
        local p=from:Lerp(to,step/steps)
        if not G.CanPlaceEasel(w,p,turn) then return false end
        local actor=G.FrontOfEasel(p,turn)
        if w:SurfaceHeight(actor.x,actor.z)==nil or w:HitsObstacle(actor.x,actor.z)
            or not G.Walkable(w,actor.x,actor.z,true) then return false end
    end
    return true
end
function G.Select(w,value)
    local g=w.garden if not g or not g.easel then return end
    g.selected=value g.menuOpen=false
    for i,n in ipairs(g.spots) do n:SetEnabledRecursive(value and i~=(g.slot or 1)) end
end
function G.Inside(p) return p.x>-2.8 and p.x<2.8 and p.z>-.8 and p.z<3.8 end
function G.Sync(w,f,c,zoom,dt,stable)
    local g=w.garden if not g then return false end
    local changed=false
    if w.level==7 then
        g.linked=R.Lilies(c,stable) g.meadow:SetEnabledRecursive(g.linked)
    elseif w.level==8 then
        g.portalReady=R.Portal(f,c,stable)
        g.easel:SetEnabledRecursive(true)
        g.sealedWall:SetEnabledRecursive(true)
        if g.portalReady then G.Select(w,false) end
    else
        if not f.greenhouseEntered and G.Inside(w:GetPlayerPosition()) then f.greenhouseEntered=true changed=true end
        changed=R.Grow(f,c,dt,stable) or changed
        -- Legacy saves name the focus phase glassPresent. It now affects only
        -- the flower cycle; the real panes and their collision remain in place.
        g.focusClear=f.glassPresent g.glassPresent=true g.glass:SetEnabledRecursive(true)
        -- Repair an older position that was saved inside a now-permanent pane.
        local p=w:GetPlayerPosition()
        if not G.Walkable(w,p.x,p.z) then
            local x,z=p.x,p.z
            if math.abs(z+1)<.43 and (x<1.14 or x>1.86) then z=z>=-1 and -.55 or -1.45 end
            if math.abs(z-4)<.43 then z=z<=4 and 3.55 or 4.45 end
            if math.abs(math.abs(x)-3)<.43 then x=(x<0 and -1 or 1)*(math.abs(x)<=3 and 2.55 or 3.45) end
            w:SetPlayer(Vector3(x,.6,z))
        end
        g.mapReady=R.Map(f,c,zoom,stable)
        local mapVisible=R.Map(f,c,zoom,true)
        local health=f.flowerCycles>=3 and 1 or f.flowerHealth
        g.bedMaterial:SetShaderParameter("MatDiffColor",Variant(Color(.56-.01*health,.49+.14*health,.34+.02*health,1)))
        for _,v in ipairs(g.flowers) do
            if g.visibleCycle~=f.flowerCycles then
                v.node:SetEnabledRecursive(v.stage<=f.flowerCycles)
                v.bed:SetEnabledRecursive(v.stage<=f.flowerCycles)
            end
            local sway=w.seaBackdrop.motion==false and 0 or math.sin(w.time*1.2+v.phase)*.025
            v.node.scale=Vector3(1,.20+.80*health+sway,1)
            v.node.rotation=Quaternion(0,0,(1-health)*25)
        end
        g.visibleCycle=f.flowerCycles
        for i,m in ipairs(g.flowerMaterials) do
            local rgb=({{.88,.38,.18},{.98,.92,.72},{.64,.40,.19}})[i]
            m:SetShaderParameter("MatDiffColor",Variant(Color(.48+(rgb[1]-.48)*health,.42+(rgb[2]-.42)*health,.28+(rgb[3]-.28)*health,1)))
        end
        g.mapMark:SetEnabledRecursive(false) g.mapWater:SetEnabledRecursive(false)
        local targetPitch=mapVisible and 57 or 32
        if math.abs(w.pitch-targetPitch)>.05 then
            w.pitch=w.seaBackdrop.motion==false and targetPitch or w.pitch+(targetPitch-w.pitch)*math.min(1,dt*4)
            w:SetYaw(w:GetYaw())
        end
    end
    return changed
end
function G.Surface(w,x,z)
    if w.level==7 and w.garden.linked then
        -- At the two ends the stone bank covers the submerged edge of the leaf.
        if x<=-2 or x>=2 then return nil end
        for i,p in ipairs(w.garden.leafCenters) do
            local scale=w.garden.leafFacing[i]/PAD_RADIUS
            if onLily((x-p.x)*scale,(z-p.z)*scale) then return p.y end
        end
        for _,link in ipairs(w.garden.links) do
            local dx,dz=x-link.x,z-link.z
            if math.abs(dx*link.dx+dz*link.dz)<=link.half
                and math.abs(dz*link.dx-dx*link.dz)<=JOIN_HALF then return link.top end
        end
    end
end
function G.Walkable(w,x,z,ignoreEasel)
    if w.level==9 then
        if math.abs(x)<=3.4 and math.abs(z-4)<.42 then return false end
        if math.abs(x)<=3.4 and math.abs(z+1)<.42 and (x<1.14 or x>1.86) then return false end
        if z>=-1.4 and z<=4.4 and math.abs(math.abs(x)-3)<.42 then return false end
    end
    if w.level==8 then
        if z>=1.88 and z<=3.3 and x>-.4 and x<4.1 then return false end
        if w.garden.easel and not ignoreEasel then
            local p=w.garden.easel:WorldToLocal(Vector3(x,.6,z))
            if math.abs(p.x)<1.2 and p.z>-.65 and p.z<1.12 then return false end
        end
    end
    return true
end
return G
