-- 화면 공유: 진행자(공격대장 또는 부공격대장)의 경매 현황을 같은 공격대의 다른 설치자에게 보낸다.
-- 받는 쪽은 보기 전용이다. 조작은 진행자 화면에서만 할 수 있다.
local _, ns = ...
local S = {}
ns.Share = S

local PREFIX = "RGAuction"
local VERSION = 1
local F, L1, L2 = "\1", "\2", "\3"      -- 칸 / 목록 / 목록 안의 칸 구분
local CHUNK = 210                        -- 한 전문에 싣는 내용 길이 (전문 전체는 255바이트 이하)
local QHEX = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80" }

local function clean(v)
    if v == nil then return "" end
    if v == true then return "1" end
    if v == false then return "" end
    return (tostring(v):gsub("[%z\1-\3]", " "))
end

local function split(s, sep)
    local out, pos = {}, 1
    while true do
        local a = s:find(sep, pos, true)
        if not a then out[#out + 1] = s:sub(pos) break end
        out[#out + 1] = s:sub(pos, a - 1)
        pos = a + 1
    end
    return out
end

local function num(v) return tonumber(v) end
local function str(v) if v == nil or v == "" then return nil end return v end
local function bool(v) return v == "1" or nil end

function S.MakeLink(itemID, name, q)
    return ("|cff%s|Hitem:%d::::::::|h[%s]|h|r"):format(QHEX[q or 1] or QHEX[1], itemID or 0, name or "?")
end

-- ---------------------------------------------------------------- 보낼 내용 만들기
-- 아이템 한 줄: 아래 순서대로 칸을 채운다. (b = 참/거짓, n = 숫자, s = 글자)
local ITEM = {
    { "itemID", "n" }, { "name", "s" }, { "q", "n" }, { "status", "s" }, { "auc", "b" }, { "looter", "s" }, { "count", "n" },
    { "t", "n" }, { "where", "s" }, { "winner", "s" }, { "price", "n" }, { "paid", "n" }, { "delivered", "b" }, { "start", "n" },
    { "inc", "n" }, { "bundle", "n" }, { "rollN", "n" }, { "rollMode", "s" }, { "mat", "b" }, { "de", "b" }, { "deDone", "b" },
    { "deBy", "s" }, { "deGiven", "s" }, { "tSold", "n" },
}

local function packBids(bids, max)
    local out = {}
    local from = math.max(1, #(bids or {}) - (max or 20) + 1)
    for i = from, #(bids or {}) do out[#out + 1] = clean(bids[i].name) .. L2 .. clean(bids[i].amount) end
    return table.concat(out, L1)
end

local function unpackBids(text)
    local list = {}
    if text and text ~= "" then
        for _, e in ipairs(split(text, L1)) do
            local p = split(e, L2)
            if p[1] and tonumber(p[2]) then list[#list + 1] = { name = p[1], amount = tonumber(p[2]) } end
        end
    end
    return list
end

local function packNames(list)
    local out = {}
    for i, name in ipairs(list or {}) do out[i] = clean(name) end
    return table.concat(out, L1)
end

local function unpackNames(text)
    if not text or text == "" then return {} end
    return split(text, L1)
end

function S.PackItem(it)
    local f = {}
    for i, d in ipairs(ITEM) do f[i] = clean(it[d[1]]) end
    -- 뽀각 결과: 아이템 번호, 개수, 이름, 등급
    local de = ""
    if it.deOut then
        local link = it.deOut:match("(|c.-|Hitem:.-|h%[.-%]|h|r)")
        if link then
            de = table.concat({ clean(link:match("item:(%d+)")), clean(tonumber(it.deOut:match("|rx(%d+)$")) or 1),
                clean(link:match("%[(.-)%]")), clean(ns.LinkQuality(link)) }, L2)
        end
    end
    f[#f + 1] = de
    f[#f + 1] = packNames(it.gaveup)
    f[#f + 1] = packBids(it.bids, 20)
    return table.concat(f, F)
end

function S.UnpackItem(text)
    local f = split(text, F)
    local it = {}
    for i, d in ipairs(ITEM) do
        local v = f[i]
        if d[2] == "n" then it[d[1]] = num(v) elseif d[2] == "b" then it[d[1]] = bool(v) else it[d[1]] = str(v) end
    end
    local n = #ITEM
    it.name = it.name or "?"
    it.status = it.status or "record"
    it.count = it.count or 1
    it.link = S.MakeLink(it.itemID, it.name, it.q)
    local de = f[n + 1]
    if de and de ~= "" then
        local p = split(de, L2)
        local c = tonumber(p[2]) or 1
        it.deOut = S.MakeLink(tonumber(p[1]), p[3], tonumber(p[4])) .. (c > 1 and ("x" .. c) or "")
    end
    it.gaveup = unpackNames(f[n + 2])
    it.bids = unpackBids(f[n + 3])
    return it
end

local function shared(it)
    return it.status ~= "removed" and (it.auc or it.mat or it.price ~= nil or it.status == "dice" or it.status == "de")
end

-- 진행 중인 경매. 돌려주는 값: 내용, 남은 시간(자주 바뀌므로 비교에서는 뺀다)
function S.PackAuction()
    local a = ns.auction
    if not a or not ns.auctionGroup then return "", nil end
    local ids = {}
    for i, it in ipairs(ns.auctionGroup) do ids[i] = clean(it.id) end
    local total = (a.phase == "pre" and a.pre) or (a.phase == "open" and a.nobid) or (a.phase == "wait" and a.wait) or a.count
    local stable = table.concat({ table.concat(ids, L1), clean(a.phase), clean(a.qty), clean(a.start), clean(total or 0),
        packNames(a.gaveupOrder), packBids(a.bids, 20) }, F)
    local remain = a.phaseEnd and math.max(0, a.phaseEnd - GetTime()) or 0
    return stable, ("%.1f"):format(remain)
end

function S.PackRoll(session)
    local r = ns.roll
    if r and r.phase == "open" then
        local rolls = {}
        for i, x in ipairs(r.rolls) do rolls[i] = clean(x.name) .. L2 .. clean(x.n) end
        return table.concat({ "1", table.concat(r.modes, L1), table.concat(rolls, L1), "", "", "" }, F), ("%.1f"):format(r:Remaining(GetTime()))
    end
    local lr = ns.lastRoll
    if lr and lr.session == session.id then
        local rolls = {}
        for i, x in ipairs(lr.board or {}) do rolls[i] = clean(x.name) .. L2 .. clean(x.n) end
        return table.concat({ "0", "high" .. L1 .. "low", table.concat(rolls, L1), clean(lr.result),
            clean(lr.winners and lr.winners.high), clean(lr.winners and lr.winners.low) }, F), nil
    end
    return "", nil
end

function S.PackSettle(session)
    local p = session.payout
    local parties, people, anomalies = {}, {}, {}
    if p then
        local groups = {}
        for g in pairs(p.parties or {}) do groups[#groups + 1] = g end
        table.sort(groups)
        for _, g in ipairs(groups) do
            local x = p.parties[g]
            parties[#parties + 1] = table.concat({ clean(g), clean(x.to or x.first), clean(#(x.members or {})), clean(x.expected), clean(x.paid), clean(x.done) }, L2)
        end
        for _, name in ipairs(p.order or {}) do
            local x = p.people and p.people[name]
            if x then people[#people + 1] = table.concat({ clean(name), clean(x.expected), clean(x.paid), clean(x.done) }, L2) end
        end
    end
    for _, a in ipairs(session.anomalies or {}) do
        if not a.resolved then anomalies[#anomalies + 1] = clean(a.text) end
    end
    return table.concat({ clean(session.divisor), p and "1" or "", clean(p and p.mode), clean(p and p.share), clean(p and p.divisor),
        table.concat(parties, L1), table.concat(people, L1), table.concat(anomalies, L1) }, F)
end

-- 지금 보낼 내용 전체: key -> 값, 그리고 key -> 자주 바뀌는 꼬리(남은 시간)
function S.Build(session)
    local rec, tail = {}, {}
    rec.h = table.concat({ clean(session.name), clean(session.started), clean(VERSION) }, F)
    for _, it in ipairs(session.items) do
        if shared(it) then rec["i" .. it.id] = S.PackItem(it) end
    end
    rec.a, tail.a = S.PackAuction()
    rec.r, tail.r = S.PackRoll(session)
    rec.p = S.PackSettle(session)
    return rec, tail
end

-- ---------------------------------------------------------------- 보내기
local cache, cacheSid = {}, nil        -- 마지막으로 보낸 내용
local queue = {}                       -- 보낼 전문 { key, msg }
local tokens, lastRefill = 8, 0
local lastBuild, lastResend = 0, -100

local function rank(name)
    if not IsInGroup() then return 0 end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local n, r = GetRaidRosterInfo(i)
            if n and (ns.Short(n) or n) == name then return tonumber(r) or 0 end
        end
        return -1
    end
    for _, m in ipairs(ns.Roster()) do
        if m.name == name then
            return (name == ns.Me() and UnitIsGroupLeader("player")) and 2 or 1   -- 파티에서는 모두 진행 가능으로 본다
        end
    end
    return -1
end
S.Rank = rank

function S.CanHost()
    if not ns.cfg or ns.cfg.share == false or not IsInGroup() then return false end
    if not ns.Live() then return false end
    if IsInRaid() then return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") end
    return UnitIsGroupLeader("player")
end

local function channel() return IsInRaid() and "RAID" or "PARTY" end

local function rawSend(msg)
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    if not send then return false end
    local ok, ret = pcall(send, PREFIX, msg, channel())
    if not ok or ret == false then return false end
    if type(ret) == "number" and ret ~= 0 then return false end   -- 최신 클라이언트는 결과 코드를 돌려준다 (0 = 성공)
    return true
end

-- 글자 중간에서 자르지 않도록 UTF-8 경계에 맞춰 나눈다.
function S.Chunks(text, size)
    local out, pos, len = {}, 1, #text
    if len == 0 then return { "" } end
    while pos <= len do
        local stop = math.min(len, pos + size - 1)
        while stop > pos and stop < len do
            local b = text:byte(stop + 1)
            if b >= 128 and b < 192 then stop = stop - 1 else break end
        end
        out[#out + 1] = text:sub(pos, stop)
        pos = stop + 1
    end
    return out
end

local function enqueue(sid, key, value)
    for i = #queue, 1, -1 do                 -- 같은 항목의 아직 안 보낸 옛 내용은 버린다
        if queue[i].key == key and not queue[i].started then table.remove(queue, i) end
    end
    if value == nil then
        queue[#queue + 1] = { key = key, msg = table.concat({ "D", sid, key }, F) }
        return
    end
    local parts = S.Chunks(value, CHUNK)
    for i, part in ipairs(parts) do
        queue[#queue + 1] = { key = key, started = i > 1, msg = table.concat({ "S", sid, key, i, #parts }, F) .. F .. part }
    end
end

function S.Pump(now)
    if now - lastRefill >= 1 then
        tokens = math.min(8, tokens + math.floor(now - lastRefill))
        lastRefill = now
    end
    while tokens > 0 and queue[1] do
        if not rawSend(queue[1].msg) then return end    -- 전송이 막혀 있으면(전투 중 등) 다음에 다시 시도
        if queue[2] and queue[2].key == queue[1].key then queue[2].started = true end
        table.remove(queue, 1)
        tokens = tokens - 1
    end
end

function S.Sync(now)
    local session = ns.Live()
    if not S.CanHost() then
        if cacheSid then
            queue = {}
            rawSend("X" .. F .. cacheSid)
            cache, cacheSid = {}, nil
        end
        return
    end
    local sid = tostring(session.id)
    if cacheSid ~= sid then cache, cacheSid, queue = {}, sid, {} end
    local rec, tail = S.Build(session)
    local keys = {}
    for key in pairs(rec) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)          -- 머리말을 가장 먼저 보낸다
        if (a == "h") ~= (b == "h") then return a == "h" end
        return a < b
    end)
    for _, key in ipairs(keys) do
        if cache[key] ~= rec[key] then
            cache[key] = rec[key]
            enqueue(sid, key, rec[key] .. (tail[key] and (F .. tail[key]) or ""))
        end
    end
    for key in pairs(cache) do
        if rec[key] == nil then
            cache[key] = nil
            enqueue(sid, key, nil)
        end
    end
    lastBuild = now
end

function S.ResendAll(now)
    if now - lastResend < 8 then return end
    lastResend = now
    cache = {}
    S.dirty = true
end

function S.Dirty() S.dirty = true end

function S.Tick(now)
    if S.dirty and now - lastBuild >= 1 then
        S.dirty = false
        S.Sync(now)
    end
    if queue[1] then S.Pump(now) end
end

function S.QueueSize() return #queue end

-- ---------------------------------------------------------------- 받기
local parts = {}       -- 여러 전문으로 나뉜 내용을 모으는 곳
local lastAsk = -100

local function newMirror(host, sid)
    parts = {}
    S.remote = {
        id = "remote", remote = true, host = host, sid = sid, name = host .. "의 경매", started = time(),
        items = {}, map = {}, log = {}, chat = {}, trades = {}, anomalies = {},
    }
    return S.remote
end

local function localItem(r, hostId)
    local idx = r.map[hostId]
    if not idx then
        idx = #r.items + 1
        r.map[hostId] = idx
    end
    return idx
end

function S.Apply(r, key, value)
    if key == "h" then
        local f = split(value, F)
        r.name = str(f[1]) or r.name
        r.started = num(f[2]) or r.started
        r.version = num(f[3])
    elseif key:sub(1, 1) == "i" then
        local hostId = tonumber(key:sub(2))
        if not hostId then return end
        local idx = localItem(r, hostId)
        local it = S.UnpackItem(value)
        it.id, it.hostId = idx, hostId
        r.items[idx] = it
    elseif key == "a" then
        if value == "" then
            r.auction, r.auctionIds = nil, nil
        else
            local f = split(value, F)
            local a = setmetatable({}, ns.Auction)
            a.phase, a.qty, a.start = str(f[2]) or "open", num(f[3]) or 1, num(f[4]) or 0
            a.total = num(f[5]) or 0
            a.gaveupOrder = unpackNames(f[6])
            a.bids = unpackBids(f[7])
            a.phaseEnd = GetTime() + (num(f[8]) or 0)
            a.pre, a.nobid, a.wait, a.count = a.total, a.total, a.total, a.total
            r.auction, r.auctionIds = a, {}
            for _, id in ipairs(split(f[1] or "", L1)) do
                local hostId = tonumber(id)
                if hostId then r.auctionIds[localItem(r, hostId)] = true end
            end
        end
    elseif key == "r" then
        if value == "" then
            r.roll, r.lastRoll = nil, nil
        else
            local f = split(value, F)
            local piles = {}
            for _, mode in ipairs(split(f[2] or "", L1)) do piles[mode] = { "?" } end
            local obj = ns.Roll.New({ piles = piles, time = 15 })
            for _, e in ipairs(split(f[3] or "", L1)) do
                local p = split(e, L2)
                if p[1] and p[1] ~= "" and tonumber(p[2]) then obj.rolls[#obj.rolls + 1] = { name = p[1], n = tonumber(p[2]) } end
            end
            if f[1] == "1" then
                obj.phase, obj.deadline = "open", GetTime() + (num(f[7]) or 0)
                r.roll, r.lastRoll = obj, nil
            else
                r.roll = nil
                r.lastRoll = { board = obj:Board(), result = str(f[4]), winners = { high = str(f[5]), low = str(f[6]) }, session = "remote" }
            end
        end
    elseif key == "p" then
        local f = split(value, F)
        r.divisor = num(f[1])
        r.anomalies = {}
        for _, text in ipairs(unpackNames(f[8])) do r.anomalies[#r.anomalies + 1] = { text = text } end
        if f[2] == "1" then
            local pay = { mode = str(f[3]) or "party", share = num(f[4]) or 0, divisor = num(f[5]) or 1, parties = {}, people = {}, order = {} }
            if f[6] and f[6] ~= "" then
                for _, e in ipairs(split(f[6], L1)) do
                    local p = split(e, L2)
                    local g = tonumber(p[1])
                    if g then
                        local members = {}
                        for i = 1, tonumber(p[3]) or 0 do members[i] = "?" end
                        pay.parties[g] = { to = str(p[2]), members = members, expected = num(p[4]) or 0, paid = num(p[5]) or 0, done = p[6] == "1" }
                    end
                end
            end
            if f[7] and f[7] ~= "" then
                for _, e in ipairs(split(f[7], L1)) do
                    local p = split(e, L2)
                    if p[1] and p[1] ~= "" then
                        pay.order[#pay.order + 1] = p[1]
                        pay.people[p[1]] = { expected = num(p[2]) or 0, paid = num(p[3]) or 0, done = p[4] == "1" }
                    end
                end
            end
            r.payout = pay
        else
            r.payout = nil
        end
    end
end

function S.Remove(r, key)
    if key:sub(1, 1) == "i" then
        local idx = r.map[tonumber(key:sub(2)) or -1]
        if idx and r.items[idx] then r.items[idx].status = "removed" end
    end
end

function S.DropRemote()
    if not S.remote then return end
    S.remote, parts = nil, {}
    if ns.viewId == "remote" then ns.viewId = nil end
    ns.Refresh()
end

function S.OnMessage(text, sender)
    if type(text) ~= "string" or (ns.isSecret and (ns.isSecret(text) or ns.isSecret(sender))) then return end
    local name = ns.Short(sender) or sender
    if not name or name == ns.Me() then return end
    local cmd = text:sub(1, 1)
    local now = GetTime()
    if cmd == "Q" then
        if S.CanHost() then S.ResendAll(now) end
        return
    end
    if ns.cfg.shareRecv == false then return end
    local r = S.remote
    local rk = rank(name)
    if rk < 1 then return end                         -- 공격대장 또는 부공격대장이 보낸 것만 받는다
    if r and r.host ~= name then
        if rk <= rank(r.host) then return end         -- 이미 받고 있는 진행자가 있으면, 더 높은 권한(공격대장)일 때만 바꾼다
        r = nil
    end
    local f = split(text, F)
    local sid = f[2]
    if not sid then return end
    if cmd == "X" then
        if r and r.sid == sid then S.DropRemote() end
        return
    end
    local first = false
    if not r or r.sid ~= sid then
        r = newMirror(name, sid)
        first = true
    end
    local key = f[3]
    if not key then return end
    if cmd == "D" then
        S.Remove(r, key)
    elseif cmd == "S" then
        local i, n = tonumber(f[4]), tonumber(f[5])
        if not i or not n then return end
        -- 내용에도 칸 구분 문자가 들어 있으므로 앞의 다섯 칸 뒤 전체를 내용으로 본다.
        local pos = 1
        for _ = 1, 5 do
            local a = text:find(F, pos, true)
            if not a then return end
            pos = a + 1
        end
        local body = text:sub(pos)
        if n == 1 then
            S.Apply(r, key, body)
        else
            local buf = parts[key]
            if i == 1 or not buf or buf.n ~= n then
                buf = { n = n, got = 0, list = {} }
                parts[key] = buf
            end
            if i == buf.got + 1 then
                buf.got = i
                buf.list[i] = body
                if i == n then
                    parts[key] = nil
                    S.Apply(r, key, table.concat(buf.list))
                end
            else
                parts[key] = nil                      -- 순서가 어긋났다: 버리고 다음 전송을 기다린다
            end
        end
    end
    if first then
        if not ns.auction and not ns.roll then ns.viewId = "remote" end
        ns.Print(("|cff5cd685%s|r의 경매 화면을 공유받고 있습니다. (보기 전용)"):format(name))
    end
    ns.Refresh()
end

-- 진행자에게 전체 내용을 다시 보내 달라고 요청한다.
function S.Ask(force)
    local now = GetTime()
    if not IsInGroup() or ns.cfg.shareRecv == false then return end
    if not force and now - lastAsk < 20 then return end
    lastAsk = now
    rawSend("Q")
end

function S.Init()
    local reg = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
    if reg then pcall(reg, PREFIX) end
    ns.On("CHAT_MSG_ADDON", function(prefix, text, _, sender)
        if prefix == PREFIX then S.OnMessage(text, sender) end
    end)
    ns.On("GROUP_ROSTER_UPDATE", function()
        if S.remote and rank(S.remote.host) < 1 then S.DropRemote() end   -- 진행자가 나갔거나 권한이 없어졌다
        S.dirty = true
        if IsInGroup() and not S.remote and not S.CanHost() then S.Ask() end
    end)
    ns.On("PLAYER_ENTERING_WORLD", function()
        C_Timer.After(6, function() if not S.remote and not S.CanHost() then S.Ask() end end)
    end)
    S.ticker = C_Timer.NewTicker(0.5, function() S.Tick(GetTime()) end)
end
