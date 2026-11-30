-- Native, standalone clips; distance drives the gait while World owns collision and motion.
---@class NearSightLocomotion
---@field player Node
---@field model AnimatedModel
---@field stand AnimationState
---@field walk AnimationState
---@field hold AnimationState
---@field unlock AnimationState
---@field moving boolean
---@field idleTime number
---@field holdWeight number
---@field holding boolean
---@field actionTime number
---@field weight number
---@field distance number
local Locomotion = {}
Locomotion.__index = Locomotion
---@param player Node
---@return NearSightLocomotion
function Locomotion.New(player)
    local self = setmetatable({}, Locomotion)
    self.player = player
    self.model = player:GetChild("TravellerModel"):GetComponent("AnimatedModel")
    self.stand = self.model:AddAnimationState(cache:GetResource("Animation", "Animations/Traveller/TravellerStand.ani"))
    self.walk = self.model:AddAnimationState(cache:GetResource("Animation", "Animations/Traveller/TravellerWalk.ani"))
    self.hold = self.model:AddAnimationState(cache:GetResource("Animation", "Animations/Traveller/TravellerHold.ani"))
    self.unlock = self.model:AddAnimationState(cache:GetResource("Animation", "Animations/Traveller/TravellerUnlock.ani"))
    self.stand:SetLooped(true) self.stand:SetWeight(1) self.stand:SetLayer(0)
    self.walk:SetLooped(true) self.walk:SetWeight(0) self.walk:SetLayer(1)
    self.hold:SetLooped(true) self.hold:SetWeight(0) self.hold:SetLayer(3)
    self.unlock:SetLooped(false) self.unlock:SetWeight(0) self.unlock:SetLayer(4)
    self.holdWeight,self.holding,self.actionTime=0,false,-1
    self.moving,self.idleTime=false,0.0
    self.weight, self.distance = 0, 0
    self.footPhase,self.footfalls=0.0,0.0
    return self
end
function Locomotion:Moved(distance)
    self.distance = self.distance + math.max(0, distance)
end
function Locomotion:SetHolding(holding) self.holding=holding end
function Locomotion:IsHoldingReady()
    return self.holding and not self.moving and self.distance<=.00001
        and self.idleTime>=.18 and self.weight<.01 and self.holdWeight>=.99 and self.actionTime<0
end
function Locomotion:Unlock()
    self.actionTime=0 self.unlock:SetTime(0) self.unlock:SetWeight(1)
end
function Locomotion:Update(dt)
    dt=math.max(0,dt)
    local moving = self.distance > .00001
    self.moving=moving
    self.idleTime=moving and 0 or self.idleTime+dt
    if moving then
        local stride=.52*self.model.node.worldScale.x
        local phase=self.footPhase+self.distance/stride*2
        self.footfalls=self.footfalls+math.floor(phase)-math.floor(self.footPhase)
        self.footPhase=phase
        self.walk:AddTime(self.distance / stride * self.walk.length)
    end
    local target = moving and 1 or 0
    self.weight = self.weight + (target-self.weight)*(1-math.exp(-math.max(0,dt)/(moving and .065 or .085)))
    if self.weight < .001 then self.weight = 0 end
    self.walk:SetWeight(self.weight)
    -- 行走时释放双臂；停稳后才重新读图，避免路径点的一帧停顿反复举手。
    local targetHold=self.holding and self.idleTime>=.18 and self.weight<.01 and self.actionTime<0 and 1 or 0
    local holdBlend=targetHold==0 and .04 or .10
    self.holdWeight=self.holdWeight+(targetHold-self.holdWeight)*(1-math.exp(-dt/holdBlend))
    if math.abs(targetHold-self.holdWeight)<.001 then self.holdWeight=targetHold end
    self.hold:SetWeight(self.holdWeight)
    if self.actionTime>=0 then
        self.actionTime=self.actionTime+dt
        self.unlock:SetTime(math.min(self.unlock.length,self.actionTime))
        if self.actionTime>=self.unlock.length then self.actionTime=-1 self.unlock:SetWeight(0) end
    end
    -- Stand/walk clips restore every helper themselves. A permanent rest overlay
    -- on a higher layer was suppressing the visible walking pose.
    self.distance = 0
end
return Locomotion
