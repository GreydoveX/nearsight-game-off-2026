-- Observe animation progress for foley; never drive game state from audio.
---@class NearSightAudioEvents
---@field audio NearSightFeedback
local Events={}
Events.__index=Events
-- Paw landings from v043's authored stair-contact plan (seconds in CatJourney).
-- Near-simultaneous paws share the short voice cooldown.
local catLandings={4.8997,5.0657,5.1417,5.1708,5.4104,5.8397,5.9527,6.1472,6.1882,
    6.3999,6.5382,6.6175,6.925,7.1777,7.316,7.3953,7.7028,7.9554,8.0938,8.173,
    8.4805,8.7332,8.8715,8.9508,9.2583,9.511,9.6493,9.6703,9.9778,10.2304,
    10.3688,10.4091,10.5611,11.0247,11.2879,11.3639,11.393}
function Events.New(audioManager)
    local self=setmetatable({},Events) self.audio=audioManager
    self.previousBusy="" self.previousTime=0 self.lastFoot=0 self.previousHealth=1 self.linked=false
    return self
end
function Events:Reset(game,world,state)
    self.previousBusy=game.busy self.previousTime=game.actionTime
    self.lastFoot=world.locomotion and world.locomotion.footfalls or 0
    self.previousHealth=game.level==9 and (state:Level(9).flowerHealth or 1) or 1
    self.linked=world.garden and world.garden.linked==true
end
local function surface(world)
    local p=world:GetPlayerPosition()
    local hits=world.scene:GetComponent("Octree"):Raycast(Ray(p+Vector3(0,.10,0),Vector3(0,-1,0)),RAY_TRIANGLE,.35,DRAWABLE_GEOMETRY)
    for _,hit in ipairs(hits) do
        if hit.drawable and hit.normal.y>.5 then
            local n=hit.drawable.node local ancestor=n local actor=false
            while ancestor do if ancestor==world.player then actor=true break end ancestor=ancestor.parent end
            if not actor then
                local model=n:GetComponent("StaticModel")
                if model then
                    local mat=model.material
                    for _,key in ipairs({"timber","timberHoney","timberLight","timberDark","paper","boatDeckIvory"}) do
                        if mat==world.materials[key] then return "foot_wood" end
                    end
                    for _,key in ipairs({"leaf","leafLight","leafDark"}) do
                        if mat==world.materials[key] then return "foot_grass" end
                    end
                end
                return "foot_stone"
            end
        end
    end
    return "foot_stone"
end
function Events:Update(dt,game,world,state)
    local a=self.audio
    a.clarity=a.clarity+(game.clarity-a.clarity)*(1-math.exp(-dt/.45))
    if game.level==3 then a.desiredAmbient=world:IsInsideTavern() and "amb_room" or "amb_wind" end
    local busy,t=game.busy,game.actionTime
    local old=self.previousBusy==busy and self.previousTime or 0
    if busy=="unlocking" and game.unlockStarted then
        if old<.55 and t>=.55 then a:Play("key_turn") end
        if old<1.03 and t>=1.03 then a:Play("door_wood") end
    elseif busy=="cat" then
        if old<12.6 and t>=12.6 then a:Play("cat_affection") end
        local pose=world.catPose
        if pose and pose.walk>.1 then
            local phase=math.floor(pose.phase/math.pi)
            if self.catPhase~=phase then a:Play("cat_paw") end
            self.catPhase=phase
        elseif t>=4.7 and t<11.7 then
            for _,contact in ipairs(catLandings) do
                if old<contact and t>=contact then a:Play("cat_paw") end
            end
        end
    end
    if busy~="cat" then self.catPhase=nil end
    a:Channel("motion",busy=="pushEasel" and t>.22 and "easel_slide" or "")
    if game.level==7 then
        local linked=world.garden.linked==true
        if linked and not self.linked then a:Play("lily_link") end
        self.linked=linked
    end
    if game.level==9 and not game.storyEnding then
        local health=state:Level(9).flowerHealth or 1
        local change=health-self.previousHealth
        a:Channel("flowers",change>.00001 and "flower_bloom" or (change<-.00001 and "flower_wilt" or ""))
        self.previousHealth=health
    else a:Channel("flowers","") end
    local count=world.locomotion and world.locomotion.footfalls or 0
    if count>self.lastFoot then a:Play(busy=="lilies" and "foot_lily" or surface(world)) end
    self.lastFoot=count self.previousBusy,self.previousTime=busy,t
end
return Events
