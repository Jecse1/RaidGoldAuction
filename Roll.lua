-- 주사위 분배: /주사위 100 결과를 읽어 하이(최고) 또는 로우(최저) 당첨자를 정한다. (게임 API를 쓰지 않는 순수 로직)
local _, ns = ...
local R = {}
R.__index = R
ns.Roll = R

R.MODE_NAME = { high = "하이", low = "로우" }

-- 한국어 클라이언트: "Jecse Jecse님이 주사위를 굴려 26이 나왔습니다. (1-100)"
local FALLBACKS = {
    "^(.+)님이 주사위를 굴려 (%d+).- 나왔습니다%.? ?%((%d+)%-(%d+)%)",
    "^(.+) rolls (%d+) %((%d+)%-(%d+)%)",
}

-- 게임의 문구 틀(RANDOM_ROLL_RESULT)을 패턴으로 바꾼다. 조사 선택 표기(|1이;가;)는 어느 쪽이든 받는다.
function R.MakePattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then return nil end
    local order, n = {}, 0
    local p = fmt:gsub("|1.-;.-;", "\1")
    p = p:gsub("%%(%d)%$([sd])", function(i, t) n = n + 1 order[n] = tonumber(i) return "\2" .. t end)
    p = p:gsub("%%([sd])", function(t) n = n + 1 order[n] = n return "\2" .. t end)
    p = p:gsub("([%^%$%(%)%.%[%]%*%+%-%?%%])", "%%%1")
    p = p:gsub("\2s", "(.+)"):gsub("\2d", "(%%d+)"):gsub("\1", ".-")
    if n ~= 4 then return nil end
    return "^" .. p, order
end

-- 주사위 문구면 이름, 결과, 최소, 최대를 돌려준다.
function R.Parse(text, pattern, order)
    if type(text) ~= "string" then return nil end
    -- 화면에서 확인한 형식을 먼저 본다. 문구 틀로 만든 패턴은 그 밖의 언어를 위한 것이다.
    for _, fb in ipairs(FALLBACKS) do
        local name, n, lo, hi = text:match(fb)
        if name then return name, tonumber(n), tonumber(lo), tonumber(hi) end
    end
    if pattern then
        local c = { text:match(pattern) }
        if #c == 4 then
            local v = {}
            for i = 1, 4 do v[(order and order[i]) or i] = c[i] end
            if tonumber(v[2]) and tonumber(v[3]) and tonumber(v[4]) then
                return v[1], tonumber(v[2]), tonumber(v[3]), tonumber(v[4])
            end
        end
    end
    return nil
end

