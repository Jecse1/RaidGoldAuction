-- 경매 한 건의 진행 규칙. 시간은 밖에서 넣어 준다. (게임 API를 쓰지 않는 순수 로직)
--   예고(pre) -> 입찰 대기(open) -> 최고가 후 대기(wait) -> 마감 카운트(closing) -> 마감 판정(final) -> 종료(done)
--
-- 마감 판정: 카운트가 끝나면 채팅에 "0"을 보내고, 그 "0"이 서버를 거쳐 내 채팅창에 돌아올 때까지 입찰을 받는다.
-- 서버는 채팅을 한 줄로 순서를 매기므로, 채팅창에서 "0"보다 위에 찍힌 입찰은 인정되고 아래에 찍힌 입찰은 무효가 된다.
-- 진행자와 입찰자 사이의 통신 지연과 무관하게, 모두가 보는 채팅 순서가 곧 판정 기준이 된다.
local _, ns = ...
local A = {}
A.__index = A
ns.Auction = A

-- opts: link, start, inc, pre, wait, count, nobid, announceBids, now,
--       say(text, kind), log(kind, text), onEnd(result, top), onChange()
function A.New(opts)
    local self = setmetatable({}, A)
    self.link = opts.link or "?"
    self.start = opts.start or 50
    self.inc = opts.inc or 10
    self.step = opts.step or self.inc      -- 인정하는 금액 단위 (1이면 제한 없음)
    self.roundDown = opts.roundDown        -- 단위에 안 맞는 금액을 무효로 하지 않고 내림해서 인정
    self.pre = opts.pre or 5
    self.wait = opts.wait or 5
    self.count = opts.count or 5
    self.nobid = opts.nobid or 20
    self.announceBids = opts.announceBids ~= false
    -- 묶음 경매: 같은 아이템 qty개를 한 번에 경매한다. 상위 qty명이 낙찰받고, 모두 qty등 가격(낙찰자 중 최저 입찰가)을 낸다.
    self.qty = math.max(1, math.min(3, opts.qty or 1))
    self.say = opts.say or function() end
    self.log = opts.log or function() end
    self.onEnd = opts.onEnd or function() end
    self.onChange = opts.onChange or function() end
    self.bids = {}      -- 유효 입찰 { name, amount, t } (마지막이 최고가)
    self.bidders = {}   -- 유효 입찰을 한 적 있는 사람
    self.gaveup = {}    -- 포기한 사람
    self.gaveupOrder = {}
    self.phase = "pre"
    self.result = nil
    if opts.resume then
        self:_resume(opts.resume, opts.now or 0)
    else
        self:_begin(opts.now or 0)
    end
    return self
end

