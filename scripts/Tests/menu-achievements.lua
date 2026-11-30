-- 使用 -demo-qa 验证成就屏蔽后的标题菜单。
local a=_G.NearSightQA.api
V.atFrame(2,function()
    V.assert(#a.hud.menuButtons==4,"标题菜单只有四项")
    local titles={}
    for _,b in ipairs(a.hud.menuButtons) do titles[#titles+1]=b.props.text end
    V.assert(table.concat(titles,"|")=="往下调|再往下调|开始游戏|继续游戏","菜单项顺序正确")
    a.menu(3,true) a.menuActivate(3)
    V.assert(a.game.card=="confirm" or a.game.busy=="sailing","开始游戏入口正常（有存档弹确认，无存档直接出发）")
end)
V.atFrame(12,function()
    V.assert(a.state.achievements and next(a.state.achievements)==nil,"不再解锁里程碑")
    a.hideCard()
    a.enter(0,false)
    a.menu(2,true)
    V.assert(a.game.clarity==50,"轮盘第二档调焦不变")
    a.menu(4,true)
    V.assert(a.game.clarity==0,"第四档为继续游戏且可选中")
end)
