-- The reviewed four-legged cat uses its delivered skin and independent native clips.
-- World still owns paths, collision, inventory and story flags.
local Cat={JOURNEY_SECONDS=13.8}
local MODEL="model/10885e7f9c23401683c6b3471bb6ef3f/Meshes/rig-1-a6d2f5c6-0a0a-4e95-bed0-e216387e5eb2.mdl"
local FLOOR=.47948220394809077
local ORIGIN=Vector3(-.001974706244268279,FLOOR,-.009712232124042)
local CONTACT=Vector3(.22926333276495633,.36646648193421827,.1057061387985046)
local SCALE=1.06/(1.317618909360986-FLOOR)
local YAW=math.deg(math.atan(.5250951630526377,.851043518122736))-180
local CLIPS={
    {"Stand","Animations/Cat/CatStand.ani"},
    {"Idle","Animations/Cat/CatIdle.ani"},
    {"Walk","Animations/Cat/CatWalk.ani",true},
    {"Climb","Animations/Cat/CatClimb.ani",true},
    {"Eat","Animations/Cat/CatEat.ani"},
    {"Pet","Animations/Cat/CatPet.ani"},
}
-- 猫的绑定头骨自带约 3.5° 侧倾；行走与爬台阶克隆里逐帧左乘校正，其余动作保持原样。
local HEAD_CORRECTION=Quaternion(.999527458,.022155510,.020757429,-.004808699)
---@param path string
---@return Animation
local function levelHeadClip(path)
    local clip=cache:GetResource("Animation",path):Clone()
    local track=clip:GetTrack("bone_3")
    for i=0,track:GetNumKeyFrames()-1 do
        local key=track:GetKeyFrame(i)
        key.rotation=HEAD_CORRECTION*key.rotation
        track:SetKeyFrame(i,key)
    end
    return clip
end
---@class NearSightCatPose
---@field root Node
---@field visual Node
---@field model AnimatedModel
---@field head Node
---@field states table<string,AnimationState>
---@field walk number
---@field phase number
---@field settled number
---@field eat number
---@field climb number
---@field scale number
---@field stride number
---@field attachmentsReady boolean

---@param parent Node
---@return Node,NearSightCatPose
function Cat.New(parent)
    local root=parent:CreateChild("HarborCat")
    local visual=root:CreateChild("RiggedCatModel")
    visual:SetScale(SCALE)
    visual.rotation=Quaternion(0,YAW,0)
    visual.position=visual.rotation*(ORIGIN*(-SCALE))+Vector3(0,.001,0)
    local model=visual:CreateComponent("AnimatedModel")
    model.model=assert(cache:GetResource("Model",MODEL),"reviewed quadruped cat model missing")
    model.material=assert(cache:GetResource("Material","Materials/NearSightCat.xml"),"cat matte material missing")
    model.castShadows=true
    -- One scripted cat must keep its foot pose in the same frame as the path,
    -- including while the player briefly turns the camera away.
    model.animationLodBias=0
    model.updateInvisible=true
    local rig={root=root,visual=visual,model=model,states={},walk=0,phase=0,settled=0,eat=0,climb=-1,
        scale=SCALE,stride=.2833333333333334*SCALE,attachmentsReady=false}
    local platform=GetPlatform()
    local nativeClips=platform=="Android" or platform=="iOS"
    for layer,clip in ipairs(CLIPS) do
        local name,path,levelHead=clip[1],clip[2],clip[3]
        local animation=levelHead and not nativeClips and levelHeadClip(path) or cache:GetResource("Animation",path)
        local state=assert(model:AddAnimationState(animation),name.." cat clip missing")
        state:SetLooped(name~="Climb") state:SetLayer(layer-1) state:SetWeight(layer==1 and 1 or 0) state:SetTime(0)
        rig.states[name]=state
    end
    -- Resolve the actual skin's head, not the misleading unused Head_0 label.
    assert(model:GetSkeleton():GetBone("bone_3"),"reviewed skin head bone missing")
    rig.head=root:CreateChild("CatHeadAnchor")
    rig.head:CreateChild("PetContact")
    return root,rig
end
---@param rig NearSightCatPose
function Cat.Pose(rig,walk,phase,settled,eat)
    rig.walk=math.max(0,math.min(1,walk)) rig.phase=phase
    rig.settled=math.max(0,math.min(1,settled)) rig.eat=math.max(0,math.min(1,eat or 0))
end
---@param rig NearSightCatPose
function Cat.Update(rig,time,motion)
    local states=rig.states
    -- Maker may return a placeholder Animation before its native tracks arrive
    -- (53 generic tracks were observed before this cat's 21 tracks loaded).
    -- AnimationState keeps the initial bindings, so rebuild them once the real
    -- named tracks exist. A loaded resource/positive weight alone is not enough.
    for _,state in pairs(states) do
        if state.animation:GetTrack("tripo::Root") and state.animation:GetTrack("bone_3")
            and state:GetTrackIndex("tripo::Root")>=state.animation.numTracks then
            local skeleton=rig.model:GetSkeleton()
            state:SetStartBone(skeleton:GetBone("bone_3"))
            state:SetStartBone(skeleton:GetRootBone())
        end
    end
    states.Idle:SetWeight(1) states.Idle:SetTime(motion and time%states.Idle.length or 0)
    states.Walk:SetWeight(rig.walk)
    states.Walk:SetTime((rig.phase/(2*math.pi)%1)*states.Walk.length)
    states.Climb:SetWeight(rig.climb>=0 and 1 or 0)
    states.Climb:SetTime(math.max(0,rig.climb)*states.Climb.length)
    -- Eat is a brief blend toward the authored lowered-head pose, followed by
    -- the same blend back; the consumed fish never becomes a ground prop.
    states.Eat:SetWeight(rig.eat) states.Eat:SetTime(states.Eat.length*.5)
    states.Pet:SetWeight(rig.settled)
    states.Pet:SetTime(motion and time%states.Pet.length or states.Pet.length*.5)
end
---@param rig NearSightCatPose
function Cat.UpdateAttachments(rig)
    local bone=rig.model:GetSkeleton():GetBone("bone_3")
    if not bone then return end
    local crown=bone:GetFinalWorldTransform()*CONTACT
    -- A semantic crown anchor uses cat-forward axes for the keeper's palm.
    -- No arbitrary rig axis or extra model scale is applied to his hand.
    rig.head:SetWorldTransform(crown,rig.root.worldRotation,Vector3.ONE)
    rig.attachmentsReady=true
end
return Cat
