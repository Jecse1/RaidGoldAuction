-- 저장 데이터, 레이드(세션) 관리, 채팅 송수신, 경매 실행
local ADDON, ns = ...
local Ledger = ns.Ledger

ns.defaults = {
    start = 50,          -- 시작가(골드)
    inc = 10,            -- 최소 인상폭(골드)
    step = 10,           -- 인정하는 금액 단위(골드). 10 또는 5만 가능 (1골 단위는 받지 않는다)
    roundDown = false,   -- 단위에 안 맞는 금액을 내림해서 인정 (꺼짐: 무효)
    pre = 5,             -- 시작 예고 시간(초)
    wait = 5,            -- 최고가 후 대기 시간(초)
    count = 5,           -- 종료 카운트(초)
    nobid = 20,          -- 무입찰 유찰 시간(초)
    autoNext = false,    -- 낙찰 후 다음 아이템 자동 진행
    announceBids = true, -- 유효 입찰마다 최고가 알림
    raidWarning = true,  -- 주요 공지를 공격대 경보(화면 중앙)로도 알림
    autoFill = true,     -- 거래창을 열면 줄 금액(분배금, 초과분 반환)을 자동 입력
    chatAll = false,     -- 레이드 전체 시간의 채팅 저장 (꺼짐: 경매 구간만)
    minQuality = 4,      -- 경매 대상 최소 등급 (4 = 영웅, 보라색)
    rollTime = 15,       -- 주사위 제한 시간(초)
    payMode = "party",   -- 분배 지급 방식: party | each
    recordParty = false, -- 5인 던전에서도 기록 (시험용)
    share = true,        -- 내가 공격대장/부공격대장이면 내 경매 화면을 같은 공격대의 설치자에게 공유
    shareRecv = true,    -- 진행자가 공유하는 화면을 받아서 보기 (보기 전용)
    minimapAngle = 215,
}

local function isSecret(v)
    return type(issecretvalue) == "function" and issecretvalue(v)
end
ns.isSecret = isSecret

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd24a[Raid Gold Auction]|r " .. tostring(msg))
end

function ns.Short(name)
    if not name or isSecret(name) then return nil end
    if Ambiguate then return Ambiguate(name, "short") end
    return (strsplit("-", name))
end

-- 포에버는 캐릭터 이름에 성이 붙는다 (예: "님아 에휴"). UnitName은 이름과 성을 따로 돌려주므로 합쳐서 쓴다.
-- 채팅과 공격대 명단에는 "이름 성" 전체가 나오기 때문에, 합치지 않으면 같은 사람을 다른 사람으로 본다.
function ns.UnitFull(unit)
    local ok, name, last = pcall(UnitName, unit)
    if not ok or not name or isSecret(name) or name == "" then return nil end
    if last and not isSecret(last) and last ~= "" and last ~= (GetRealmName and GetRealmName()) then
        return name .. " " .. last
    end
    return name
end

function ns.Me()
    return ns.UnitFull("player")
end

-- ---------------------------------------------------------------- 세션
function ns.Session(id)
    for _, s in ipairs(ns.db.sessions) do
        if s.id == id then return s end
    end
end

function ns.Live() return ns.db.live and ns.Session(ns.db.live) or nil end

