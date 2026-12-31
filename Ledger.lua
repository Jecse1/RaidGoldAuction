-- 거래 대조, 이상거래 판정, 정산과 분배 계산. (게임 API를 쓰지 않는 순수 로직)
-- 금액 단위: 낙찰가(price)는 골드, 그 밖의 금액은 모두 코퍼(1골 = 10000코퍼).
local _, ns = ...
local L = {}
ns.Ledger = L

local COPPER = 10000

function L.FormatMoney(copper)
    copper = math.floor((copper or 0) + 0.5)
    local neg = copper < 0
    if neg then copper = -copper end
    local g = math.floor(copper / COPPER)
    local s = math.floor((copper % COPPER) / 100)
    local c = copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "골" end
    if s > 0 then parts[#parts + 1] = s .. "실" end
    if c > 0 then parts[#parts + 1] = c .. "코" end
    if #parts == 0 then return "0골" end
    return (neg and "-" or "") .. table.concat(parts, " ")
end

-- 기록과 채팅에 같은 일련번호를 매겨, 같은 초에 일어난 일도 실제 순서대로 볼 수 있게 한다.
function L.Seq(session)
    session.seq = (session.seq or 0) + 1
    return session.seq
end

local function log(session, k, i, s, t)
    session.log[#session.log + 1] = { t = t or 0, k = k, i = i, s = s, n = L.Seq(session) }
end
L.Log = log

local function isOwing(item)
    return (item.status == "sold" or item.status == "anomaly") and item.price ~= nil
end

local function remaining(item)
    return (item.price or 0) * COPPER - (item.paid or 0)
end

-- 낙찰 합계(코퍼): 낙찰된 모든 아이템
function L.SoldTotal(session)
    local sum = 0
    for _, it in ipairs(session.items) do
        if it.price and (it.status == "sold" or it.status == "done" or it.status == "anomaly") then
            sum = sum + it.price * COPPER
        end
    end
    return sum
end

-- 총 정산 금액(코퍼): 거래완료된 아이템의 낙찰가 합
function L.Total(session)
    local sum = 0
    for _, it in ipairs(session.items) do
        if it.status == "done" and it.price then sum = sum + it.price * COPPER end
    end
    return sum
end

-- 미수금(코퍼)
function L.Pending(session)
    local sum = 0
    for _, it in ipairs(session.items) do
        if isOwing(it) then
            local r = remaining(it)
            if r > 0 then sum = sum + r end
        end
    end
    return sum
end

-- 진행자 본인이 낙찰한 아이템: 자기 자신과는 거래할 수 없으므로 수금·전달을 끝난 것으로 처리한다.
-- 낙찰 직후와 애드온을 불러올 때 호출한다. 처리한 건수를 돌려준다.
function L.SettleSelf(session, me, t)
    local n = 0
    if not session or not me then return n end
    for _, it in ipairs(session.items) do
        if it.status == "sold" and it.winner == me and it.price and remaining(it) > 0 then
            it.paid = it.price * COPPER
            it.status, it.tDone, it.delivered = "done", t, true
            log(session, "done", it.id, ("진행자 본인 낙찰: %d골 수금 처리 (거래 없이 완료)"):format(it.price), t)
            n = n + 1
        end
    end
    return n
end

function L.OpenAnomalies(session)
    local n = 0
    for _, a in ipairs(session.anomalies) do
        if not a.resolved then n = n + 1 end
    end
    return n
end

-- 특정인이 아직 내야 할 금액(코퍼)과 해당 아이템(낙찰 순)
function L.Owed(session, who)
    local list, sum = {}, 0
    for _, it in ipairs(session.items) do
        if isOwing(it) and it.winner == who and remaining(it) > 0 then
            list[#list + 1] = it
            sum = sum + remaining(it)
        end
    end
    table.sort(list, function(a, b)
        if (a.tSold or 0) ~= (b.tSold or 0) then return (a.tSold or 0) < (b.tSold or 0) end
        return a.id < b.id
    end)
    return sum, list
end

-- 거래창에 올라온 골드가 받을 금액보다 많은지 (수락 전 경고용). 초과분(코퍼) 반환.
function L.ExcessIfAccepted(session, who, money)
    if not money or money <= 0 then return 0 end
    local owed = L.Owed(session, who)
    if money > owed then return money - owed end
    return 0
end

function L.Share(total, divisor)
    if not divisor or divisor < 1 then return 0 end
    return math.floor(total / divisor)
end

local function addAnomaly(session, t, who, kind, amount, text, items)
    local a = { t = t, who = who, kind = kind, amount = amount, left = amount, text = text, items = items, resolved = false }
    session.anomalies[#session.anomalies + 1] = a
    log(session, "anomaly", items and items[1] or nil, "이상거래: " .. text, t)
    return a
end

local function itemIdOf(link)
    return link and tonumber(tostring(link):match("item:(%d+)")) or nil
end

-- 분배 시작: 그 시점의 공격대 구성을 고정한다.
-- roster: { {name=, group=}, ... }, me: 진행자 이름, mode: "party" | "each"
function L.StartPayout(session, roster, me, mode, divisor, t, again)
    local total = L.Total(session)
    divisor = divisor or #roster
    local p = { mode = mode, divisor = divisor, total = total, share = L.Share(total, divisor), t = t, me = me,
        parties = {}, people = {}, groupOf = {}, order = {} }
    local byGroup = {}
    for _, r in ipairs(roster) do
        p.groupOf[r.name] = r.group
        p.order[#p.order + 1] = r.name
        byGroup[r.group] = byGroup[r.group] or {}
        table.insert(byGroup[r.group], r.name)
    end
    for g, members in pairs(byGroup) do
        local first
        for _, n in ipairs(members) do
            if n ~= me then first = n break end
        end
        p.parties[g] = { g = g, members = members, first = first, paid = 0, done = false }
    end
    for _, r in ipairs(roster) do
        if r.name ~= me then p.people[r.name] = { paid = 0, done = false } end
    end
    session.payout = p
    L.RecalcPayout(session)
    log(session, "payout", nil, ("%s: 총 정산 %s / %d명 / 1인당 %s / %s"):format(again and "분배 다시 계산" or "분배 시작",
        L.FormatMoney(total), divisor, L.FormatMoney(p.share), mode == "party" and "파티 경유" or "개별 지급"), t)
    return p
end

-- 분배 인원 또는 방식이 바뀌면 지급 예정액을 다시 계산한다.
function L.RecalcPayout(session)
    local p = session.payout
    if not p then return end
    p.share = L.Share(p.total, p.divisor)
    for _, party in pairs(p.parties) do
        local n = #party.members
        for _, name in ipairs(party.members) do
            if name == p.me then n = n - 1 end
        end
        party.expected = p.share * n
        party.done = party.expected == 0 or party.paid >= party.expected
    end
    for _, person in pairs(p.people) do
        person.expected = p.share
        person.done = person.expected == 0 or person.paid >= person.expected
    end
end

function L.SetPayoutDivisor(session, divisor, t)
    local p = session.payout
    if not p or divisor < 1 or divisor == p.divisor then return end
    local old = p.divisor
    p.divisor = divisor
    L.RecalcPayout(session)
    log(session, "payout", nil, ("분배 인원 변경: %d명 -> %d명 (1인당 %s)"):format(old, divisor, L.FormatMoney(p.share)), t)
end

function L.SetPayoutMode(session, mode, t)
    local p = session.payout
    if not p or p.mode == mode then return end
    p.mode = mode
    log(session, "payout", nil, "지급 방식 변경: " .. (mode == "party" and "파티 경유" or "개별 지급"), t)
end

function L.PayoutDone(session)
    local p = session.payout
    if not p then return false end
    if p.mode == "party" then
        for _, party in pairs(p.parties) do
            if not party.done then return false end
        end
    else
        for _, person in pairs(p.people) do
            if not person.done then return false end
        end
    end
    return true
end

-- 이 사람에게 지금 건네야 할 골드. 초과분 반환이 먼저, 없으면 분배금.
-- 반환: 금액(코퍼), 종류("refund" | "payout" | nil), 설명
function L.PayDue(session, who)
    local refund = 0
    for _, a in ipairs(session.anomalies) do
        if not a.resolved and a.kind == "excess" and a.who == who then refund = refund + (a.left or 0) end
    end
    if refund > 0 then return refund, "refund", "초과분 반환" end
    local p = session.payout
    if not p then return 0 end
    local slot, label
    if p.mode == "party" then
        local g = p.groupOf[who]
        slot = g and p.parties[g]
        label = g and (g .. "파티 분배금") or nil
    else
        slot = p.people[who]
        label = "분배금"
    end
    if slot and not slot.done and (slot.expected - slot.paid) > 0 then
        return slot.expected - slot.paid, "payout", label
    end
    return 0
end

-- 이 사람에게 아직 건네지 않은 낙찰 아이템
function L.ItemsToGive(session, who)
    local list = {}
    for _, it in ipairs(session.items) do
        if it.winner == who and not it.delivered and (it.status == "sold" or it.status == "done" or it.status == "anomaly"
            or (it.status == "dice" and not it.mat)) then
            list[#list + 1] = it
        end
    end
    return list
end

local function payOut(session, who, money, t)
    local p = session.payout
    if not p then
        log(session, "trade", nil, ("%s에게 %s 지급 (분배 시작 전 - 기타 지급)"):format(who, L.FormatMoney(money)), t)
        return
    end
    local slot, label
    if p.mode == "party" then
        local g = p.groupOf[who]
        slot = g and p.parties[g]
        label = g and (g .. "파티") or nil
    else
        slot = p.people[who]
        label = who
    end
    if not slot then
        addAnomaly(session, t, who, "payout", money, ("%s: 분배 대상이 아닌 사람에게 %s 지급"):format(who, L.FormatMoney(money)))
        return
    end
    local need = slot.expected - slot.paid
    slot.paid = slot.paid + money
    slot.to = who
    slot.t = t
    if money == need then
        slot.done = true
        log(session, "payout", nil, ("%s 분배금 %s 지급 완료 (수령: %s)"):format(label, L.FormatMoney(money), who), t)
    else
        slot.done = slot.paid >= slot.expected
        addAnomaly(session, t, who, "payout", money - need, ("%s 분배금 불일치: 지급 %s / 예정 %s (수령: %s)"):format(
            label, L.FormatMoney(money), L.FormatMoney(need), who))
    end
    if L.PayoutDone(session) and not p.doneLogged then
        p.doneLogged = true
        log(session, "payout", nil, "분배 완료: 모든 지급이 끝났습니다.", t)
    end
end

-- 성사된 거래 한 건을 장부에 반영한다.
-- tx: { who, t, gaveMoney, gotMoney, gaveItems = {link,...}, gotItems = {link,...} }
function L.ApplyTrade(session, tx)
    local who, t = tx.who or "?", tx.t or 0
    local gave, got = tx.gaveMoney or 0, tx.gotMoney or 0
    local rec = { t = t, who = who, gaveMoney = gave, gotMoney = got, gaveItems = tx.gaveItems or {}, gotItems = tx.gotItems or {} }
    session.trades[#session.trades + 1] = rec

    local parts = {}
    if #rec.gaveItems > 0 then parts[#parts + 1] = "준 아이템 " .. table.concat(rec.gaveItems, ", ") end
    if gave > 0 then parts[#parts + 1] = "준 골드 " .. L.FormatMoney(gave) end
    if #rec.gotItems > 0 then parts[#parts + 1] = "받은 아이템 " .. table.concat(rec.gotItems, ", ") end
    if got > 0 then parts[#parts + 1] = "받은 골드 " .. L.FormatMoney(got) end
    log(session, "trade", nil, ("거래 성사 [%s] %s"):format(who, #parts > 0 and table.concat(parts, " / ") or "(빈 거래)"), t)

    -- 1) 건넨 아이템: 낙찰 아이템 전달 여부
    for _, link in ipairs(rec.gaveItems) do
        local id = itemIdOf(link)
        local mine, other, dice, diceMine, diceOther, deItem
        for _, it in ipairs(session.items) do
            if id and it.itemID == id and not it.delivered then
                if it.status == "de" then
                    if not it.deGiven and not it.deDone then deItem = deItem or it end
                elseif it.status == "dice" then
                    if it.winner == who then
                        diceMine = diceMine or it
                    elseif it.winner then
                        diceOther = diceOther or it
                    else
                        dice = dice or it
                    end
                elseif it.winner == who and (it.status == "sold" or it.status == "done" or it.status == "anomaly") then
                    mine = mine or it
                elseif it.winner and (it.status == "sold" or it.status == "done" or it.status == "anomaly") then
                    other = other or it
                end
            end
        end
        if mine then
            mine.delivered = true
            mine.tDelivered = t
            log(session, "deliver", mine.id, ("%s에게 아이템 전달"):format(who), t)
        elseif other then
            addAnomaly(session, t, who, "wrongitem", 0, ("%s: 낙찰자(%s)가 아닌 사람에게 아이템 전달"):format(who, other.winner), { other.id })
        elseif diceMine then
            diceMine.delivered = true
            diceMine.tDelivered = t
            log(session, "deliver", diceMine.id, ("주사위 당첨 아이템을 %s에게 전달"):format(who), t)
        elseif deItem then
            -- 뽀각할 아이템을 마법부여 담당에게 넘긴 것. 재료는 아이템이 달라 따로 추적하지 않는다.
            deItem.deGiven = who
            log(session, "deliver", deItem.id, ("뽀각할 아이템을 %s에게 전달"):format(who), t)
        elseif diceOther and not dice then
            addAnomaly(session, t, who, "wrongitem", 0, ("%s: 주사위 당첨자(%s)가 아닌 사람에게 아이템 전달"):format(who, diceOther.winner), { diceOther.id })
        elseif dice then
            dice.delivered = true
            dice.tDelivered = t
            dice.winner = who
            log(session, "deliver", dice.id, ("주사위 아이템을 %s에게 전달"):format(who), t)
        end
    end

    -- 2) 받은 골드: 낙찰 대금 수금
    if got > 0 then
        local owed, list = L.Owed(session, who)
        local left = got
        local touched = {}
        for _, it in ipairs(list) do
            if left <= 0 then break end
            local pay = math.min(left, remaining(it))
            it.paid = (it.paid or 0) + pay
            left = left - pay
            touched[#touched + 1] = it
            log(session, "pay", it.id, ("%s에게서 %s 수금 (누적 %s / 낙찰가 %d골)"):format(
                who, L.FormatMoney(pay), L.FormatMoney(it.paid), it.price), t)
        end
        if left > 0 then
            local ids = {}
            for _, it in ipairs(touched) do
                it.status = "anomaly"
                ids[#ids + 1] = it.id
            end
            local text
            if owed > 0 then
                text = ("%s: 낙찰가보다 %s 초과 수령 (받은 금액 %s)"):format(who, L.FormatMoney(left), L.FormatMoney(got))
            else
                text = ("%s: 낼 금액이 없는 사람에게서 %s 수령"):format(who, L.FormatMoney(got))
            end
            addAnomaly(session, t, who, "excess", left, text, ids)
        else
            for _, it in ipairs(touched) do
                if remaining(it) <= 0 and it.status == "sold" then
                    it.status = "done"
                    it.tDone = t
                    log(session, "done", it.id, ("거래완료: %s %d골"):format(who, it.price), t)
                end
            end
        end
    end

    -- 3) 준 골드: 초과분 반환이 먼저, 남으면 분배금 지급
    if gave > 0 then
        local left = gave
        for _, a in ipairs(session.anomalies) do
            if left <= 0 then break end
            if not a.resolved and a.kind == "excess" and a.who == who and (a.left or 0) > 0 then
                local back = math.min(left, a.left)
                a.left = a.left - back
                left = left - back
                log(session, "refund", a.items and a.items[1] or nil, ("%s에게 초과분 %s 반환"):format(who, L.FormatMoney(back)), t)
                if a.left <= 0 then
                    a.resolved = true
                    a.tResolved = t
                    log(session, "resolve", a.items and a.items[1] or nil, ("이상거래 해소: %s"):format(who), t)
                    for _, id in ipairs(a.items or {}) do
                        local it = session.items[id]
                        if it and it.status == "anomaly" and remaining(it) <= 0 then
                            it.status = "done"
                            it.tDone = t
                            log(session, "done", it.id, ("거래완료: %s %d골"):format(who, it.price), t)
                        end
                    end
                end
            end
        end
        if left > 0 then payOut(session, who, left, t) end
    end
    return rec
end
