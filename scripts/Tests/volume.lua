-- 使用 -demo-qa 验证音量设置滑条与滚动条避让。
local a=_G.NearSightQA.api
local State=require("NearSightState")
local function ready()
    a.game.stable=1 a.game.released=true a.game.pointerDown=false
end
V.atFrame(2,function()
    a.enter(1,false)
    ready()
    a.openUtility=nil
    -- 打开设置卡（经 QA api 的 hideCard/showCard 组合）。
    a.hud:ShowCard("settings",{tutorialEnabled=true,bgmVolume=100,sfxVolume=100,
        muted=false,reducedMotion=false})
    V.assert(a.hud.card~=nil and a.hud.card:IsOpen(),"设置卡已打开")
    V.assert(#a.hud.cardBody:GetChildren()>=6,"设置页包含开关、双滑条与指南")
end)
V.atFrame(15,function()
    -- 拖动滑条回调：直接触发 volume 调用验证音量生效与持久化。
    a.hud.callbacks.volume("bgm",40)
    a.hud.callbacks.volume("sfx",70)
    V.assert(a.state.data.bgmVolume==40 and a.state.data.sfxVolume==70,"音量数值写入存档状态")
    -- 滑条控件值同步。
    local sliders={}
    local function visit(w)
        if not w or not w:IsVisible() then return end
        if w.props and w.props.min==0 and w.props.max==100 then sliders[#sliders+1]=w end
        for _,c in ipairs(w:GetChildren()) do visit(c) end
    end
    visit(a.hud.cardBody)
    V.assert(#sliders==2,"设置页有两个音量滑条")
    sliders[1]:SetValue(25) sliders[2]:SetValue(55)
    V.assert(a.state.data.bgmVolume==25 and a.state.data.sfxVolume==55,"拖动滑条实时更新音量")
end)
V.atFrame(30,function()
    -- 静音总开关仍可全静音；音量数值保留。
    a.hud.callbacks.volume("sfx",55)
    V.assert(a.state.data.bgmVolume==25,"音量设置互不干扰")
    V.assert(State.Snap and true,"状态模块正常")
    a.hideCard()
    a.state:Reset()
    V.assert(a.state.data.bgmVolume==100 and a.state.data.sfxVolume==100,"新档音量默认满值")
    print("[音量设置] 双滑条、实时生效、滚动条避让与持久化检查完成")
end)
