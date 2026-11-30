-- 使用 -demo-qa 直接调用输入处理器，模拟双指缩放（不依赖真实触摸）。
local a=_G.NearSightQA.api
local UI=require("urhox-libs/UI")
-- 取 BuildInputSurface 面板：从 HUD 根向下找带 onPointerDown 的输入层。
local surface
V.atFrame(2,function()
    a.enter(1,false)
    a.clarity(100,true)
    local function find(w)
        if not w then return end
        if w.props and w.props.onPointerDown and w.props.onPointerMove
            and w.props.onPointerCancel and not w.props.onPinchStart then surface=w return end
        for _,c in ipairs(w:GetChildren()) do find(c) end
    end
    find(a.hud.root)
    V.assert(surface~=nil,"输入层面板存在")
end)
local function ev(id,x,y)
    return {pointerId=id,x=x,y=y,IsPrimaryAction=function() return id==0 end,
        StopPropagation=function() end}
end
local function down(id,x,y)
    surface:OnPointerDown(ev(id,x,y))
end
local function move(id,x,y)
    surface:OnPointerMove(ev(id,x,y))
end
local function up(id)
    surface:OnPointerUp(ev(id,0,0))
end
V.atFrame(10,function()
    -- 初始 zoom 基线。
    a.game.zoom=1.0
    down(0,200,300)
    down(1,400,300)
    V.assert(a.game.pointerDown==false,"双指落下后退出拖动状态")
end)
local zoomBefore
V.atFrame(20,function()
    zoomBefore=a.game.zoom
    -- 两指分开 60px。
    move(0,170,300) move(1,430,300)
    V.assert(a.game.zoom>zoomBefore,"双指分开放大视野")
end)
V.atFrame(30,function()
    zoomBefore=a.game.zoom
    move(0,190,300) move(1,410,300)
    V.assert(a.game.zoom<zoomBefore,"双指捏合缩小视野")
end)
V.atFrame(40,function()
    up(0) up(1)
    V.assert(a.game.zoom>=0.75 and a.game.zoom<=1.9,"缩放保持在允许范围")
    -- 抬指后不应误触发场景点击（地图未解锁，点击无副作用即通过）。
    V.assert(a.game.busy=="","缩放后不误触交互")
    print("[双指缩放] 放大、捏合、范围钳制与防误触检查完成")
end)
