-- Authored from the two approved turnarounds. Each native mesh has both
-- distance levels, a sole-height origin, and a forward direction of -Z.
local Family = {}
local assets = {
    daughter = {name="Xiaoman", path="model/NearSightFamily/Xiaoman.mdl",
        min=Vector3(-.426,0,-.341), max=Vector3(.481,2.10,.358)},
    mother = {name="ChensMother", path="model/NearSightFamily/ChensMother.mdl",
        min=Vector3(-.433,0,-.308), max=Vector3(.433,2.10,.452)},
}

---@param w any
---@param parent Node
---@param kind string
---@return Node, BoundingBox
function Family.Build(w,parent,kind)
    local asset=assert(assets[kind],"unknown family character")
    local root=parent:CreateChild(asset.name)
    local drawable=root:CreateComponent("StaticModel")
    drawable.model=assert(cache:GetResource("Model",asset.path))
    if not w.familyClothMaterial then
        local material=Material:new()
        material:SetTechnique(0,cache:GetResource("Technique","Techniques/PBR/PBRNoTexture.xml"))
        material.vertexShaderDefines="VERTEXCOLOR"
        material.pixelShaderDefines="VERTEXCOLOR"
        material:SetShaderParameter("MatDiffColor",Variant(Color(1,1,1,1)))
        material:SetShaderParameter("Roughness",Variant(.94))
        material:SetShaderParameter("Metallic",Variant(0))
        w.familyClothMaterial=material
    end
    drawable.material=w.familyClothMaterial
    drawable.castShadows=true
    -- Precomputed across both mesh LODs so pathing also works on a cold load.
    return root,BoundingBox(asset.min,asset.max)
end

return Family
