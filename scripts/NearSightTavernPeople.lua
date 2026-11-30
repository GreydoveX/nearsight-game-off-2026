-- Town adults share a foot origin, a -Z forward axis and one face construction.
local P = {}

-- Eight broad faces give a readable cheek/front plane without a spherical nose
-- or a perfectly circular coat. Each ring is {y, halfWidth, halfDepth, zOffset}.
local SECTION = {{-.72,-1},{.72,-1},{1,-.62},{1,.62},{.72,1},{-.72,1},{-1,.62},{-1,-.62}}
local FACE_RINGS = {
    {1.16,.16,.16,-.015},{1.24,.29,.27,-.015},
    {1.43,.395,.335,-.015},{1.67,.385,.335,-.015},
    {1.82,.32,.28,0},{1.89,.20,.18,.01},
}
local function RingPoints(rings)
    local points = {}
    for _,r in ipairs(rings) do
        for _,s in ipairs(SECTION) do
            points[#points+1] = Vector3(s[1]*r[2],r[1],s[2]*r[3]+(r[4] or 0))
        end
    end
    return points
end
local function RingHull(rings)
    return ConvexGeometry(RingPoints(rings)):ToModel()
end

local function CutBoundary(points)
    table.sort(points,function(a,b) return a.x==b.x and a.z<b.z or a.x<b.x end)
    local function turn(a,b,c)
        return (b.x-a.x)*(c.z-a.z)-(b.z-a.z)*(c.x-a.x)
    end
    local lower,upper={},{}
    for _,point in ipairs(points) do
        while #lower>=2 and turn(lower[#lower-1],lower[#lower],point)<=1e-9 do table.remove(lower) end
        lower[#lower+1]=point
    end
    for i=#points,1,-1 do
        local point=points[i]
        while #upper>=2 and turn(upper[#upper-1],upper[#upper],point)<=1e-9 do table.remove(upper) end
        upper[#upper+1]=point
    end
    table.remove(lower) table.remove(upper)
    for _,point in ipairs(upper) do lower[#lower+1]=point end
    return lower
end

-- A cap is the expanded, actual face hull clipped above a sloping hairline.
-- Uniform expansion about an interior point contains every skin triangle,
-- including its interior. Clipping the same hull preserves that containment
-- above the hairline. Crown points may only extend the cap outwards.
-- Keep a single convex mesh: separate fringe faces previously cut through the
-- convex forehead even though the fringe's corner vertices lay outside it.
local function HairHull(base,zSlope,xSlope,crown)
    local scalp,distances,points,cut={},{},{},{}
    local center=Vector3(0,1.53,0)
    for i,point in ipairs(RingPoints(FACE_RINGS)) do
        local outer=center+(point-center)*1.055
        scalp[i]=outer
        local d=outer.y-base-zSlope*outer.z-xSlope*outer.x
        distances[i]=d
        if d>=0 then points[#points+1]=outer end
    end
    -- Every actual convex-hull edge is among these pairs. Other intersections
    -- lie inside the same cut polygon and cannot change its outer surface.
    -- This small, cached construction avoids assuming a particular diagonal
    -- in the nonplanar quads between successive face rings.
    for i=1,#scalp-1 do
        for j=i+1,#scalp do
            local a,b=distances[i],distances[j]
            if a*b<0 then
                cut[#cut+1]=scalp[i]+(scalp[j]-scalp[i])*(a/(a-b))
            end
        end
    end
    -- Retain only the cut polygon boundary, keeping the cached hull compact.
    for _,point in ipairs(CutBoundary(cut)) do points[#points+1]=point end
    for _,point in ipairs(crown) do points[#points+1]=point end
    -- ConvexGeometry owns outward winding and normals, as for the face itself.
    return ConvexGeometry(points):ToModel()
end

---@param art NearSightArt
local function Prepare(art)
    if art.models.tavernPeopleFace then return end
    art.models.tavernPeopleFace = RingHull(FACE_RINGS)
    art.models.tavernPeopleCoat = RingHull({
        {.51,.30,.215,0},{.58,.335,.235,0},{.86,.31,.225,0},
        {1.045,.325,.205,0},{1.13,.245,.155,0},{1.17,.15,.115,0},
    })
    art.models.tavernPeopleElderCoat = RingHull({
        {.51,.315,.225,0},{.60,.35,.25,0},{.88,.34,.25,-.015},
        {1.055,.315,.21,.005},{1.14,.235,.155,.005},{1.17,.15,.115,0},
    })
    art.models.tavernPeopleSleeve = RingHull({
        {-.50,.078,.092,-.02},{-.43,.09,.102,-.025},
        {-.22,.112,.12,0},{-.07,.125,.125,.01},{.045,.08,.085,.01},
    })
    art.models.tavernPeopleBoot = RingHull({
        {0,.12,.185,-.06},{.055,.13,.195,-.06},
        {.15,.12,.18,-.055},{.25,.095,.105,.005},
    })
    art.models.tavernPeopleHand = RingHull({
        {-.11,.045,.055,0},{-.06,.073,.067,-.01},
        {.065,.071,.065,0},{.115,.052,.048,.008},
    })
    art.models.tavernPeopleNose = ConvexGeometry({
        Vector3(-.055,1.50,-.342),Vector3(.055,1.50,-.342),
        Vector3(-.06,1.40,-.342),Vector3(.06,1.40,-.342),
        Vector3(-.045,1.425,-.405),Vector3(.045,1.425,-.405),
    }):ToModel()
    art.models.tavernPeopleHairA = HairHull(1.60,-.43,.09,{
        Vector3(-.18,1.99,.015),Vector3(.16,1.965,.06),
        Vector3(-.27,1.91,-.21),Vector3(.26,1.90,-.20),
    })
    art.models.tavernPeopleHairB = HairHull(1.64,-.48,0,{
        Vector3(-.14,1.97,.10),Vector3(.14,1.97,.10),Vector3(0,1.985,.22),
    })
    art.models.tavernPeopleMoustache = ConvexGeometry({
        Vector3(-.16,1.385,-.347),Vector3(.16,1.385,-.347),
        Vector3(-.12,1.345,-.354),Vector3(.12,1.345,-.354),
        Vector3(0,1.36,-.386),Vector3(0,1.405,-.366),
    }):ToModel()
    art.models.tavernPeopleCollar = ConvexGeometry({
        Vector3(-.14,1.16,-.105),Vector3(.14,1.16,-.105),
        Vector3(-.17,1.105,-.188),Vector3(.17,1.105,-.188),
        Vector3(0,1.01,-.226),Vector3(0,1.10,-.224),
    }):ToModel()
    art.models.tavernPeopleEye = SphereGeometry(.5,8,6):ToModel()
    local palette = {
        tavernPeopleSkin={.96,.76,.54}, tavernPeopleElderSkin={.89,.69,.48},
        tavernPeopleHair={.31,.225,.145},
        tavernPeopleGrey={.76,.73,.62}, tavernPeopleIvory={.91,.85,.70},
        tavernPeopleInk={.22,.18,.13}, tavernPeopleLeather={.37,.265,.17},
        tavernPeopleTrouser={.40,.355,.26}, tavernPeopleScarf={.76,.40,.245},
    }
    local technique=cache:GetResource("Technique","Techniques/PBR/PBRNoTexture.xml")
    for name,c in pairs(palette) do
        local material=Material:new()
        material:SetTechnique(0,technique)
        material:SetShaderParameter("MatDiffColor",Variant(Color(c[1],c[2],c[3],1)))
        material:SetShaderParameter("Roughness",Variant(.94))
        material:SetShaderParameter("Metallic",Variant(0))
        art.materials[name]=material
    end
end

local function Uniform(art,p,guard)
    local m=art.models
    if not m.uniformHair then
        m.uniformHair=HairHull(1.59,-.42,0,{})
        m.uniformBand=RingHull({{1.685,.410,.377,-.012},{1.76,.416,.38,-.012}})
        m.harborCrown=RingHull({{1.75,.419,.385,-.012},{1.86,.458,.398,-.015},
            {1.94,.414,.36,-.005},{1.98,.285,.25,.015}})
        m.harborPeak=ConvexGeometry({Vector3(-.33,1.72,-.22),Vector3(.33,1.72,-.22),
            Vector3(-.35,1.695,-.39),Vector3(.35,1.695,-.39),
            Vector3(-.22,1.674,-.48),Vector3(.22,1.674,-.48),Vector3(0,1.745,-.28)}):ToModel()
        m.guardCrown=RingHull({{1.75,.42,.385,-.012},{1.86,.434,.39,.012},
            {2.02,.355,.306,.035},{2.13,.15,.125,.08}})
        m.guardBrim=RingHull({{1.698,.477,.42,-.008},{1.735,.485,.43,-.008},
            {1.78,.415,.38,0}})
        m.guardCape=RingHull({{.91,.359,.248,0},{1.015,.374,.251,0},
            {1.11,.31,.20,0},{1.16,.17,.135,0}})
        m.petUpper=RingHull({{-.5,.36,.37,0},{-.29,.42,.45,0},
            {.26,.50,.50,0},{.5,.41,.39,0}})
        m.petFore=RingHull({{-.5,.37,.39,0},{-.32,.43,.47,0},
            {.26,.50,.50,0},{.5,.41,.42,0}})
    end
    local function part(name,mat,model)
        return art:Mesh(p,name,Vector3.ZERO,Vector3.ONE,mat,model)
    end
    part("CroppedHair","tavernPeopleHair","uniformHair")
    if guard then
        part("GuardCap","leafMid","guardCrown")
        part("GuardBrim","leafShade","guardBrim")
        part("ShoulderCape","leafMid","guardCape")
        art:Mesh(p,"CapeClasp",Vector3(0,1.025,-.247),Vector3(.11,.105,.036),"gold","octagon")
    else
        part("CapBand","teal","uniformBand")
        part("CapCrown","paper","harborCrown")
        part("CapPeak","tavernPeopleLeather","harborPeak")
        art:Mesh(p,"CapBadge",Vector3(0,1.845,-.403),Vector3(.112,.098,.045),"gold","facet")
    end
end

---@param art NearSightArt
---@param parent Node
---@param name string
---@param position Vector3
---@param coat string
---@return Node
function P.Build(art,parent,name,position,coat)
    Prepare(art)
    local p=parent:CreateChild(name)
    p.position=position
    local elder=name=="PatronB"
    local guard=name=="SolitaryGatekeeper"
    local clerk=name=="TicketClerk"
    local skin=elder and "tavernPeopleElderSkin" or "tavernPeopleSkin"
    local function mesh(part,pos,size,material,model)
        return art:Mesh(p,part,pos,size,material,model)
    end
    for _,s in ipairs({-1,1}) do
        mesh("Trouser",Vector3(s*.145,.355,.015),Vector3(.22,.43,.235),"tavernPeopleTrouser","octagon")
        mesh("Boot",Vector3(s*.145,0,0),Vector3.ONE,"tavernPeopleLeather","tavernPeopleBoot")
        -- Sleeve shoulders overlap the torso's actual side plane. The cuffs
        -- enter the palms, rather than joining at bounding-box corners only.
        if guard then
            local arm=p:CreateChild(s==1 and "RightArm" or "LeftArm")
            if s==1 then
                arm.position=Vector3(.30,1.03,0) -- pivot for the two-link petting arm
            else
                arm.position=Vector3(-.30,1.105,0)
                arm.rotation=Quaternion(0,0,-17)
                art:Mesh(arm,"Sleeve",Vector3.ZERO,Vector3.ONE,coat,"tavernPeopleSleeve")
                art:Mesh(arm,"Hand",Vector3(0,-.545,-.025),Vector3.ONE,skin,"tavernPeopleHand")
            end
        else
            mesh("Sleeve",Vector3(s*.30,1.105,0),Vector3.ONE,coat,"tavernPeopleSleeve")
            mesh("Hand",Vector3(s*.30,.56,-.025),Vector3.ONE,skin,"tavernPeopleHand")
        end
    end
    mesh("TailoredCoat",Vector3.ZERO,Vector3.ONE,coat,
        elder and "tavernPeopleElderCoat" or "tavernPeopleCoat")
    mesh("Neck",Vector3(0,1.18,.005),Vector3(.19,.26,.19),skin,"octagon")
    mesh("Face",Vector3.ZERO,Vector3.ONE,skin,"tavernPeopleFace")
    if guard or clerk then
        Uniform(art,p,guard)
    else
        mesh("Hair",Vector3.ZERO,Vector3.ONE,elder and "tavernPeopleGrey" or "tavernPeopleHair",
            elder and "tavernPeopleHairB" or "tavernPeopleHairA")
    end
    if elder then
        mesh("Moustache",Vector3.ZERO,Vector3.ONE,"tavernPeopleIvory","tavernPeopleMoustache")
    end
    mesh("Nose",Vector3.ZERO,Vector3.ONE,skin,"tavernPeopleNose")
    for _,s in ipairs({-1,1}) do
        mesh("Ear",Vector3(s*.385,1.47,.015),Vector3(.11,.19,.16),skin,"facet")
        mesh("Eye",Vector3(s*.145,1.535,-.353),Vector3(.044,.064,.024),"tavernPeopleInk","tavernPeopleEye")
    end
    if not guard then
        mesh("FoldedCollar",Vector3.ZERO,Vector3.ONE,(elder or clerk) and "tavernPeopleIvory" or "tavernPeopleScarf","tavernPeopleCollar")
    end
    -- One substantial fastening keeps the torso legible at the gameplay zoom.
    mesh("CoatFastener",Vector3(0,.85,-.231),Vector3(.055,.055,.032),"tavernPeopleLeather","facet")
    return p
end

return P
