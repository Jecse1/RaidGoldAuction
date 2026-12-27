-- 레이드 안에서 공격대가 획득한 아이템을 기록한다.
local _, ns = ...

local function makePattern(fmt)
    if type(fmt) ~= "string" then return nil end
    fmt = fmt:gsub("%%%d%$([sd])", "%%%1")                     -- %1$s -> %s
    fmt = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")       -- 패턴 문자 무력화
    fmt = fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    return "^" .. fmt .. "$"
end

local patterns
local function getPatterns()
    if patterns then return patterns end
    patterns = {
        other = { makePattern(LOOT_ITEM_MULTIPLE), makePattern(LOOT_ITEM), makePattern(LOOT_ITEM_PUSHED_MULTIPLE), makePattern(LOOT_ITEM_PUSHED) },
        self = { makePattern(LOOT_ITEM_SELF_MULTIPLE), makePattern(LOOT_ITEM_SELF), makePattern(LOOT_ITEM_PUSHED_SELF_MULTIPLE), makePattern(LOOT_ITEM_PUSHED_SELF) },
    }
    return patterns
end

local LINK = "(|c.-|Hitem:.-|h%[.-%]|h|r)"

local lastBoss, lastBossAt

local function where()
    if lastBoss and (GetTime() - lastBossAt) < 180 then return lastBoss end
    local sub = GetSubZoneText and GetSubZoneText()
    if sub and sub ~= "" then return sub end
    return GetRealZoneText and GetRealZoneText() or nil
end

local function onLoot(text, arg2, _, _, arg5)
    if ns.isSecret(text) then return end
    local link = text:match(LINK)
    if not link then return end
    local inside = ns.InRecordedInstance()
    local session = ns.Live()
    -- 뽀각은 던전 밖에서 하기도 한다. 뽀각 대기 중인 아이템이 있으면 밖에서의 획득도 살펴본다.
    local pendingDE = session and #ns.PendingDE(session) > 0
    if not inside and not pendingDE then return end
    if not session then
        ns.CheckInstance()
        session = ns.Live()
        if not session then return end
    end

    local looter
    local pats = getPatterns()
    for i = 1, 4 do
        local pat = pats.other[i]
        if pat then
            local name = text:match(pat)
            if name and not name:find("|H", 1, true) then looter = name break end
        end
    end
    if not looter then
        for i = 1, 4 do
            local pat = pats.self[i]
            if pat and text:match(pat) then looter = ns.Me() break end
        end
    end
    -- 실제로 누군가 아이템을 획득했다는 문구일 때만 기록한다.
    -- 같은 채널로 오는 주사위 관련 문구(차비/입찰 선택, 굴림 결과, 주사위 승리 등)에도 아이템 링크가 들어 있어,
    -- 그것까지 기록하면 한 아이템이 사람 수만큼 중복 등록된다.
    if not looter then return end
    looter = ns.Short(looter) or looter
    local count = tonumber(text:match("|h|rx(%d+)")) or 1
    if pendingDE and ns.OnMaterialLoot(session, link, looter, count) then return end
    if not inside then return end
    ns.AddItem(session, link, looter, count, where(), false)
end

ns.On("CHAT_MSG_LOOT", onLoot)

ns.On("ENCOUNTER_END", function(_, name, _, _, success)
    if ns.isSecret(name) then return end
    if success == 1 or success == true then
        lastBoss, lastBossAt = name, GetTime()
        local session = ns.Live()
        if session and ns.InRecordedInstance() then
            ns.Log(session, "boss", nil, "우두머리 처치: " .. tostring(name))
        end
        -- 첫 우두머리를 잡으면 귀속이 생긴다. 잠시 뒤 귀속 번호를 조회한다.
        if RequestRaidInfo then C_Timer.After(3, function() pcall(RequestRaidInfo) end) end
    end
end)

ns.On("ENCOUNTER_START", function() ns.SniffGUID("boss1") end)
