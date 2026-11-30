-- Tavern-only art sample. Walking surfaces and gameplay bounds remain owned by World/Tavern.
---@class NearSightTavernCraft
---@field art NearSightArt
---@field materials table<string, Material>
---@field models table<string, Model>
local Craft = {}
Craft.__index = Craft

local PALETTE = {
    cream={.98,.91,.76,.92}, paper={1,.96,.84,.88},
    limestone={.83,.76,.63,.96}, limestoneLight={.97,.88,.73,.93},
    timber={.48,.30,.18,.87}, timberHoney={.73,.49,.28,.72},
    timberLight={.64,.42,.24,.83}, timberDark={.32,.23,.15,.90},
    clayLight={.85,.41,.25,.86}, clayShade={.73,.33,.20,.93},
    claySun={.91,.48,.30,.84}, leafLight={.66,.72,.43,.93},
    leafMid={.51,.61,.34,.96}, leafShade={.37,.47,.27,.98},
    bottleGreen={.23,.36,.24,.48}, wine={.40,.20,.17,.50},
    windowAmber={.95,.65,.27,.48}, moss={.47,.57,.32,.96},
}

function Craft.New(art)
    local self=setmetatable({art=art,materials={},models={}},Craft)
    local tech=cache:GetResource("Technique","Techniques/PBR/PBRNoTexture.xml")
    for key,v in pairs(PALETTE) do
        local mat=Material:new()
        mat:SetTechnique(0,tech)
        mat:SetShaderParameter("MatDiffColor",Variant(Color(v[1],v[2],v[3],1)))
        mat:SetShaderParameter("Roughness",Variant(v[4]))
        mat:SetShaderParameter("Metallic",Variant(0))
        self.materials[key]=mat
    end
    self.models.bottle=LatheGeometry({Vector2(0,0),Vector2(.105,0),Vector2(.115,.035),
        Vector2(.115,.31),Vector2(.10,.36),Vector2(.043,.405),Vector2(.043,.52),
        Vector2(.052,.525),Vector2(.052,.55),Vector2(0,.55)},10):ToModel()
    self.models.cup=LatheGeometry({Vector2(0,0),Vector2(.10,0),Vector2(.13,.025),
        Vector2(.14,.24),Vector2(.115,.24),Vector2(.105,.055),Vector2(0,.055)},12):ToModel()
    self.models.handle=TorusGeometry(.075,.024,5,12):ToModel()
    self.models.label=CylinderGeometry(.116,.116,.15,10,1,true):ToModel()
    self.models.drink=CylinderGeometry(.1115,.1115,.012,12):ToModel()
    return self
end

function Craft:Material(key)
    return self.materials[key] or self.art.materials[key]
end

function Craft:Mesh(parent,name,position,model,material,scale)
    local node=parent:CreateChild(name)
    node.position=position
    if scale then node.scale=scale end
    local sm=node:CreateComponent("StaticModel")
    sm.model=model sm.material=self:Material(material) sm.castShadows=true
    return node
end

function Craft:Box(parent,name,x,y,z,sx,sy,sz,material,radius)
    local bevel=radius or math.min(.045,math.min(sx,sy,sz)*.16)
    bevel=math.min(bevel,math.min(sx,sy,sz)*.45)
    local key=string.format("%.4f:%.4f:%.4f:%.4f",sx,sy,sz,bevel)
    if not self.models[key] then
        self.models[key]=RoundedBoxGeometry(sx,sy,sz,1,bevel):ToModel()
    end
    return self:Mesh(parent,name,Vector3(x,y,z),self.models[key],material)
end

function Craft:Roof(parent,width,depth,rise)
    local roof=parent:CreateChild("CraftedSteppedRoof")
    for row=0,3 do
        self:Box(roof,"RoofTier",row*.045,(row+.5)*rise/4,row%2==0 and -.04 or .05,
            width-row*.22,rise/4,depth-row*depth*.21,row==0 and "clayShade" or "clayLight",.045)
    end
    return roof
end

function Craft:Tree(parent,x,z,scale)
    local tree=self.art:OliveTree(parent,Vector3(x,0,z),scale,0)
    tree.name="TavernOliveTree"
    return tree
end

function Craft:Bottle(parent,position,material,scale)
    local root=parent:CreateChild("TavernBottle") root.position=position root:SetScale(scale or 1)
    self:Mesh(root,"GlassBody",Vector3.ZERO,self.models.bottle,material)
    self:Mesh(root,"PaperBand",Vector3(0,.205,0),self.models.label,"paper")
    self:Box(root,"Cork",0,.565,0,.075,.05,.075,"timberHoney",.01)
    return root
end

function Craft:Mug(parent,position)
    local root=parent:CreateChild("TavernMug") root.position=position
    self:Mesh(root,"HollowCeramic",Vector3.ZERO,self.models.cup,"paper")
    self:Mesh(root,"Handle",Vector3(.14,.14,0),self.models.handle,"paper")
    self:Mesh(root,"QuietDrink",Vector3(0,.18,0),self.models.drink,"timberHoney")
    return root
end

function Craft:CupSign(parent,position,yaw,width)
    local sign=parent:CreateChild("CupSign") sign.position=position sign.rotation=Quaternion(0,yaw,0)
    sign:SetScale(width or 1)
    self:Box(sign,"WoodSign",0,0,0,1.20,.77,.13,"timberDark",.07)
    self:Box(sign,"InsetWarmFace",0,0,-.072,1.08,.65,.035,"timberHoney",.05)
    self:Box(sign,"CupBody",-.06,-.025,-.105,.36,.34,.045,"paper",.035)
    self:Box(sign,"CupLip",-.06,.16,-.109,.42,.055,.05,"paper",.018)
    local handle=self:Mesh(sign,"CupLoop",Vector3(.185,.015,-.11),self.models.handle,"paper",Vector3(1.22,1.22,.7))
    handle.rotation=Quaternion(0,0,0)
    self:Box(sign,"CupFoot",-.06,-.22,-.11,.46,.045,.05,"paper",.015)
    for _,x in ipairs({-.40,.40}) do self:Box(sign,"SignHanger",x,.47,0,.045,.25,.045,"timberDark",.008) end
    return sign
end

function Craft:TerraceMaterials(w)
    -- Only recolor this level's existing solids. Tops, steps and collision stay identical.
    for _,node in ipairs(w.root:GetChildren()) do
        local sm=node:GetComponent("StaticModel")
        if sm then
            local name=node.name
            if string.find(name,"Top",1,true) or string.find(name,"Step_",1,true)==1 then sm.material=self:Material("cream")
            elseif name=="OffsetFrontShoulder" or name=="OffsetSideShoulder" then sm.material=self:Material("limestoneLight")
            elseif name=="InsetStoneFoot" then sm.material=self:Material("limestone")
            elseif string.find(name,"酒馆",1,true) or name=="前庭错台" or name=="门前" then sm.material=self:Material("limestoneLight") end
        end
    end
end

return Craft
