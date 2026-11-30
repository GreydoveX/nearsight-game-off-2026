-- Audio owns voices and mix state only; it never writes gameplay or saves.
local Assets=require("NearSightAudioAssets")
---@class NearSightFeedback
---@field root Node
---@field sounds table<string,Sound>
---@field pools table<string,table[]>
---@field channels table<string,table[]>
---@field defs table<string,table>
---@field counts table<string,number>
---@field duckMix number
local Feedback={}
Feedback.__index=Feedback
function Feedback.New(scene)
    local self=setmetatable({},Feedback) self:init(scene) return self
end
function Feedback:init(scene)
    self.root=scene:CreateChild("NearSightAudio")
    self.sounds,self.last,self.variants,self.counts,self.history={},{},{},{},{}
    self.defs=Assets self.time,self.uiTime,self.clarity,self.duck,self.duckMix=0,0,75,0,1
    self.bgmVolume,self.sfxVolume=1,1
    self.muted,self.paused,self.lost,self.disposed=false,false,false,false
    self.pending=0 self.sceneSerial=0 self.menuDelay=0
    self.pools={world={},ui={}} self.channels={music={},ambient={},motion={},flowers={}}
    for name,pool in pairs(self.pools) do
        for i=1,(name=="ui" and 2 or 4) do
            local source=self.root:CreateChild(name..i):CreateComponent("SoundSource")
            source.soundType=name=="ui" and SOUND_VOICE or SOUND_EFFECT
            pool[i]={source=source,priority=9}
        end
    end
    for name,list in pairs(self.channels) do
        for i=1,2 do
            local source=self.root:CreateChild(name..i):CreateComponent("SoundSource")
            source.soundType=name=="music" and SOUND_MUSIC or (name=="ambient" and SOUND_AMBIENT or SOUND_EFFECT)
            list[i]={source=source,id="",level=0,target=0}
        end
    end
    for _,def in pairs(Assets) do
        for _,path in ipairs(def.files) do
            self.pending=self.pending+1
            cache:GetResourceAsync("Sound",path,function(resource)
                if self.disposed then return end
                self.pending=self.pending-1
                if resource then
                    local sound=resource --[[@as Sound]]
                    sound.looped=def.loop==true self.sounds[path]=sound
                else print("[NearSightAudio] LOAD FAILED "..path) end
            end)
        end
    end