function ns.View()
    if ns.viewId == "remote" and ns.Share and ns.Share.remote then return ns.Share.remote end
    local s = ns.viewId and ns.Session(ns.viewId)
    return s or ns.Live() or ns.db.sessions[#ns.db.sessions]
end

-- 채팅 한 줄을 기록에 남긴다.
function ns.Chat(session, name, text)
    session.chat[#session.chat + 1] = { t = time(), n = name, s = text, i = ns.auctionItem and ns.auctionItem.id or nil,
        q = Ledger.Seq(session) }
end

function ns.Log(session, kind, itemId, text)
    if not session then return end
    Ledger.Log(session, kind, itemId, text, time())
    session.last = time()
end

function ns.NewSession(name, mapID)
    local db = ns.db
    db.nextId = (db.nextId or 0) + 1
    local s = {
        id = db.nextId, name = name or "레이드", mapID = mapID, started = time(), last = time(), char = ns.Me(),
        items = {}, log = {}, chat = {}, trades = {}, anomalies = {},
    }
    db.sessions[#db.sessions + 1] = s
    db.live = s.id
    ns.viewId = s.id
    ns.Log(s, "session", nil, ("레이드 기록 시작: %s"):format(s.name))
    ns.Refresh()
    return s
end

-- 진행자가 직접 새 레이드를 시작할 때: 지금 있는 인스턴스 정보를 함께 적어 둔다.
function ns.NewSessionHere(name)
    local mapID, zoneName
    if ns.InRecordedInstance() then
        local n, _, _, _, _, _, _, id = GetInstanceInfo()
        zoneName, mapID = n, id
    end
    local s = ns.NewSession(name or zoneName or (GetRealZoneText and GetRealZoneText()) or "레이드", mapID)
    if mapID then s.zoneUID = ns.zoneUID end
    return s
end

function ns.DeleteSession(id)
    for i, s in ipairs(ns.db.sessions) do
        if s.id == id then
            table.remove(ns.db.sessions, i)
            if ns.db.live == id then ns.db.live = nil end
            if ns.viewId == id then ns.viewId = nil end
            break
        end
    end
    ns.Refresh()
end

-- 인스턴스 입장 시: 같은 던전의 최근 기록이 있으면 이어 쓰고, 없으면 새로 만든다.
local RESUME_WINDOW = 8 * 3600

function ns.InRecordedInstance()
    local inInstance, kind = IsInInstance()
    if not inInstance then return false end
    return kind == "raid" or (kind == "party" and ns.cfg.recordParty)
end

function ns.CheckInstance()
    if not ns.InRecordedInstance() then
        ns.zoneUID = nil
        return
    end
    local name, _, _, _, _, _, _, mapID = GetInstanceInfo()
    local live = ns.Live()
    local me = ns.Me()
    if RequestRaidInfo then pcall(RequestRaidInfo) end   -- 귀속 번호 조회 (결과는 UPDATE_INSTANCE_INFO로 온다)
    if live and live.mapID == mapID and live.char == me and (time() - (live.last or 0)) < RESUME_WINDOW then
        return
    end
    for i = #ns.db.sessions, 1, -1 do
        local s = ns.db.sessions[i]
        if s.mapID == mapID and s.char == me and (time() - (s.last or 0)) < RESUME_WINDOW then
            ns.db.live = s.id
            ns.Log(s, "session", nil, "재입장: 같은 레이드 기록을 이어 씁니다.")
            ns.Refresh()
            return
        end
    end
    ns.NewSession(name, mapID)
end

-- 인스턴스 안 몬스터의 GUID에 들어 있는 번호는 참고용으로만 적어 둔다.
-- (인스턴스가 비었다가 다시 열리면 번호가 바뀔 수 있어 레이드 구분에는 쓰지 않는다.)
function ns.SniffGUID(unit)
    if not ns.InRecordedInstance() then return end
    local ok, guid = pcall(UnitGUID, unit)
    if not ok or not guid or isSecret(guid) then return end
    local kind, _, _, _, zoneUID = strsplit("-", guid)
    if (kind ~= "Creature" and kind ~= "Vehicle") or not zoneUID then return end
    ns.zoneUID = zoneUID
    local live = ns.Live()
    if live and not live.zoneUID then live.zoneUID = zoneUID end
end

-- 귀속 번호(같은 주의 같은 공격대 던전이면 변하지 않는 번호)로 레이드를 구분한다.
-- 번호가 같으면 전멸 후 재입장이든 접속 종료 후 재접속이든 같은 레이드로 이어 쓴다.
function ns.CheckLockout()
    if not ns.InRecordedInstance() or not GetNumSavedInstances then return end
    local zoneName, _, _, _, _, _, _, mapID = GetInstanceInfo()
    local lockId
    for i = 1, GetNumSavedInstances() do
        local name, id, _, _, locked = GetSavedInstanceInfo(i)
        if name == zoneName and locked and id then lockId = id break end
    end
    if not lockId then return end
    local live = ns.Live()
    if live and live.mapID == mapID then
        if live.lockId == lockId then return end
        if not live.lockId then
            -- 방금 새로 만든 빈 기록인데 같은 귀속 번호의 예전 기록이 있으면(며칠에 걸친 레이드) 예전 기록으로 합친다.
            local empty = #live.items == 0 and #live.trades == 0 and not ns.auction
            for _, s in ipairs(ns.db.sessions) do
                if empty and s ~= live and s.mapID == mapID and s.lockId == lockId and s.char == ns.Me() then
                    ns.DeleteSession(live.id)
                    ns.db.live = s.id
                    ns.viewId = s.id
                    ns.Log(s, "session", nil, "같은 귀속 번호의 레이드 기록을 이어 씁니다.")
                    ns.Refresh()
                    return
                end
            end
            live.lockId = lockId
            return
        end
    end
    -- 지금 기록 중인 것과 귀속 번호가 다르다: 같은 번호의 기존 기록을 찾고, 없으면 새 레이드.
    for _, s in ipairs(ns.db.sessions) do
        if s.mapID == mapID and s.lockId == lockId and s.char == ns.Me() then
            if ns.db.live ~= s.id then
                ns.db.live = s.id
                ns.Log(s, "session", nil, "같은 귀속 번호의 레이드 기록을 이어 씁니다.")
                ns.Refresh()
            end
            return
        end
    end
    if ns.auction then return end
    local s = ns.NewSession(zoneName, mapID)
    s.lockId = lockId
end

-- ---------------------------------------------------------------- 채팅 송신
local echo = {}   -- 내가 보낸 문구가 다시 채팅으로 돌아올 때 입찰로 오인하지 않기 위한 목록

local function rawSend(text, channel)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    return pcall(send, text, channel)
end

function ns.Say(text, kind)
    if #text > 255 then text = text:sub(1, 255) end
    -- 모든 공지는 공격대 채팅(파티면 파티 채팅)으로 보내 채팅창에 남긴다.
    local channel
    if IsInRaid() then
        channel = "RAID"
    elseif IsInGroup() then
        channel = "PARTY"
    end
    local live = ns.Live()
    if live then ns.Chat(live, "[애드온]", text) end
    if not channel then
        ns.Print("|cff8fb8ff(혼자 시험 중)|r " .. text)
        return
    end
    echo[#echo + 1] = { text = text, t = GetTime() }
    local ok = rawSend(text, channel)
    if not ok then
        ns.Print("채팅 전송 실패: " .. text)
        echo[#echo] = nil
    end
    -- 경매 시작, 낙찰 같은 주요 공지는 설정에 따라 공격대 경보(화면 중앙)로도 한 번 더 알린다.
    if kind == "warn" and channel == "RAID" and ns.cfg.raidWarning
        and (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
        echo[#echo + 1] = { text = text, t = GetTime() }
        rawSend(text, "RAID_WARNING")
    end
    return ok and true or false
end

function ns.SayLines(lines, kind)
    for i, line in ipairs(lines) do
        C_Timer.After((i - 1) * 0.4, function() ns.Say(line, kind) end)
    end
end

local function consumeEcho(text)
    local now = GetTime()
    for i = #echo, 1, -1 do
        if now - echo[i].t > 15 then table.remove(echo, i) end
    end
    for i, e in ipairs(echo) do
        if e.text == text then
            table.remove(echo, i)
            return true
        end
    end
    return false
end

-- ---------------------------------------------------------------- 채팅 수신
function ns.OnGroupChat(text, sender, channel)
    if isSecret(text) or isSecret(sender) then return end
    local name = ns.Short(sender)
    if not name then return end
    local live = ns.Live()
    local a = ns.auction
    local mine = name == ns.Me()
    if mine and consumeEcho(text) then              -- 애드온이 보낸 공지/카운트가 서버를 거쳐 돌아온 것
        -- 마감 표시 "0"이 돌아왔으면, 그보다 먼저 도착한 입찰이 없었다는 뜻이므로 마감을 확정한다.
        if a and a.phase == "final" and text == ns.Auction.CLOSE_MARK and channel ~= "WARN" then
            a:ConfirmClose()
        end
        return
    end
    if live and (a or (ns.cfg.chatAll and ns.InRecordedInstance())) then
        ns.Chat(live, name, text)
    end
    if a and channel ~= "WARN" then
        a:OnChat(name, text, GetTime())
    end
end

-- ---------------------------------------------------------------- 경매 실행
function ns.Roster()
    local list = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, _, group = GetRaidRosterInfo(i)
            if name then list[#list + 1] = { name = ns.Short(name) or name, group = group or 1 } end
        end
    else
        list[1] = { name = ns.Me(), group = 1 }
        for i = 1, 4 do
            local n = ns.UnitFull("party" .. i)
            if n then list[#list + 1] = { name = n, group = 1 } end
        end
    end
    return list
end

-- 이름 -> 직업 색. 공격대에서 본 적 있는 사람만 알 수 있어, 본 직업은 저장해 둔다.
local classSeen = 0
local function scanClasses()
    if GetTime() - classSeen < 2 then return end
    classSeen = GetTime()
    local known = ns.db.classes
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, _, _, _, _, file = GetRaidRosterInfo(i)
            if name and file then known[ns.Short(name) or name] = file end
        end
    else
        for _, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
            local name = ns.UnitFull(unit)
            local _, file = UnitClass(unit)
            if name and file then known[name] = file end
        end
    end
end

function ns.ClassColor(name)
    if not name or not ns.db then return nil end
    if not ns.db.classes[name] then scanClasses() end
    local file = ns.db.classes[name]
    local c = file and RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
    if c then return c.r, c.g, c.b end
    return nil
end

function ns.NextWaiting(session)
    for _, it in ipairs(session.items) do
        if it.auc and it.status == "wait" then return it end
    end
end

-- 낙찰로 끝난 경매를 다시 열 수 있는지: 아직 대금을 받지 않았고 아이템도 건네지 않은 낙찰만 가능하다.
-- (묶음 경매로 낙찰된 것은 여러 줄이 얽혀 있어 재개하지 않는다.)
function ns.CanResume(item)
    return item and item.status == "sold" and (item.paid or 0) == 0 and not item.delivered and not ns.auction
        and (item.bundle or 1) <= 1
end

function ns.ResumeAuction(item)
    if not ns.CanResume(item) then return false end
    return ns.StartAuction(item, item.start, item.inc, true)
end

-- 같은 아이템 중 지금 경매할 수 있는(대기·유찰) 줄들. 선택한 줄이 맨 앞에 온다.
function ns.SameWaiting(session, item)
    local list = { item }
    if not session or not item.itemID then return list end
    for _, it in ipairs(session.items) do
        if it ~= item and it.itemID == item.itemID and it.auc and (it.status == "wait" or it.status == "unsold") then
            list[#list + 1] = it
        end
    end
    return list
end

-- 묶음 수량: 같은 아이템이 여러 개 대기 중이면 기본으로 묶는다(최대 3개). 진행자가 바꾼 값이 있으면 그 값을 쓴다.
function ns.BundleQty(session, item)
    local max = math.min(3, #ns.SameWaiting(session, item))
    local want = item.qty or max
    return math.max(1, math.min(max, want)), max
end

function ns.StartAuction(item, start, inc, resume)
    local session = ns.Live()
    if ns.auction then ns.Print("이미 진행 중인 경매가 있습니다.") return false end
    if not session or session.items[item.id] ~= item then
        ns.Print("현재 기록 중인 레이드의 아이템만 경매할 수 있습니다.")
        return false
    end
    if resume then
        if not ns.CanResume(item) then return false end
    elseif item.status ~= "wait" and item.status ~= "unsold" then
        return false
    end
    local cfg = ns.cfg
    -- 재개를 취소하면 원래 낙찰 결과로 되돌리기 위해 보관해 둔다.
    local prev = resume and { winner = item.winner, price = item.price, tSold = item.tSold, bids = item.bids, gaveup = item.gaveup } or nil
    -- 묶음 경매에 함께 올릴 같은 아이템들
    local group = { item }
    if not resume then
        local same = ns.SameWaiting(session, item)
        local qty = ns.BundleQty(session, item)
        for i = 2, qty do group[i] = same[i] end
    end
    item.start = start or cfg.start
    item.inc = inc or cfg.inc
    for _, it in ipairs(group) do it.status = "bidding" end
    ns.auctionItem = item
    ns.auctionGroup = group
    ns.auction = ns.Auction.New({
        link = item.link, start = item.start, inc = item.inc, qty = #group,
        pre = cfg.pre, wait = cfg.wait, count = cfg.count, nobid = cfg.nobid,
        announceBids = cfg.announceBids, now = GetTime(),
        step = ns.Step(), roundDown = cfg.roundDown,
        resume = prev and { bids = prev.bids, gaveup = prev.gaveup } or nil,
        say = ns.Say,
        log = function(kind, text) ns.Log(session, kind, item.id, text) end,
        onChange = function() ns.Refresh() end,
        onEnd = function(result, top, winners, price)
            local a = ns.auction
            local bids = {}
            for i, b in ipairs(a.bids) do bids[i] = { name = b.name, amount = b.amount } end
            for i, it in ipairs(group) do
                it.bids, it.gaveup = bids, a.gaveupOrder
                it.start, it.inc = item.start, item.inc
                local w = (result == "sold") and winners[i] or nil
                if w then
                    -- 묶음이면 모두 같은 낙찰가(낙찰자 중 최저 입찰가)를 낸다.
                    it.status, it.winner, it.price, it.paid, it.tSold = "sold", w.name, price, 0, time()
                    it.bundle = #group
                elseif result == "sold" or result == "unsold" then
                    it.status, it.winner, it.price = "unsold", nil, nil
                elseif prev then
                    -- 재개한 경매를 취소: 재개 전 낙찰 결과로 되돌린다.
                    it.status, it.winner, it.price, it.paid, it.tSold = "sold", prev.winner, prev.price, 0, prev.tSold
                    it.bids, it.gaveup = prev.bids, prev.gaveup
                    ns.Log(session, "resume", it.id, ("재개 취소 - 이전 낙찰 유지: %s %d골"):format(prev.winner, prev.price))
                else
                    it.status = "wait"
                end
                if i > 1 and it.status == "sold" then
                    ns.Log(session, "sold", it.id, ("묶음 낙찰: %s %d골"):format(it.winner, it.price))
                end
            end
            ns.auction, ns.auctionItem, ns.auctionGroup = nil, nil, nil
            if ns.ticker then ns.ticker:Cancel() ns.ticker = nil end
            Ledger.SettleSelf(session, ns.Me(), time())
            ns.Refresh()
            if result == "sold" and cfg.autoNext then
                C_Timer.After(3, function()
                    local nextItem = not ns.auction and ns.NextWaiting(session)
                    if nextItem then ns.StartAuction(nextItem) end
                end)
            end
        end,
    })
    ns.ticker = C_Timer.NewTicker(0.1, function()
        if ns.auction then ns.auction:Tick(GetTime()) end
    end)
    ns.Refresh()
    return true
end

function ns.SetDice(item, on)
    local session = ns.View()
    if on and (item.status == "wait" or item.status == "unsold") then
        item.status = "dice"
        ns.Log(session, "dice", item.id, "주사위 분배로 처리 - 경매 대상에서 제외")
    elseif not on and item.status == "dice" and not item.delivered and not ns.InRoll(item) then
        item.status = "wait"
        item.winner, item.de, item.deGiven, item.rollMode, item.rollN = nil, nil, nil, nil, nil
        ns.Log(session, "dice", item.id, "주사위 처리 취소 - 다시 대기")
    end
    ns.Refresh()
end

-- ---------------------------------------------------------------- 주사위 분배
function ns.InRoll(item)
    if not ns.rollItems then return false end
    for _, it in ipairs(ns.rollItems) do if it == item then return true end end
    return false
end

-- 주사위로 나눌 수 있는 아이템: 유찰된 것과, 주사위(뽀각 포함)로 돌렸지만 아직 당첨자가 없는 것
function ns.CanRoll(item)
    return item and item.status ~= nil and not item.delivered and not item.winner
        and (item.status == "unsold" or item.status == "dice")
end

function ns.DicePool(session)
    local list = {}
    if not session then return list end
    for _, it in ipairs(session.items) do
        if ns.CanRoll(it) then list[#list + 1] = it end
    end
    return list
end

-- 뽀각 처리: 아이템을 부수기로 표시한다. 경매와 주사위 대상에서 빠지고, 부숴서 나온 재료가 주사위 대상이 된다.
function ns.CanDE(item)
    return item and not item.delivered and not item.winner and not item.mat and not ns.InRoll(item) and ns.auctionItem ~= item
        and (item.status == "wait" or item.status == "unsold" or item.status == "dice")
end

function ns.SetDE(item, on)
    local session = ns.View()
    if not session then return false end
    if on then
        if not ns.CanDE(item) then return false end
        item.dePrev = item.status
        item.status, item.de, item.rollMode = "de", true, nil
        item.deBag = ns.BagCount(item.itemID)     -- 지금 내 가방에 있는 개수 (내가 부쉈는지 알아내는 데 쓴다)
        ns.Log(session, "dice", item.id, "뽀각 처리 - 부숴서 나온 재료를 주사위로 분배")
    elseif item.status == "de" and not item.deDone then
        item.status = item.dePrev or "unsold"
        item.de, item.deGiven, item.dePrev, item.deBag = nil, nil, nil, nil
        ns.Log(session, "dice", item.id, "뽀각 처리 취소")
    else
        return false
    end
    ns.Refresh()
    return true
end

function ns.BagCount(itemID)
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not itemID or not get then return nil end
    local ok, n = pcall(get, itemID)
    return ok and tonumber(n) or nil
end

-- 아직 부수지 않은 뽀각 대상
function ns.PendingDE(session)
    local list = {}
    if session then
        for _, it in ipairs(session.items) do
            if it.status == "de" and not it.deDone then list[#list + 1] = it end
        end
    end
    return list
end

local MAT_WORDS = { "정수", "가루", "결정", "조각", "수정" }
function ns.IsEnchantMat(link)
    local id = tonumber(link:match("item:(%d+)"))
    local classID, subID
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if id and info then
        local ok, _, _, _, _, _, c, sc = pcall(info, id)
        if ok then classID, subID = c, sc end
    end
    if classID == 7 and subID == 12 then return true end       -- 직업 용품 > 마법부여
    if classID ~= nil and classID ~= 7 then return false end   -- 장비 등은 재료가 아니다
    local name = link:match("%[(.-)%]") or ""
    for _, w in ipairs(MAT_WORDS) do
        if name:find(w, 1, true) then return true end
    end
    return false
end

-- 뽀각 대기 중인 아이템이 있을 때, 공대원이 마법부여 재료를 획득했다는 문구가 오면 그 재료를 주사위 대상으로 올린다.
-- 처리했으면 true (획득 기록에 한 번 더 넣지 않도록).
function ns.OnMaterialLoot(session, link, looter, count)
    local pending = ns.PendingDE(session)
    if #pending == 0 or not ns.IsEnchantMat(link) then return false end
    -- 어느 아이템을 부순 것인지: 획득 문구에는 원래 아이템이 나오지 않는다.
    -- 내가 부쉈으면 가방에서 사라진 아이템으로 정확히 안다. 다른 사람이 부쉈으면 알 수 없어 넘긴 순서대로 짝짓는다.
    local src, sure = nil, false
    if looter == ns.Me() then
        for _, it in ipairs(pending) do
            local now = ns.BagCount(it.itemID)
            if not it.deGiven and it.deBag and it.deBag > 0 and now and now < it.deBag then src, sure = it, true break end
        end
    end
    local mine = {}
    for _, it in ipairs(pending) do
        if it.deGiven == looter then mine[#mine + 1] = it end
    end
    -- 다른 공대원이 부순 것은 아이템별 결과를 남기지 않는다(재료만 기록).
    if not src and #mine > 0 then src = mine[1] end
    if not src then
        local free = {}
        for _, it in ipairs(pending) do
            if not it.deGiven then free[#free + 1] = it end
        end
        if #free > 0 then src, sure = free[1], (#free == 1 and looter == ns.Me()) end
    end
    if not src then return false end       -- 대기 중인 것은 모두 다른 담당자에게 넘긴 아이템
    if sure then
        for _, it in ipairs(pending) do    -- 같은 아이템을 여러 개 들고 있을 때 다음 판별을 위해 개수를 맞춰 둔다
            if it ~= src and it.itemID == src.itemID and it.deBag then it.deBag = ns.BagCount(it.itemID) or it.deBag end
        end
    end
    -- 어느 아이템에서 나왔는지 확실할 때만 아이템별 결과를 남긴다. 아니면 재료만 기록한다.
    count = count or 1
    local id = tonumber(link:match("item:(%d+)"))
    local label = link .. (count > 1 and ("x" .. count) or "")
    src.deDone, src.deBy, src.deOut, src.tDE = true, looter, sure and label or nil, time()
    ns.Log(session, "dice", src.id, sure and ("뽀각 완료 (%s): %s"):format(looter, label)
        or ("뽀각 완료 (%s) - 어느 아이템에서 무엇이 나왔는지는 알 수 없어 재료만 기록"):format(looter))
    local mat
    for _, it in ipairs(session.items) do
        if it.mat and it.status == "dice" and it.itemID == id and it.looter == looter and not it.winner and not it.delivered and not ns.InRoll(it) then
            mat = it
            break
        end
    end
    if mat then
        mat.count = (mat.count or 1) + count
        ns.Log(session, "dice", mat.id, ("뽀각 재료 추가: %s (합계 %d개, 보유 %s)"):format(label, mat.count, looter))
    else
        mat = ns.AddItem(session, link, looter, count, "뽀각", true)
        mat.status, mat.mat, mat.auc = "dice", true, false     -- 재료는 주사위 탭에서만 다룬다
        ns.Log(session, "dice", mat.id, ("뽀각 재료를 주사위 대상에 등록 (보유 %s)"):format(looter))
    end
    ns.Refresh()
    return true
end

-- 공대원이 부순 재료를 거래로 건네받았을 때: 재료를 기록한다. (아이템별 결과는 알 수 없다)
function ns.OnMaterialTrade(session, tx)
    local who, me = tx.who, ns.Me()
    if not session or not who or not tx.gotItems then return end
    local changed = false
    for i, link in ipairs(tx.gotItems) do
        if ns.IsEnchantMat(link) then
            local count = (tx.gotCounts and tx.gotCounts[i]) or 1
            local id = tonumber(link:match("item:(%d+)"))
            local row
            for _, it in ipairs(session.items) do
                if it.mat and it.status == "dice" and it.itemID == id and it.looter == who and not it.delivered then row = it break end
            end
            if row then
                -- 획득 문구로 이미 올라와 있던 재료: 보유자만 진행자로 바꾼다.
                row.looter = me
                ns.Log(session, "dice", row.id, ("뽀각 재료를 %s에게서 건네받음 (%d개)"):format(who, count))
                changed = true
            else
                local context = false
                for _, it in ipairs(session.items) do
                    if it.status == "de" and (not it.deDone or it.deBy == who or it.deGiven == who) then context = true break end
                end
                if context then
                    local mine
                    for _, it in ipairs(session.items) do
                        if it.mat and it.status == "dice" and it.itemID == id and it.looter == me and not it.winner and not it.delivered and not ns.InRoll(it) then mine = it break end
                    end
                    if mine then
                        mine.count = (mine.count or 1) + count
                        ns.Log(session, "dice", mine.id, ("뽀각 재료를 %s에게서 건네받음: %d개 추가 (합계 %d개)"):format(who, count, mine.count))
                    else
                        mine = ns.AddItem(session, link, me, count, "뽀각", true)
                        mine.status, mine.mat, mine.auc = "dice", true, false
                        ns.Log(session, "dice", mine.id, ("뽀각 재료를 %s에게서 건네받아 주사위 대상에 등록"):format(who))
                    end
                    changed = true
                end
            end
        end
    end
    if changed then
        -- 그 사람에게 넘겼던 뽀각 대기 아이템은 완료로 본다. 아이템별 결과는 알 수 없다.
        for _, it in ipairs(session.items) do
            if it.status == "de" and not it.deDone and it.deGiven == who then
                it.deDone, it.deBy, it.tDE = true, who, time()
                ns.Log(session, "dice", it.id, ("뽀각 완료 (%s) - 재료만 기록"):format(who))
            end
        end
        ns.Refresh()
    end
end

-- 뽀각 대기 아이템을 진행자가 직접 완료로 표시한다. (자동으로 잡히지 않았을 때)
function ns.MarkDEDone(item)
    local session = ns.View()
    if not session or item.status ~= "de" or item.deDone then return false end
    item.deDone, item.deBy, item.tDE = true, item.deGiven or "?", time()
    ns.Log(session, "dice", item.id, "뽀각 완료로 표시 (진행자 지정) - 재료만 기록")
    ns.Refresh()
    return true
end

-- 뽀각으로 나온 재료의 합계 (종류별)
function ns.DETotals(session)
    local list, by = {}, {}
    if not session then return list end
    for _, it in ipairs(session.items) do
        if it.mat and it.status ~= "removed" then
            local key = it.itemID or it.name
            local t = by[key]
            if not t then
                t = { link = it.link, itemID = it.itemID, name = it.name, q = it.q, count = 0, given = 0, won = 0, open = 0 }
                by[key] = t
                list[#list + 1] = t
            end
            local n = it.count or 1
            t.count = t.count + n
            if it.delivered then t.given = t.given + n elseif it.winner then t.won = t.won + n else t.open = t.open + n end
        end
    end
    return list
end

-- 산출물 합계를 직접 고친다. 이미 당첨자가 정해졌거나 건넨 분량은 건드리지 않는다. (n = 0 이면 미분배분 삭제)
function ns.SetMatTotal(itemID, n)
    local session = ns.View()
    n = tonumber(n)
    if not session or session.remote or not itemID or not n then return false end
    n = math.max(0, math.min(9999, math.floor(n)))
    local fixed, open = 0, {}
    for _, it in ipairs(session.items) do
        if it.mat and it.status ~= "removed" and it.itemID == itemID then
            if it.winner or it.delivered or ns.InRoll(it) then fixed = fixed + (it.count or 1) else open[#open + 1] = it end
        end
    end
    local want = n - fixed
    if want < 0 then
        ns.Print(("이미 당첨·전달된 %d개보다 적게는 줄일 수 없습니다."):format(fixed))
        ns.Refresh()
        return false
    end
    if #open == 0 then
        if want == 0 then ns.Refresh() return true end
        ns.Print("미분배 재료 줄이 없습니다. [산출물 추가]로 넣으세요.")
        ns.Refresh()
        return false
    end
    local me = ns.Me()
    table.sort(open, function(a, b) return (a.looter == me and 1 or 0) > (b.looter == me and 1 or 0) end)
    for i, it in ipairs(open) do
        if i == 1 and want > 0 then
            it.count = want
        else
            it.status, it.auc, it.rollMode = "removed", false, nil
        end
    end
    ns.Log(session, "dice", open[1].id, want > 0 and ("뽀각 산출물 개수를 직접 수정: 합계 %d개"):format(n) or "뽀각 산출물에서 삭제 (미분배분)")
    ns.Refresh()
    return true
end

function ns.AnnounceDE()
    local session = ns.Live()
    local totals = ns.DETotals(session)
    if #totals == 0 then ns.Print("기록된 뽀각 재료가 없습니다.") return false end
    local links = {}
    for i, t in ipairs(totals) do links[i] = (t.link or t.name) .. "x" .. t.count end
    ns.SayLines(ns.Roll.LinkLines(links, "[뽀각 산출물] "), "raid")
    return true
end

-- 주사위 대상의 개수 (옷감, 정수처럼 여러 개를 한꺼번에 나누는 아이템)
function ns.SetCount(item, n)
    local session = ns.View()
    n = tonumber(n)
    if not session or not n or not ns.CanRoll(item) or ns.InRoll(item) then return false end
    n = math.max(1, math.min(9999, math.floor(n)))
    if (item.count or 1) ~= n then
        item.count = n
        ns.Log(session, "dice", item.id, ("개수를 %d개로 지정"):format(n))
    end
    ns.Refresh()
    return true
end

function ns.DiceLabel(it)
    return (it.link or it.name or "?") .. ((it.count or 1) > 1 and ("x" .. it.count) or "")
end

-- 하이/로우 칸에 넣거나(mode = "high" | "low") 뺀다(nil).
function ns.SetRollMode(item, mode)
    local session = ns.View()
    if not session or not ns.CanRoll(item) or ns.InRoll(item) then return false end
    if mode ~= "high" and mode ~= "low" then mode = nil end
    if mode and item.status == "unsold" then
        item.status = "dice"
        ns.Log(session, "dice", item.id, "유찰 아이템을 주사위 분배로 넘김")
    end
    item.rollMode = mode
    ns.Refresh()
    return true
end

function ns.RollGroup(session, mode)
    local list = {}
    for _, it in ipairs(ns.DicePool(session)) do
        if it.rollMode == mode then list[#list + 1] = it end
    end
    return list
end

-- 어떤 아이템이 하이이고 어떤 아이템이 로우인지 공격대 채팅으로 알린다.
function ns.AnnounceDice()
    local session = ns.Live()
    if not session then return false end
    local lines = {}
    for _, mode in ipairs({ "high", "low" }) do
        local links = {}
        for i, it in ipairs(ns.RollGroup(session, mode)) do links[i] = ns.DiceLabel(it) end
        for _, line in ipairs(ns.Roll.LinkLines(links, "[주사위] " .. ns.Roll.MODE_NAME[mode] .. " : ")) do
            if #links > 0 then lines[#lines + 1] = line end
        end
    end
    if #lines == 0 then ns.Print("하이 또는 로우 칸에 넣은 아이템이 없습니다.") return false end
    ns.SayLines(lines, "raid")
    return true
end

-- 주사위 결과만 취소한다(다시 굴릴 수 있게). 이미 건넨 아이템은 취소할 수 없다.
function ns.ClearRoll(item)
    local session = ns.View()
    if not session or item.status ~= "dice" or not item.winner or item.delivered then return false end
    ns.Log(session, "roll", item.id, ("주사위 결과 취소 (당첨자 %s)"):format(item.winner))
    item.winner, item.rollN, item.tRolled = nil, nil, nil
    ns.Refresh()
    return true
end

-- 하이 칸과 로우 칸을 한 번의 주사위로 함께 굴린다. (한쪽 칸만 채워져 있으면 그쪽만)
function ns.StartRoll()
    local session = ns.Live()
    if not session then ns.Print("현재 기록 중인 레이드가 없습니다.") return false end
    if ns.roll then ns.Print("이미 진행 중인 주사위가 있습니다.") return false end
    if ns.auction then ns.Print("경매가 끝난 뒤에 주사위를 시작하세요.") return false end
    local groups, piles, all = {}, {}, {}
    for _, mode in ipairs({ "high", "low" }) do
        groups[mode] = ns.RollGroup(session, mode)
        piles[mode] = {}
        for i, it in ipairs(groups[mode]) do
            piles[mode][i] = ns.DiceLabel(it)
            all[#all + 1] = it
        end
    end
    if #all == 0 then return false end
    local members
    if IsInGroup() then
        members = {}
        for _, m in ipairs(ns.Roster()) do members[m.name] = true end
    end
    local first = all[1]
    ns.rollItems = all
    ns.roll = ns.Roll.New({
        piles = piles, time = ns.cfg.rollTime,
        isMember = members and function(name) return members[name] == true end or nil,
        say = ns.Say,
        log = function(kind, text) ns.Log(session, kind, first.id, text) end,
        onChange = function() ns.Refresh() end,
        onEnd = function(result, winners)
            local names = {}
            if result == "won" then
                for _, mode in ipairs({ "high", "low" }) do
                    local w = winners[mode]
                    if w then
                        names[mode] = w.name
                        for _, it in ipairs(groups[mode]) do
                            it.winner, it.rollN, it.tRolled = w.name, w.n, time()
                            if it ~= first then
                                ns.Log(session, "roll", it.id, ("%s 주사위 당첨: %s (%d)"):format(ns.Roll.MODE_NAME[mode], w.name, w.n))
                            end
                        end
                    end
                end
            end
            ns.lastRoll = { board = ns.roll:Board(), result = result, winners = names, session = session.id }
            ns.roll, ns.rollItems = nil, nil
            if ns.rollTicker then ns.rollTicker:Cancel() ns.rollTicker = nil end
            ns.Refresh()
        end,
    })
    ns.lastRoll = nil
    ns.rollTicker = C_Timer.NewTicker(0.1, function()
        if ns.roll then ns.roll:Tick(GetTime()) end
    end)
    ns.Refresh()
    return true
end

local rollPattern, rollOrder
function ns.OnSystemMessage(text)
    if isSecret(text) or type(text) ~= "string" then return end
    if rollPattern == nil then
        rollPattern, rollOrder = ns.Roll.MakePattern(RANDOM_ROLL_RESULT)
        rollPattern = rollPattern or false
    end
    local name, n, lo, hi = ns.Roll.Parse(text, rollPattern or nil, rollOrder)
    if not name then return end
    local r = ns.roll
    if not r or r.phase ~= "open" then return end
    local live = ns.Live()
    if live then ns.Chat(live, name, ("주사위 %d (%d-%d)"):format(n, lo, hi)) end
    r:OnRoll(name, n, lo, hi, GetTime())
end

-- 목록에서 삭제: 낙찰 전 아이템만 지울 수 있다. 기록(로그)에는 삭제 사실이 남는다.
function ns.CanRemove(item)
    if not item or ns.auctionItem == item or ns.InRoll(item) then return false end
    return item.status == "wait" or item.status == "unsold" or item.status == "record" or item.status == "de" or (item.status == "dice" and not item.delivered)
end

function ns.RemoveItem(item)
    local session = ns.View()
    if not session or not ns.CanRemove(item) then return false end
    item.status, item.auc = "removed", false
    ns.Log(session, "remove", item.id, "진행자가 목록에서 삭제: " .. (item.link or item.name or "?"))
    ns.Refresh()
    return true
end

-- 전리품 목록에 한 줄 추가 (자동 기록과 수동 추가가 함께 쓴다)
local QUALITY_BY_COLOR = { ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4, ["ff8000"] = 5, ["e6cc80"] = 6 }

function ns.LinkQuality(link)
    local q = tonumber(link:match("|cnIQ(%d)"))
    if q then return q end
    local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
    if hex and QUALITY_BY_COLOR[hex:lower()] then return QUALITY_BY_COLOR[hex:lower()] end
    local id = tonumber(link:match("item:(%d+)"))
    if id and C_Item and C_Item.GetItemQualityByID then
        local ok, quality = pcall(C_Item.GetItemQualityByID, id)
        if ok and quality then return quality end
    end
    return 1
end

function ns.AddItem(session, link, looter, count, where, manual)
    local id = #session.items + 1
    local q = ns.LinkQuality(link)
    local item = {
        id = id, link = link, itemID = tonumber(link:match("item:(%d+)")), name = link:match("%[(.-)%]") or "?",
        q = q, looter = looter, count = count or 1, t = time(), where = where,
        auc = manual or q >= ns.cfg.minQuality,
    }
    item.status = item.auc and "wait" or "record"
    session.items[id] = item
    ns.Log(session, "loot", id, ("%s 획득: %s%s%s%s"):format(looter or "?", link, (count or 1) > 1 and (" x" .. count) or "",
        where and (" (" .. where .. ")") or "", manual and " [수동 추가]" or ""))
    ns.Refresh()
    return item
end

-- 금액 단위는 10골 또는 5골만 쓴다. 다른 값이 저장돼 있어도 10골로 본다.
function ns.Step()
    return ns.cfg.step == 5 and 5 or 10
end

-- 경매 룰 고지: 현재 설정값을 넣어 공격대 채팅으로 알린다.
function ns.RuleLines()
    local c = ns.cfg
    local unit
    if c.roundDown then
        unit = ("금액은 %d골 단위로 내림"):format(ns.Step())
    else
        unit = ("금액은 %d골 단위만 인정"):format(ns.Step())
    end
    local lines = {
        ("[경매 룰] 숫자만 치면 입찰 (%d골 시작, 최소 %d골 인상, %s). 포기는 ㅈㅈ 또는 gg 만 인식, 번복 불가."):format(c.start, c.inc, unit),
        ("[경매 룰] 최고가 후 %d초 무입찰이면 %d초 카운트. 채팅에서 0보다 위에 찍힌 입찰까지 인정. 대금은 거래창으로 낙찰가만큼만."):format(c.wait, c.count),
    }
    return lines
end

function ns.AnnounceRules()
    if ns.auction then ns.Print("경매 진행 중에는 룰을 고지할 수 없습니다.") return end
    -- 버튼을 연달아 눌러 같은 고지가 여러 번 나가는 것을 막는다.
    if ns.lastRules and GetTime() - ns.lastRules < 10 then
        ns.Print("방금 룰을 고지했습니다. 10초 뒤에 다시 고지할 수 있습니다.")
        return
    end
    ns.lastRules = GetTime()
    ns.SayLines(ns.RuleLines(), "raid")
    local live = ns.Live()
    if live then ns.Log(live, "rules", nil, "진행자가 경매 룰을 고지") end
end

function ns.Refresh()
    if ns.Share then ns.Share.Dirty() end
    if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
end

-- ---------------------------------------------------------------- 이벤트
local f = CreateFrame("Frame")
ns.frame = f
local handlers = {}
ns.handlers = handlers
function ns.On(event, fn)
    handlers[event] = handlers[event] or {}
    table.insert(handlers[event], fn)
    f:RegisterEvent(event)
end
f:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for _, fn in ipairs(list) do fn(...) end
end)

ns.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    RaidGoldAuctionDB = RaidGoldAuctionDB or {}
    local db = RaidGoldAuctionDB
    db.cfg = db.cfg or {}
    db.sessions = db.sessions or {}
    db.classes = db.classes or {}
    for k, v in pairs(ns.defaults) do
        if db.cfg[k] == nil then db.cfg[k] = v end
    end
    -- 기본 등급을 영웅(보라) 이상으로 바꾸면서, 이전 기본값(희귀)으로 저장돼 있던 설정도 한 번 맞춰 준다.
    if (db.cfgVer or 1) < 2 then
        db.cfg.minQuality = 4
        db.cfgVer = 2
    end
    -- 이전 버전은 주사위 문구까지 획득으로 잘못 등록했다(획득자가 "?"로 남음). 이미 쌓인 것도 한 번 정리한다.
    if not db.fixRollDup then
        db.fixRollDup = true
        local total = 0
        for _, s in ipairs(db.sessions) do
            local n = 0
            for _, it in ipairs(s.items) do
                if it.looter == "?" and (it.status == "wait" or it.status == "record" or it.status == "unsold") then
                    it.status, it.auc = "removed", false
                    n = n + 1
                end
            end
            if n > 0 then
                Ledger.Log(s, "remove", nil, ("주사위 문구로 잘못 등록된 %d건을 목록에서 정리"):format(n), time())
                total = total + n
            end
        end
        if total > 0 then
            C_Timer.After(3, function() ns.Print(("잘못 등록된 전리품 %d건을 정리했습니다. 실제로 획득한 아이템만 남겼습니다."):format(total)) end)
        end
    end
    -- 경매 도중 접속이 끊겼던 아이템은 대기로 되돌린다.
    for _, s in ipairs(db.sessions) do
        for _, it in ipairs(s.items) do
            if it.status == "bidding" then it.status = "wait" end
            -- 이전 판에서는 뽀각 아이템 자체를 주사위 대상으로 두었다. 이제는 재료를 굴리므로 뽀각 대기로 옮긴다.
            if it.status == "dice" and it.de and not it.mat and not it.winner then it.status, it.rollMode = "de", nil end
            if it.mat then it.auc = false end   -- 재료는 주사위 탭에서만 다룬다
        end
    end
    ns.db, ns.cfg = db, db.cfg
    if ns.Share then ns.Share.Init() end
    if ns.UI and ns.UI.Init then ns.UI.Init() end
end)

ns.On("PLAYER_ENTERING_WORLD", function()
    C_Timer.After(1, ns.CheckInstance)
    -- 이전 판에서 수금 대기로 남은 진행자 본인 낙찰을 한 번 정리한다.
    C_Timer.After(2, function()
        local live = ns.Live and ns.Live()
        if live and Ledger.SettleSelf(live, ns.Me(), time()) > 0 then ns.Refresh() end
    end)
end)
ns.On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(1, ns.CheckInstance) end)
ns.On("UPDATE_INSTANCE_INFO", function() ns.CheckLockout() end)
ns.On("PLAYER_TARGET_CHANGED", function() ns.SniffGUID("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() ns.SniffGUID("mouseover") end)
ns.On("NAME_PLATE_UNIT_ADDED", function(unit) if unit then ns.SniffGUID(unit) end end)

ns.On("CHAT_MSG_SYSTEM", function(text) ns.OnSystemMessage(text) end)
ns.On("CHAT_MSG_RAID", function(text, sender) ns.OnGroupChat(text, sender, "RAID") end)
ns.On("CHAT_MSG_RAID_LEADER", function(text, sender) ns.OnGroupChat(text, sender, "RAID") end)
ns.On("CHAT_MSG_RAID_WARNING", function(text, sender) ns.OnGroupChat(text, sender, "WARN") end)
ns.On("CHAT_MSG_PARTY", function(text, sender) if not IsInRaid() then ns.OnGroupChat(text, sender, "PARTY") end end)
ns.On("CHAT_MSG_PARTY_LEADER", function(text, sender) if not IsInRaid() then ns.OnGroupChat(text, sender, "PARTY") end end)

-- ---------------------------------------------------------------- 명령어
SLASH_RAIDGOLDAUCTION1 = "/rga"
SLASH_RAIDGOLDAUCTION2 = "/공대경매"
SlashCmdList["RAIDGOLDAUCTION"] = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^(%S+)%s*(.*)$")
    if cmd == "add" then
        local session = ns.Live() or ns.NewSessionHere()
        local n = 0
        for link in rest:gmatch("(|c.-|Hitem:.-|h%[.-%]|h|r)") do
            ns.AddItem(session, link, ns.Me(), 1, nil, true)
            n = n + 1
        end
        if n == 0 then ns.Print("사용법: /rga add 뒤에 아이템을 Shift+클릭으로 넣으세요.") end
    elseif cmd == "dice" or cmd == "주사위" then
        -- 주사위 대상에 바로 추가 (누락된 아이템, 뽀각 재료 등). 경매 대상에는 올리지 않는다.
        local session = ns.Live() or ns.NewSessionHere()
        local n = 0
        -- 링크 바로 뒤에 숫자를 쓰면 개수로 본다:  /rga dice [룬무늬 옷감] 20 [물의 정수]x3
        for link, tail in (rest .. "|c"):gmatch("(|c.-|Hitem:.-|h%[.-%]|h|r)(.-)%f[|]") do
            local count = tonumber(tail:match("^%s*[xX*]?%s*(%d+)")) or 1
            count = math.max(1, math.min(9999, count))
            local it = ns.AddItem(session, link, ns.Me(), count, nil, true)
            it.status, it.auc = "dice", false                    -- 경매 목록에는 올리지 않는다
            ns.Log(session, "dice", it.id, "주사위 대상으로 직접 추가")
            n = n + 1
        end
        if n == 0 then ns.Print("사용법: /rga dice 뒤에 아이템을 Shift+클릭으로 넣으세요. 링크 뒤에 숫자를 쓰면 개수입니다.") end
        ns.Refresh()
    elseif cmd == "mat" or cmd == "재료" then
        -- 뽀각 산출물을 직접 추가:  /rga mat [눈부신 큰 결정] 2 [환영 가루]x5
        local session = ns.Live() or ns.NewSessionHere()
        local n, me = 0, ns.Me()
        for link, tail in (rest .. "|c"):gmatch("(|c.-|Hitem:.-|h%[.-%]|h|r)(.-)%f[|]") do
            local count = tonumber(tail:match("^%s*[xX*]?%s*(%d+)")) or 1
            count = math.max(1, math.min(9999, count))
            local id = tonumber(link:match("item:(%d+)"))
            local row
            for _, it in ipairs(session.items) do
                if it.mat and it.status == "dice" and it.itemID == id and it.looter == me and not it.winner and not it.delivered and not ns.InRoll(it) then row = it break end
            end
            if row then
                row.count = (row.count or 1) + count
                ns.Log(session, "dice", row.id, ("뽀각 산출물 직접 추가: %d개 (합계 %d개)"):format(count, row.count))
            else
                row = ns.AddItem(session, link, me, count, "뽀각", true)
                row.status, row.mat, row.auc = "dice", true, false
                ns.Log(session, "dice", row.id, "뽀각 산출물로 직접 추가")
            end
            n = n + 1
        end
        if n == 0 then ns.Print("사용법: /rga mat 뒤에 재료를 Shift+클릭으로 넣으세요. 링크 뒤에 숫자를 쓰면 개수입니다.") end
        ns.Refresh()
    elseif cmd == "rules" or cmd == "룰" then
        ns.AnnounceRules()
    elseif cmd == "demo" then
        ns.MakeDemo()
    elseif cmd == "new" then
        ns.NewSessionHere(rest ~= "" and rest or nil)
    elseif cmd == "roll" then
        -- 혼자 시험할 때: /rga roll 철수 77   (철수가 /주사위 100 으로 77을 굴린 것으로 처리)
        local who, n = rest:match("^(.-)%s+(%d+)%s*$")
        if who and ns.roll then
            ns.OnSystemMessage(("%s님이 주사위를 굴려 %d이 나왔습니다. (1-100)"):format(who, tonumber(n)))
        else
            ns.Print("사용법: 주사위 진행 중에 /rga roll 이름 숫자")
        end
    elseif cmd == "sim" then
        -- 혼자 시험할 때: /rga sim 철수 60   (철수가 채팅에 60을 친 것으로 처리)
        -- 이름에 성이 있어 공백이 들어가므로, 마지막 한 단어를 내용으로 보고 그 앞 전체를 이름으로 본다.
        local who, text = rest:match("^(.-)%s+(%S+)%s*$")
        if who and ns.auction then
            local live = ns.Live()
            if live then ns.Chat(live, who, text) end
            ns.auction:OnChat(who, text, GetTime())
        else
            ns.Print("사용법: 경매 진행 중에 /rga sim 이름 내용")
        end
    else
        if ns.UI and ns.UI.Toggle then ns.UI.Toggle() end
    end
end