-- 판정: 같은 숫자가 나온 사람은 순위와 상관없이 모두 탈락. 남은 사람 중 최고(하이) 또는 최저(로우)가 당첨.
-- 돌려주는 값: 당첨 기록(없으면 nil), 동수 탈락 묶음 목록 { { n = 숫자, names = { ... } }, ... }
function R.Judge(rolls, mode)
    local count = {}
    for _, r in ipairs(rolls) do count[r.n] = (count[r.n] or 0) + 1 end
    local winner, tiesBy, ties = nil, {}, {}
    for _, r in ipairs(rolls) do
        if count[r.n] > 1 then
            if not tiesBy[r.n] then
                tiesBy[r.n] = { n = r.n, names = {} }
                ties[#ties + 1] = tiesBy[r.n]
            end
            table.insert(tiesBy[r.n].names, r.name)
        elseif not winner or (mode == "low" and r.n < winner.n) or (mode ~= "low" and r.n > winner.n) then
            winner = r
        end
    end
    table.sort(ties, function(a, b) if mode == "low" then return a.n < b.n end return a.n > b.n end)
    return winner, ties
end

-- 하이와 로우를 한 번의 주사위로 함께 정한다: 가장 높은 사람이 하이 칸, 가장 낮은 사람이 로우 칸을 가져간다.
-- opts: piles = { high = { 링크... }, low = { 링크... } } (한쪽만 있어도 된다), time(제한 시간),
--       isMember(name) -> bool (없으면 모두 인정), say, log, onEnd(result, winners, ties), onChange
function R.New(opts)
    local self = setmetatable({}, R)
    self.piles, self.modes = {}, {}
    for _, mode in ipairs({ "high", "low" }) do
        local links = opts.piles and opts.piles[mode]
        if links and #links > 0 then
            self.piles[mode] = links
            self.modes[#self.modes + 1] = mode
        end
    end
    self.time = math.max(5, tonumber(opts.time) or 15)
    self.warn = math.min(5, self.time - 1)
    self.isMember = opts.isMember
    self.say = opts.say or function() end
    self.log = opts.log or function() end
    self.onEnd = opts.onEnd or function() end
    self.onChange = opts.onChange or function() end
    self.rolls, self.seen = {}, {}
    self.phase = "new"
    return self
end

function R:Label() return "[주사위]" end

-- 아이템 링크를 한 줄 255자 제한에 맞춰 여러 줄로 나눈다.
function R.LinkLines(links, prefix, limit)
    limit = limit or 240
    local lines, cur = {}, prefix or ""
    for _, link in ipairs(links) do
        local add = (cur == "" or cur == prefix) and (cur .. link) or (cur .. " " .. link)
        if #add > limit and cur ~= "" and cur ~= prefix then
            lines[#lines + 1] = cur
            cur = link
        else
            cur = add
        end
    end
    if cur ~= "" then lines[#lines + 1] = cur end
    return lines
end

function R:Start(now)
    self.phase, self.t0, self.deadline = "open", now, now + self.time
    local rule
    if #self.modes == 2 then
        rule = "가장 높은 사람이 하이, 가장 낮은 사람이 로우 아이템을 가져갑니다."
    elseif self.modes[1] == "low" then
        rule = "가장 낮은 사람이 로우 아이템을 가져갑니다."
    else
        rule = "가장 높은 사람이 하이 아이템을 가져갑니다."
    end
    self.say(("%s 지금부터 %d초 안에 /주사위 100 을 한 번만 굴리세요. %s 같은 숫자는 모두 탈락."):format(self:Label(), self.time, rule), "warn")
    local n = 0
    for _, mode in ipairs(self.modes) do
        n = n + #self.piles[mode]
        for _, line in ipairs(R.LinkLines(self.piles[mode], R.MODE_NAME[mode] .. " : ")) do self.say(line, "raid") end
    end
    self.log("roll", ("주사위 시작 (%d초, 아이템 %d개)"):format(self.time, n))
    self.onChange()
end

function R:Remaining(now)
    if self.phase ~= "open" then return 0 end
    return math.max(0, self.deadline - now)
end

function R:Tick(now)
    if self.phase == "new" then self:Start(now) return end
    if self.phase ~= "open" then return end
    if not self.warned and now >= self.deadline - self.warn then
        self.warned = true
        self.say(("%s 마감 %d초 전"):format(self:Label(), self.warn), "raid")
    end
    if now >= self.deadline then self:Finish() end
end

-- 주사위 한 번을 처리한다. 인정되면 true.
function R:OnRoll(name, n, lo, hi, now)
    if self.phase ~= "open" or not name or not n then return false end
    if self.isMember and not self.isMember(name) then
        self.log("roll", ("%s: 무시 (공격대 명단에 없음, 굴린 값 %d)"):format(name, n))
        return false
    end
    if lo ~= 1 or hi ~= 100 then
        self.log("roll", ("%s: 무효 (1-100 이 아닌 주사위 %d-%d)"):format(name, lo or 0, hi or 0))
        return false
    end
    if self.seen[name] then
        self.log("roll", ("%s: 무효 (이미 굴림, 처음 값 %d 유지 / 다시 굴린 값 %d)"):format(name, self.seen[name], n))
        return false
    end
    self.seen[name] = n
    self.rolls[#self.rolls + 1] = { name = name, n = n, t = now }
    self.log("roll", ("%s: %d"):format(name, n))
    self.onChange()
    return true
end

-- 화면 표시용: 높은 숫자부터 정렬한 목록 (동수는 tied = true, 당첨은 win = "하이" / "로우" / "하이 · 로우")
function R:Board()
    local count, list = {}, {}
    for _, r in ipairs(self.rolls) do count[r.n] = (count[r.n] or 0) + 1 end
    for i, r in ipairs(self.rolls) do list[i] = { name = r.name, n = r.n, tied = count[r.n] > 1 } end
    table.sort(list, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.name < b.name
    end)
    local marks = {}
    for _, mode in ipairs(self.modes) do
        local w = R.Judge(self.rolls, mode)
        if w then marks[w.name] = marks[w.name] and (marks[w.name] .. " · " .. R.MODE_NAME[mode]) or R.MODE_NAME[mode] end
    end
    for _, r in ipairs(list) do r.win = marks[r.name] end
    return list
end

function R:Finish()
    if self.phase ~= "open" then return end
    self.phase = "done"
    local winners, parts, any = {}, {}, false
    local _, ties = R.Judge(self.rolls, "high")
    for _, mode in ipairs(self.modes) do
        local w = R.Judge(self.rolls, mode)
        winners[mode] = w
        if w then
            any = true
            parts[#parts + 1] = ("%s 당첨: %s (%d)"):format(R.MODE_NAME[mode], w.name, w.n)
        end
    end
    local tieText = {}
    for _, tie in ipairs(ties) do tieText[#tieText + 1] = ("%d(%s)"):format(tie.n, table.concat(tie.names, ", ")) end
    local tail = #tieText > 0 and (" / 동수 탈락: " .. table.concat(tieText, " ")) or ""
    if any then
        self.say(("%s %s%s"):format(self:Label(), table.concat(parts, " / "), tail), "warn")
        for _, mode in ipairs(self.modes) do
            local w = winners[mode]
            if w then
                for _, line in ipairs(R.LinkLines(self.piles[mode], ("%s 당첨 %s : "):format(R.MODE_NAME[mode], w.name))) do self.say(line, "raid") end
            end
        end
        self.log("roll", table.concat(parts, " / ") .. tail)
        self.onEnd("won", winners, ties)
    else
        self.say(("%s 당첨자 없음 (%s)%s - 다시 굴립니다."):format(self:Label(),
            #self.rolls == 0 and "참여 없음" or "전원 동수 탈락", tail), "warn")
        self.log("roll", "당첨자 없음" .. tail)
        self.onEnd("none", winners, ties)
    end
end

function R:ForceEnd() self:Finish() end

function R:Cancel()
    if self.phase == "done" then return end
    local started = self.phase == "open"
    self.phase = "done"
    if started then self.say(self:Label() .. " 주사위가 취소되었습니다.", "raid") end
    self.log("roll", "주사위 취소")
    self.onEnd("cancel")
end
