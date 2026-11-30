-- 使用 -demo-qa 验证主界面点击主角冒出开场独白气泡。
local a=_G.NearSightQA.api
local UI=require("urhox-libs/UI")
local function heroPoint()
    local p=a.world.camera:WorldToScreenPoint(a.world:GetPlayerPosition()+Vector3(0,1.8,0))
    local scale=UI.GetScale()
    return p.x*graphics:GetWidth()/scale,p.y*graphics:GetHeight()/scale
end
local function bubbleText()
    local parts={}
    for _,line in ipairs(a.hud.dialogueRoot.wordLines) do parts[#parts+1]=line:GetText() end
    return table.concat(parts)
end
V.atFrame(2,function()
    a.enter(1,false)
    a.clarity(100,true)
    a.game.stable=1 a.game.released=true a.game.pointerDown=false
    local x,y=heroPoint()
    a.click(x,y)
    V.assert(a.game.speaker=="voyagerDream" and a.game.card=="dialogue","点击主角冒出独白气泡")
end)
V.atFrame(15,function()
    V.assert(bubbleText():find("这是在哪里",1,true)~=nil,"第一句：这是在哪里？")
    local x,y=heroPoint()
    a.click(x,y)
end)
V.atFrame(30,function()
    V.assert(bubbleText():find("很长的梦",1,true)~=nil,"第二句：很长的梦")
    local x,y=heroPoint()
    a.click(x,y)
end)
V.atFrame(45,function()
    V.assert(bubbleText():find("寻找什么",1,true)~=nil,"第三句：寻找什么")
    local x,y=heroPoint()
    a.click(x,y)
end)
V.atFrame(60,function()
    V.assert(bubbleText():find("这是在哪里",1,true)~=nil,"继续点击循环回第一句")
    a.hideCard()
    a.state:Level(1).mapOpened=true
    a.clarity(100,true)
    a.game.stable=1 a.game.released=true a.game.pointerDown=false
    local x,y=heroPoint()
    a.click(x,y)
    V.assert(a.game.card~="dialogue" or a.game.speaker~="voyagerDream","解锁地图后点击主角不再冒独白")
    print("[开场独白] 点击主角循环三句与解锁后行为检查完成")
end)
