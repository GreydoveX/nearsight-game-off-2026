-- A west-entry tavern with a permanent roof silhouette and retractable foreground walls.
local Tavern={}
local Craft=require("NearSightTavernCraft")
local People=require("NearSightTavernPeople")
local function rect(x,z,a,b,c,d)return x>=a and x<=b and z>=c and z<=d end
function Tavern.ContainsInterior(x,z)return rect(x,z,-2.82,2.82,.88,4.62) end
function Tavern.Walkable(w,x,z)
    if w:SurfaceHeight(x,z)==nil then return false end
    if rect(x,z,-3.50,3.50,4.25,5.30) or rect(x,z,2.45,3.50,.20,5.30) then return false end
    if rect(x,z,-3.50,3.50,.20,1.25) then
        if not (w.flags.tavernDoorOpen and x<-2.4 and z>=1.15) then return false end
    end
    if rect(x,z,-3.50,-2.45,.20,5.30) and (z<1.15 or z>1.75 or not w.flags.tavernDoorOpen) then return false end
    if Tavern.ContainsInterior(x,z) and not w.flags.tavernDoorOpen then return false end
    if rect(x,z,-.95,.95,1.80,3.70) or rect(x,z,1.4,2.8,2.1,4.4) then return false end
    return true
end
-- A grazing fill warms upright faces while leaving the pale terrace treads readable.
-- Both lights belong to the tavern, so a scene change removes them with the house.
local function LightTavern(house)
    local fillNode = house:CreateChild("CourtyardBounce")
    fillNode.direction = Vector3(-0.36, -0.18, 0.92)
    local fill = fillNode:CreateComponent("Light")
    fill.lightType = LIGHT_DIRECTIONAL
    fill.color = Color(1.0, 0.86, 0.69)
    fill.brightness = 0.20
    fill.specularIntensity = 0
    fill.castShadows = false

    local windowNode = house:CreateChild("WindowBounce")
    windowNode.position = Vector3(1.20, 4.30, 1.15)
    local window = windowNode:CreateComponent("Light")
    window.lightType = LIGHT_POINT
    window.range = 5.2
    window.color = Color(1.0, 0.88, 0.72)
    window.brightness = 0.86
    window.specularIntensity = 0.08
    window.castShadows = false
end