end
function Feedback:Play(id)
    local def=self.defs[id]
    if not def or self.disposed or self.muted or self.lost or (self.paused and def.bus~="ui") then return false end
    local clock=def.bus=="ui" and self.uiTime or self.time
    if clock-(self.last[id] or -100)<(def.cooldown or .15) then return false end
    local index=(self.variants[id] or 0)%#def.files+1
    local sound=self.sounds[def.files[index]]
    if not sound then return false end -- Never queue stale actions or consume their cooldown.
    local pool=self.pools[def.bus=="ui" and "ui" or "world"]
    local voice=nil --[[@as table?]]
    for _,v in ipairs(pool) do if not v.source.playing then voice=v break end end
    if not voice then
        for _,v in ipairs(pool) do
            if v.priority>(def.priority or 2) and (not voice or v.priority>voice.priority) then voice=v end
        end
    end
    if not voice then return false end
    voice.priority=def.priority or 2
    local pitch=def.pitch and (index%3-1)*.012+1 or 1
    voice.source:Play(sound,sound:GetFrequency()*pitch,(def.gain or .5)*self.sfxVolume)
    self.variants[id],self.last[id]=index,clock
    self.counts[id]=(self.counts[id] or 0)+1
    if _G.NearSightQA then
        self.history[#self.history+1]={id=id,time=self.time,scene=self.sceneSerial}
        if #self.history>400 then table.remove(self.history,1) end
    end
    if voice.priority<=1 and def.bus~="ui" then self.duck=.7 end
    return true
end
function Feedback:Channel(name,id)
    local list=self.channels[name] local def=self.defs[id]
    if id~="" and (not def or not self.sounds[def.files[1]]) then return false end
    for _,v in ipairs(list) do
        if v.id==id and id~="" and (v.source.playing or not def.loop) then
            v.target=1
            for _,other in ipairs(list) do if other~=v then other.target=0 end end
            return true
        end
    end
    for _,v in ipairs(list) do v.target=0 end
    if id=="" then return true end
    local voice=list[1].level<=list[2].level and list[1] or list[2]
    voice.source:Stop() voice.source:Play(self.sounds[def.files[1]],0,0)
    voice.id,voice.level,voice.target=id,0,1 return true
end
function Feedback:Scene(level)
    self.sceneSerial=self.sceneSerial+1
    for _,pool in pairs(self.pools) do for _,v in ipairs(pool) do v.source:Stop() end end
    for _,name in ipairs({"motion","flowers"}) do
        for _,v in ipairs(self.channels[name]) do v.source:Stop() v.id,v.level,v.target="",0,0 end
    end
    self.desiredMusic=({[0]="music_sea",[1]="music_sea",[2]="music_forest",[3]="music_tavern",
        [4]="music_harbor",[5]="music_pond",[6]="music_cat",[7]="music_pond",[8]="music_painting",[9]="music_garden"})[level]
    self.desiredAmbient=({[0]="amb_sea",[1]="amb_sea",[2]="amb_wind",[3]="amb_wind",[4]="amb_sea",
        [5]="amb_wind",[6]="amb_pond",[7]="amb_pond",[8]="amb_wind",[9]="amb_wind"})[level]
    self.menuDelay=(level==0 and self.ending) and 2.5 or 0
    self.ending=false self.focusPending=nil self.last={}
end
function Feedback:BeginEnding()
    -- Continuing a completed save may enter the ending again before its tail fades.
    for _,v in ipairs(self.channels.music) do
        if v.id=="music_ending" then v.source:StopImmediate() v.id,v.level,v.target="",0,0 end
    end
    self.ending=true self.desiredMusic="music_ending" self.desiredAmbient="amb_sea"
    self:Channel("motion","") self:Channel("flowers","") self:Play("ending_glass_sea")
end
function Feedback:Focus(value,released)
    self.focusPending={value=value,wait=0,released=released==true}
end
function Feedback:CancelFocus(value) self.clarity=value self.focusPending=nil end
function Feedback:SetMuted(muted)
    self.muted=muted==true audio:SetMasterGain(SOUND_MASTER,self.muted and 0 or 1)
end
-- 背景音乐与音效分轨音量：0-1，配合静音总开关使用。
function Feedback:SetVolumes(bgm,sfx)
    self.bgmVolume=math.max(0,math.min(1,bgm or 1))
    self.sfxVolume=math.max(0,math.min(1,sfx or 1))
    self:_RefreshChannelGains()
end
function Feedback:_RefreshChannelGains()
    for name,list in pairs(self.channels) do
        local factor=name=="music" and self.bgmVolume or self.sfxVolume
        for _,v in ipairs(list) do
            local def=v.id~="" and self.defs[v.id]
            if def and v.source.playing then
                local detail=name=="ambient" and (.78+.22*self.clarity/100) or 1
                local duck=name=="music" and self.duckMix or 1
                v.source.gain=math.sin(v.level*math.pi*.5)*(def.gain or .4)*detail*duck*factor
            end
        end
    end
end
function Feedback:SetPaused(paused,lost)
    paused,lost=paused==true,lost==true
    if self.paused~=paused then
        for _,kind in ipairs({SOUND_MUSIC,SOUND_AMBIENT,SOUND_EFFECT}) do
            if paused then audio:PauseSoundType(kind) else audio:ResumeSoundType(kind) end
        end
    end
    if self.lost~=lost then
        if lost then audio:PauseSoundType(SOUND_VOICE) else audio:ResumeSoundType(SOUND_VOICE) end
    end
    self.paused,self.lost=paused,lost
end
function Feedback:Update(dt)
    if self.disposed or self.paused then return end
    self.time=self.time+dt self.duck=math.max(0,self.duck-dt)
    local duckTarget=self.duck>0 and .78 or 1.0
    self.duckMix=self.duckMix+(duckTarget-self.duckMix)*(1-math.exp(-dt/(self.duck>0 and .15 or .6)))
    if self.focusPending then
        local pending=self.focusPending pending.wait=pending.wait+dt
        if pending.released and pending.wait>=.15 then self:Play("focus_step") self.focusPending=nil end
    end
    self.menuDelay=math.max(0,self.menuDelay-dt)
    if self.menuDelay==0 then self:Channel("music",self.desiredMusic or "music_sea") end
    self:Channel("ambient",self.desiredAmbient or "amb_sea")
    for name,list in pairs(self.channels) do
        local speed=(name=="music" or name=="ambient") and .5 or 7
        for _,v in ipairs(list) do
            local def=self.defs[v.id]
            if def then
                local delta=math.max(-dt*speed,math.min(dt*speed,v.target-v.level))
                v.level=math.max(0,math.min(1,v.level+delta))
                local detail=name=="ambient" and (.78+.22*self.clarity/100) or 1
                local duck=name=="music" and self.duckMix or 1
                v.source.gain=math.sin(v.level*math.pi*.5)*(def.gain or .4)*detail*duck
                if v.target==0 and v.level==0 then v.source:Stop() v.id="" end
            end
        end
    end
end
function Feedback:Dispose()
    self.disposed=true self:SetPaused(false,false)
    for _,pool in pairs(self.pools) do for _,v in ipairs(pool) do v.source:StopImmediate() end end
    for _,pool in pairs(self.channels) do for _,v in ipairs(pool) do v.source:StopImmediate() end end
    self.root:Remove()
end
return Feedback
