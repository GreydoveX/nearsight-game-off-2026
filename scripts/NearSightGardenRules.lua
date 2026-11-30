-- Pure rules for the garden journey. Timers advance only after a released, stable gesture.
local R={MAX_CYCLES=3,EASEL_TARGET_SLOT=4,EASEL_TARGET_TURN=0}
local function number(v,fallback)
    local n=tonumber(v) if not n or n~=n or math.abs(n)==math.huge then return fallback end return n
end
function R.Low(c) return c==0 or c==25 end
function R.Lilies(c,stable) return R.Low(c) and stable end
function R.Portal(f,c,stable) return f.easelSlot==4 and (f.easelTurn or 1)%4==0 and R.Low(c) and stable end
function R.Map(f,c,zoom,stable) return (f.flowerCycles or 0)>=3 and c==25 and zoom<=.90 and stable end
function R.Repair(f)
    f.easelSlot=math.max(1,math.min(4,math.floor(number(f.easelSlot,1))))
    f.easelTurn=math.floor(number(f.easelTurn,1))%4
    f.flowerCycles=math.max(0,math.min(3,math.floor(number(f.flowerCycles,0))))
    f.flowerHealth=math.max(0,math.min(1,number(f.flowerHealth,1)))
    if f.glassPresent==nil then f.glassPresent=true end
    f.flowerWilted=f.flowerWilted==true
end
function R.Grow(f,c,dt,stable)
    if not stable then return false end
    local changed=false
    -- Keep the legacy field for saved flower-cycle progress. It describes the
    -- held focus phase only; it never removes or changes physical glass now.
    local focusClear=f.glassPresent
    if R.Low(c) then focusClear=false elseif c>=75 then focusClear=true end
    if focusClear~=f.glassPresent then f.glassPresent=focusClear changed=true end
    if not f.greenhouseEntered or c==50 or f.flowerCycles>=3 then return changed end
    if focusClear then
        f.flowerHealth=math.min(1,(f.flowerHealth or 1)+dt/3)
        if f.flowerHealth>=1 and f.flowerWilted then
            f.flowerCycles=f.flowerCycles+1 f.flowerWilted=false changed=true
        end
    else
        f.flowerHealth=math.max(0,(f.flowerHealth or 1)-dt/2.2)
        if f.flowerHealth<=0 and not f.flowerWilted then f.flowerWilted=true changed=true end
    end
    return changed
end
return R