-- 끝난 경매를 이어서 다시 연다. 이전 입찰 내역과 포기자를 그대로 물려받는다.
-- resume: { bids = { {name, amount}, ... }, gaveup = { name, ... } }
function A:_resume(resume, now)
    for _, b in ipairs(resume.bids or {}) do
        self.bids[#self.bids + 1] = { name = b.name, amount = b.amount, t = now }
        self.bidders[b.name] = true
    end
    for _, name in ipairs(resume.gaveup or {}) do
        self.gaveup[name] = true
        self.gaveupOrder[#self.gaveupOrder + 1] = name
    end
    local top = self:Top()
    self.log("resume", "진행자가 경매를 재개")
    if top then
        self.say(("%s 경매 재개! 현재 최고가 %d골 %s - %d골 이상 입찰하세요."):format(self.link, top.amount, top.name, self:MinBid()), "warn")
        self:_wait(now)
    else
        self:_open(now, true)
    end
end

function A:Top() return self.bids[#self.bids] end

-- 현재 낙찰권에 든 사람들(입찰가 높은 순)과 낙찰가. 한 사람은 자신의 가장 높은 입찰만 센다.
-- 낙찰가는 낙찰자 중 가장 낮은 입찰가다. (2개면 2등가, 3개면 3등가. 입찰자가 모자라면 마지막 낙찰자의 입찰가)
function A:Winners()
    local best, order = {}, {}
    for _, b in ipairs(self.bids) do
        if not best[b.name] then order[#order + 1] = b.name end
        best[b.name] = b.amount      -- 입찰은 항상 오르므로 나중 것이 그 사람의 최고가
    end
    table.sort(order, function(x, y) return best[x] > best[y] end)
    local list = {}
    for i = 1, math.min(self.qty, #order) do
        list[i] = { name = order[i], amount = best[order[i]] }
    end
    return list, (#list > 0 and list[#list].amount or nil)
end

function A:IsWinner(name)
    for _, w in ipairs((self:Winners())) do
        if w.name == name then return true end
    end
    return false
end

local function names(list)
    local t = {}
    for i, w in ipairs(list) do t[i] = w.name end
    return table.concat(t, ", ")
end

function A:MinBid()
    local top = self:Top()
    if top then return top.amount + self.inc end
    return self.start
end

function A:_startCount(purpose, n, now)
    self.counting = purpose
    if n <= 0 then
        self.countLeft = 0
        self.nextAt = now
        return
    end
    self.say(tostring(n), "count")
    self.countLeft = n - 1
    self.nextAt = now + 1
    self.phaseEnd = now + n
end

function A:_begin(now)
    if self.pre <= 0 then
        -- 예고 시간이 0초면 예고와 카운트 없이 바로 시작한다.
        self:_open(now, true)
        return
    end
    self.phase = "pre"
    if self.qty > 1 then
        self.say(("%s x%d 묶음 경매 - %d초 후 시작. 상위 %d명이 %d등 가격에 낙찰 (시작가 %d골 / %d골 단위)"):format(
            self.link, self.qty, self.pre, self.qty, self.qty, self.start, self.inc), "warn")
    else
        self.say(("%s %d초 후 경매를 시작합니다. (시작가 %d골 / %d골 단위)"):format(self.link, self.pre, self.start, self.inc), "warn")
    end
    self.log("pre", ("경매 예고 (시작가 %d골, 단위 %d골)"):format(self.start, self.inc))
    self:_startCount("pre", self.pre, now)
end

function A:_open(now, direct)
    self.phase = "open"
    self.counting = nil
    if self.qty > 1 and direct then
        self.say(("%s x%d 묶음 경매 시작! 상위 %d명이 %d등 가격에 낙찰 (시작가 %d골 / %d골 단위)"):format(
            self.link, self.qty, self.qty, self.qty, self.start, self.inc), "warn")
    elseif direct then
        self.say(("%s 경매 시작! (시작가 %d골 / %d골 단위)"):format(self.link, self.start, self.inc), "warn")
    else
        self.say(("%s 경매 시작! %d골부터 입찰하세요."):format(self.link, self.start), "warn")
    end
    self.log("open", "경매 시작")
    if self.nobid and self.nobid > 0 then
        self.nextAt = now + self.nobid
        self.phaseEnd = self.nextAt
    else
        self.nextAt = nil
        self.phaseEnd = nil
    end
end

function A:_wait(now)
    self.phase = "wait"
    self.counting = nil
    self.nextAt = now + self.wait
    self.phaseEnd = self.nextAt
end

function A:_closing(now)
    self.phase = "closing"
    local top = self:Top()
    if top and self.qty > 1 then
        local w, price = self:Winners()
        self.say(("마감 임박 - 낙찰 예정: %s (각 %d골)"):format(names(w), price), "raid")
    elseif top then
        self.say(("%d골 %s 마감 임박"):format(top.amount, top.name), "raid")
    else
        self.say("입찰 없음 - 유찰 임박", "raid")
    end
    self.log("closing", "마감 카운트 시작")
    self:_startCount("close", self.count, now)
end

A.CLOSE_MARK = "0"
A.FINAL_TIMEOUT = 3

function A:_final(now)
    self.counting = nil
    local sent = self.say(A.CLOSE_MARK, "mark")
    if not sent then
        -- 채팅으로 나가지 않는 상황(혼자 시험 등)에서는 기다릴 것이 없다.
        self:_finish(self:Top() and "sold" or "unsold")
        return
    end
    self.phase = "final"
    self.nextAt = now + A.FINAL_TIMEOUT
    self.phaseEnd = self.nextAt
    self.log("final", "마감 표시(0) 전송 - 채팅 순서 확인 중")
end

-- 내가 보낸 "0"이 채팅으로 돌아왔다. 그 전에 도착한 입찰이 없었으므로 마감한다.
function A:ConfirmClose()
    if self.phase ~= "final" then return false end
    self:_finish(self:Top() and "sold" or "unsold")
    self.onChange()
    return true
end

function A:_finish(result)
    if self.phase == "done" then return end
    self.phase = "done"
    self.counting = nil
    self.nextAt = nil
    self.phaseEnd = nil
    self.result = result
    local top = self:Top()
    local winners, price = self:Winners()
    if result == "sold" and self.qty > 1 then
        local left = self.qty - #winners
        self.say(("%s x%d 낙찰! %s - 각 %d골%s"):format(self.link, #winners, names(winners), price,
            left > 0 and (" (남은 %d개 유찰)"):format(left) or ""), "warn")
        for _, w in ipairs(winners) do
            self.log("sold", ("낙찰: %s %d골 (본인 입찰가 %d골, 묶음 %d개의 %d등가)"):format(w.name, price, w.amount, self.qty, #winners))
        end
    elseif result == "sold" then
        self.say(("%s %d골 %s 낙찰!"):format(self.link, top.amount, top.name), "warn")
        self.log("sold", ("낙찰: %s %d골"):format(top.name, top.amount))
    elseif result == "unsold" then
        self.say(("%s 유찰"):format(self.link), "warn")
        self.log("unsold", "유찰 (입찰 없음)")
    else
        self.say(("%s 경매가 취소되었습니다."):format(self.link), "warn")
        self.log("cancel", "진행자가 경매를 취소")
    end
    self.onEnd(result, top, winners, price)
end

-- 낙찰권 밖의 입찰자가 한 명 이상 있고, 그들이 모두 포기했는가
function A:_othersAllGaveUp()
    local top = self:Top()
    if not top then return false end
    local winning = {}
    for _, w in ipairs((self:Winners())) do winning[w.name] = true end
    local others = 0
    for name in pairs(self.bidders) do
        if not winning[name] then
            others = others + 1
            if not self.gaveup[name] then return false end
        end
    end
    return others > 0
end

-- 주기적으로 호출한다.
function A:Tick(now)
    local guard = 0
    while self.phase ~= "done" and self.nextAt and now >= self.nextAt and guard < 20 do
        guard = guard + 1
        if self.counting then
            if self.countLeft > 0 then
                self.say(tostring(self.countLeft), "count")
                self.countLeft = self.countLeft - 1
                self.nextAt = self.nextAt + 1
                if now - self.nextAt > 2 then self.nextAt = now + 1 end
            elseif self.counting == "pre" then
                self:_open(now)
            else
                self:_final(now)
            end
        elseif self.phase == "open" or self.phase == "wait" then
            self:_closing(now)
        elseif self.phase == "final" then
            -- "0"이 돌아오지 않았다(전송 실패 등). 더 기다리지 않고 마감한다.
            self.log("final", "마감 표시 확인 실패 - 시간 초과로 마감")
            self:_finish(self:Top() and "sold" or "unsold")
        else
            self.nextAt = nil
        end
        self.onChange()
    end
end

-- 공격대 채팅 한 줄을 넣는다. 반환: "bid" | "giveup" | "invalid" | "ignored" | nil
function A:OnChat(name, text, now)
    if self.phase == "done" then return nil end
    local kind, amount = ns.Parser.Parse(text)
    if not kind then return nil end
    local top = self:Top()

    if kind == "giveup" then
        if top and self:IsWinner(name) then
            self.log("ignored", ("%s: 낙찰권에 있는 사람의 포기는 무시"):format(name))
            return "ignored"
        end
        if self.gaveup[name] then return "ignored" end
        self.gaveup[name] = true
        self.gaveupOrder[#self.gaveupOrder + 1] = name
        self.log("giveup", ("%s 포기"):format(name))
        if self.phase == "wait" and self:_othersAllGaveUp() then
            self.log("early", "경쟁자 전원 포기 - 바로 마감 카운트")
            self:_closing(now)
        end
        self.onChange()
        return "giveup"
    end

    local reason
    local typed = amount
    if self.phase == "pre" then
        reason = "시작 전 입찰"
    elseif self.gaveup[name] then
        reason = "포기자의 입찰"
    elseif top and top.name == name then
        reason = "최고 입찰자의 재입찰"
    else
        -- 금액 단위: 10골 단위면 124, 125, 79는 무효. 내림 옵션이 켜져 있으면 2657은 2650으로 인정한다.
        if self.step > 1 and amount % self.step ~= 0 then
            if self.roundDown then
                amount = amount - amount % self.step
            else
                reason = ("단위 불일치 (%d골 단위만 가능)"):format(self.step)
            end
        end
        if not reason and amount < self:MinBid() then
            reason = ("금액 미달 (최소 %d골)"):format(self:MinBid())
        end
    end
    if reason then
        self.log("invalid", ("%s %d골 무효: %s"):format(name, typed, reason))
        self.onChange()
        return "invalid"
    end

    local late = self.phase == "final"
    self.bids[#self.bids + 1] = { name = name, amount = amount, t = now }
    self.bidders[name] = true
    local cut = (typed ~= amount) and (" (%d골에서 내림)"):format(typed) or ""
    self.log("bid", ("%s %d골 입찰%s%s"):format(name, amount, cut, late and " (0보다 먼저 도착 - 인정)" or ""))
    if late then self.say(("0 전에 들어온 입찰 인정 - 경매를 이어갑니다."), "raid") end
    if self.announceBids and self.qty > 1 then
        local w, price = self:Winners()
        self.say(("최고가 %d골 - %s%s / 낙찰권: %s / 현재 낙찰가 %d골"):format(amount, name, cut, names(w), price), "raid")
    elseif self.announceBids then
        self.say(("최고가 %d골 - %s%s"):format(amount, name, cut), "raid")
    end
    if self:_othersAllGaveUp() then
        self.log("early", "경쟁자 전원 포기 - 바로 마감 카운트")
        self:_closing(now)
    else
        self:_wait(now)
    end
    self.onChange()
    return "bid"
end

-- 진행자 조작: 마지막 입찰 취소 (오입력 대응)
function A:Undo(now)
    if self.phase == "done" or self.phase == "pre" then return false end
    local top = self:Top()
    if not top then return false end
    self.bids[#self.bids] = nil
    self.log("undo", ("진행자가 입찰 취소: %s %d골"):format(top.name, top.amount))
    local prev = self:Top()
    if prev then
        self.say(("입찰 취소 - 최고가 %d골 %s (으)로 되돌립니다."):format(prev.amount, prev.name), "raid")
        self:_wait(now)
    else
        self.say(("입찰 취소 - 시작가 %d골부터 다시 받습니다."):format(self.start), "raid")
        self.phase = "open"
        self.counting = nil
        if self.nobid and self.nobid > 0 then
            self.nextAt = now + self.nobid
            self.phaseEnd = self.nextAt
        else
            self.nextAt, self.phaseEnd = nil, nil
        end
    end
    self.onChange()
    return true
end

-- 진행자 조작: 경매 취소
function A:Cancel()
    if self.phase == "done" then return false end
    self:_finish("cancel")
    return true
end

-- 진행자 조작: 즉시 마감
function A:ForceEnd()
    if self.phase == "done" or self.phase == "pre" then return false end
    self.log("force", "진행자가 즉시 마감")
    self:_finish(self:Top() and "sold" or "unsold")
    return true
end
