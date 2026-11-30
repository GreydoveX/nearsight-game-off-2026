-- Personal history expressed as quiet, optional set dressing in the existing voxel style.
-- Build once after the level geometry exists. No input, hotspots, collision, timers or saves.
-- All meshes live under the current level tree and share its normal clarity rendering.
local Story = {}

---@param parent Node
---@param name string
---@param position Vector3
---@return Node
local function group(parent, name, position)
    local node = parent:CreateChild(name)
    node.position = position
    return node
end

---@param w any Existing NearSightWorld instance.
---@param parent Node
---@param name string
---@param p Vector3
---@param size Vector3
---@param material string
---@return Node
local function box(w, parent, name, p, size, material)
    -- World:Mesh uses the documented unit Box. No solid=true: decoration never changes paths.
    return w:Mesh(parent, name, "box", p, size, material, false)
end

---@param w any
---@param root Node
local function tavernMemories(w,root)
    -- Same public room and walking footprints. The existing table/bar already occupy these spots.
    box(w,root,"StoryFoldedTableShim",Vector3(0,2.355,2.75),Vector3(.44,.035,.36),"paper")
    box(w,root,"StoryBarRepair",Vector3(2.25,2.82,2.52),Vector3(.52,.22,.035),"timber")
    for _,x in ipairs({2.08,2.42}) do
        box(w,root,"RepairPeg",Vector3(x,2.82,2.492),Vector3(.045,.045,.025),"timberHoney")
    end
    -- Keep the repeated reminders on the shared table, visible when the room opens.
    local notes=group(root,"StoryEverydayNotes",Vector3(.05,3.15,2.75))
    box(w,notes,"OlderNote",Vector3(.12,0,.10),Vector3(.55,.018,.38),"limestoneLight")
    box(w,notes,"UsedNote",Vector3(-.045,.021,-.04),Vector3(.57,.018,.38),"paper")
    for i,length in ipairs({.30,.20,.29}) do
        box(w,notes,"RepeatedMark",Vector3(-.09,.036,-.19+i*.09),Vector3(length,.012,.022),"limestoneShade")
    end
end

---@param w any
---@param parent Node
---@param p Vector3
---@param size number
local function drawingPerson(w,parent,p,size)
    box(w,parent,"CrayonHead",p+Vector3(0,.20*size,0),Vector3(.10*size,.10*size,.012),"clayShade")
    box(w,parent,"CrayonBody",p+Vector3(0,.055*size,0),Vector3(.035*size,.20*size,.012),"clayShade")
    box(w,parent,"CrayonArms",p+Vector3(0,.10*size,0),Vector3(.18*size,.032*size,.012),"clayShade")
    for _,x in ipairs({-.045,.045}) do
        box(w,parent,"CrayonLeg",p+Vector3(x*size,-.07*size,0),Vector3(.026*size,.13*size,.012),"clayShade")
    end
end

---@param w any
---@param root Node
local function easelMemories(w,root)
    -- The four moving-easel slots are at z=-1.5 or x=1.8. This low table is behind them,
    -- west of the sealed wall and clear of its left pier; it adds no interactable target.
    local tableNode=group(root,"StoryWorkTable",Vector3(-2.75,.6,1.7))
    box(w,tableNode,"WorkSurface",Vector3(0,.50,0),Vector3(1.9,.10,.75),"timberHoney")
    for _,x in ipairs({-.76,.76}) do
        box(w,tableNode,"TableSupport",Vector3(x,.225,0),Vector3(.13,.45,.55),"timber")
    end
    local drawing=group(tableNode,"StoryChildDrawing",Vector3(-.30,.65,-.05))
    drawing.rotation=Quaternion(75,-5,0)
    box(w,drawing,"Paper",Vector3.ZERO,Vector3(.86,.63,.025),"paper")
    drawingPerson(w,drawing,Vector3(-.22,-.035,-.023),.9)
    drawingPerson(w,drawing,Vector3(.05,-.09,-.023),.56)
    box(w,drawing,"CrayonSun",Vector3(.27,.19,-.024),Vector3(.13,.13,.012),"gold")
    box(w,drawing,"CrayonBoat",Vector3(.11,-.22,-.025),Vector3(.43,.04,.012),"clayLight")
    -- One crooked mark makes this a child's drawing, not a diagram or a quest sign.
    local mast=box(w,drawing,"CrayonMast",Vector3(.15,-.145,-.024),Vector3(.025,.15,.012),"timber")
    mast.rotation=Quaternion(0,0,-8)

    local photo=group(tableNode,"StorySeasidePhoto",Vector3(.55,.66,.04))
    photo.rotation=Quaternion(72,7,0)
    box(w,photo,"PhotoPaper",Vector3.ZERO,Vector3(.54,.63,.026),"paper")
    box(w,photo,"SeaInPhoto",Vector3(0,.02,-.023),Vector3(.47,.52,.012),"aquaDeep")
    box(w,photo,"BeachInPhoto",Vector3(0,-.18,-.033),Vector3(.47,.12,.012),"limestoneLight")
    box(w,photo,"DistantSun",Vector3(.15,.18,-.033),Vector3(.065,.065,.012),"windowCore")
    -- An adult silhouette; no face/name/relationship caption. A player may link it to the drawing.
    box(w,photo,"PortraitHair",Vector3(-.045,.095,-.039),Vector3(.15,.17,.012),"timberDark")
    box(w,photo,"PortraitFace",Vector3(-.025,.085,-.049),Vector3(.08,.10,.012),"skin")
    box(w,photo,"PortraitCoat",Vector3(-.045,-.065,-.049),Vector3(.19,.19,.012),"clayLight")
    box(w,photo,"WindblownHair",Vector3(-.14,.13,-.049),Vector3(.10,.045,.012),"timberDark")
end

---Attach optional scenery after World's BuildLx/Garden.Build. World owns destruction on Load.
---Call once per fresh level; repeated calls reuse the same node and never duplicate scenery.
---@param w any
---@param level integer
---@return Node?
function Story.Build(w,level)
    if level~=3 and level~=8 then return nil end
    if w.objects.storyRoot then return w.objects.storyRoot end
    if not w.root then return nil end
    local root=group(w.root,"StorySetDressing",Vector3.ZERO)
    w.objects.storyRoot=root
    if level==3 then tavernMemories(w,root)
    else easelMemories(w,root) end
    return root
end

return Story