function Tavern.Build(w)
    w.spawn=w:MapPoint("I") w.defaultYaw=30 w.target,w.pitch=Vector3(0,2.1,.1),30 w:SetViewSize(15.5)
    w.tavernReveal=0 w:MapPlatforms()
    local craft=Craft.New(w.art)
    w.tavernCraft=craft
    craft:TerraceMaterials(w)
    local function box(parent,name,x,y,z,sx,sy,sz,mat)
        return craft:Box(parent,name,x,y,z,sx,sy,sz,mat)
    end
    w.art:GrassPatch(w.root,Vector3(-3.5,0,-4.1),1.45,1.05,5)
    craft:Tree(w.root,-3.5,-4.1,.76)
    local h=w.root:CreateChild("TavernHouse")
    LightTavern(h)
    w:Mesh(h,"InteriorFloor","box",Vector3(0,2.32,2.75),Vector3(6,.04,4.1),"paper")
    box(h,"BackWall",0,3.5,4.8,6,2.4,.3,"leafShade")
    local east=h:CreateChild("RetractingEastWall") east.position=Vector3(0,2.3,0)
    box(east,"EastWall",3,1.2,2.75,.3,2.4,4.1,"cream") w.objects.tavernEast=east
    -- Foreground left doorway and right window pier remain as visual anchors in cutaway.
    local front=h:CreateChild("RetractingFrontWall") front.position=Vector3(0,2.3,0)
    box(front,"FrontCenter",-.60,1.2,.7,5.12,2.4,.3,"cream")
    box(front,"Skirt",-.60,.25,.53,5.12,.5,.05,"leafMid") w.objects.tavernFront=front
    box(h,"WindowPier",2.5,3.5,.7,1.1,2.4,.3,"cream")
    box(h,"WindowSkirt",2.5,2.55,.53,1.1,.5,.05,"leafMid")
    w.art:Window(h,Vector3(2.5,3.65,.49),.65,.75)
    -- One legible cup sign on the facade, with a smaller matching sign at the side entrance.
    craft:CupSign(front,Vector3(-.45,1.30,.49),0,1.10)
    local west=h:CreateChild("RetractingWestWall") west.position=Vector3(0,2.3,0)
    box(west,"WestBack",-3,1.2,3.45,.3,2.4,2.9,"cream") w.objects.tavernWest=west
    box(h,"DoorFrontPier",-3,3.5,.725,.3,2.4,.35,"cream")
    box(h,"DoorHeader",-3,4.375,1.45,.35,.65,1.6,"cream")
    local door=h:CreateChild("WestDoor") door.position=Vector3(-3,2.3,.9)
    box(door,"DoorLeaf",0,.9,.55,.14,1.8,1.1,"timber") w.objects.tavernDoor=door
    for _,side in ipairs({-1,1}) do
        for _,z in ipairs({.29,.81}) do box(door,"DoorInset",side*.073,.93,z,.025,1.37,.42,"timberLight") end
        box(door,"DoorLatch",side*.096,.88,.98,.045,.10,.065,"timberDark")
    end
    local roof=h:CreateChild("TerracottaRoof") roof.position=Vector3(0,4.7,2.8)
    craft:Roof(roof,6.7,4.9,1.3) w.objects.tavernRoof=roof
    box(roof,"RoofFascia",0,-.035,0,6.65,.13,4.83,"timberDark")
    box(h,"TableTop",0,3.05,2.75,1.2,.18,1.2,"timberHoney")
    box(h,"TableLeg",0,2.7,2.75,.25,.7,.25,"timber")
    box(h,"BackBar",2.25,2.85,3.5,1.15,1.1,1.9,"timber")
    box(h,"PolishedBarTop",2.20,3.46,3.5,1.32,.16,2.10,"timberHoney")
    box(h,"BarFrontRail",1.59,3.05,3.5,.07,.14,1.95,"timberDark")
    for _,z in ipairs({2.82,3.25,3.68,4.08}) do box(h,"BarPanel",1.65,2.86,z,.03,.70,.32,"timberLight") end
    for _,x in ipairs({1.92,2.4}) do craft:Bottle(h,Vector3(x,3.55,3.9),x<2 and "wine" or "bottleGreen",.85) end
    craft:Mug(h,Vector3(1.94,3.55,2.9))
    for _,y in ipairs({3.35,4.05}) do
        box(h,"BottleShelf",1.0,y,4.55,3.4,.10,.32,"timberHoney")
        for i=0,5 do craft:Bottle(h,Vector3(-.35+i*.52,y+.06,4.55),i%2==0 and "bottleGreen" or "wine",i%3==0 and .83 or .72) end
    end
    craft:Bottle(h,Vector3(0,3.15,3.0),"bottleGreen",.8)
    craft:Mug(h,Vector3(-.34,3.15,2.65)) craft:Mug(h,Vector3(.34,3.15,2.65))
    -- Quiet exterior landmarks on every side; keep the side entrance clear.
    for _,x in ipairs({-2.84,2.84}) do box(h,"CornerTimber",x,3.5,4.98,.12,2.4,.09,"timberHoney") end
    box(h,"RearCrossbeam",0,4.38,4.98,5.8,.12,.10,"timberHoney")
    for _,x in ipairs({-1.55,1.25}) do
        local win=h:CreateChild("RearShutters") win.position=Vector3(x,3.55,4.98) win.rotation=Quaternion(0,180,0)
        w.art:Window(win,Vector3.ZERO,.95,.85)
        for _,s in ipairs({-1,1}) do box(win,"Shutter",s*.65,0,0,.25,.94,.08,"timberHoney") end
    end
    box(west,"WestWindowFrame",-3.17,1.25,3.60,.06,.90,1.05,"timberHoney")
    box(west,"WestWindowGlass",-3.21,1.25,3.60,.025,.68,.82,"windowAmber")
    box(west,"WindowMullion",-3.24,1.25,3.60,.025,.72,.06,"timber")
    box(h,"SignArm",-3.40,4.38,2.20,.95,.10,.10,"timber")
    craft:CupSign(h,Vector3(-3.80,3.91,2.20),90,.72)
    box(h,"DoorLantern",-3.32,4.13,.48,.24,.38,.25,"timberDark")
    box(h,"LanternGlass",-3.45,4.13,.48,.025,.25,.17,"windowAmber")
    -- The patrons stand beside the table. Park empty stools at its rear, inside
    -- the existing table's blocked area, rather than intersecting their boots/legs.
    for _,x in ipairs({-.6,.6}) do box(h,"Stool",x,2.55,3.35,.65,.50,.65,"timber") end
    local a=People.Build(w.art,h,"PatronA",w:MapPoint("N"),"teal") a:SetScale(.9) a.rotation=Quaternion(0,-90,0)
    local b=People.Build(w.art,h,"PatronB",w:MapPoint("B"),"leafMid") b:SetScale(.9) b.rotation=Quaternion(0,90,0)
    w:Hotspot("tavernDoor","酒馆侧门",w:MapPoint("D",.9),door,.8,Vector3(-4.0,2.3,1.4))
    w:Hotspot("patron","酒客甲",w:MapPoint("N",1.1),a,.8,Vector3(-1.4,2.3,1.4))
    w:Hotspot("patronB","酒客乙",w:MapPoint("B",1.1),b,.8,Vector3(1.15,2.3,1.4))
end
function Tavern.Reveal(w,dt,immediate)
    local target=w.flags.inside and 1 or 0 local v=w.tavernReveal or 0
    w.tavernReveal=immediate and target or (target>v and math.min(target,v+dt*1.8) or math.max(target,v-dt*1.8))
    local t=w.tavernReveal local ease=t*t*(3-2*t)
    local roof=w.objects.tavernRoof
    if roof then roof.scale=Vector3(1,1,1-.5*ease) roof.position=Vector3(0,4.7,2.8+1.2*ease) end
    for _,key in ipairs({"tavernFront","tavernWest","tavernEast"}) do local n=w.objects[key]
        if n then n:SetEnabledRecursive(t<1) n.scale=Vector3(1,math.max(.001,1-ease),1) end
    end
end
return Tavern
