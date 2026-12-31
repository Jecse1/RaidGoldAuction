-- 화면: 전리품 목록 / 경매 진행 / 거래·정산 3단 구성 + 로그 + 설정
local _, ns = ...
local Ledger = ns.Ledger
local UI = {}
ns.UI = UI

local C = {
    bg = { 0.040, 0.047, 0.062 }, panel = { 0.060, 0.069, 0.089 }, row = { 0.085, 0.096, 0.122 },
    rowHover = { 0.11, 0.12, 0.15 }, rowSel = { 0.150, 0.128, 0.060 }, line = { 0.150, 0.168, 0.208 },
    accent = { 0.949, 0.757, 0.306 }, text = { 0.91, 0.895, 0.85 }, dim = { 0.52, 0.545, 0.585 },
    gold = { 0.949, 0.757, 0.306 }, green = { 0.34, 0.78, 0.52 }, red = { 0.90, 0.33, 0.29 },
    orange = { 0.95, 0.60, 0.26 }, redBg = { 0.115, 0.066, 0.070 }, input = { 0.028, 0.033, 0.044 },
    ink = { 0.05, 0.05, 0.06 }, redLine = { 0.35, 0.165, 0.157 },
}
local QUALITY = {
    [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 }, [6] = { 0.9, 0.8, 0.5 },
}
local QUALITY_NAME = { [2] = "고급 이상", [3] = "희귀 이상", [4] = "영웅 이상" }
local STATUS = {
    wait = { "대기", C.dim }, bidding = { "진행", C.accent }, sold = { "낙찰", C.gold },
    done = { "완료", C.green }, anomaly = { "이상거래", C.red }, dice = { "주사위", C.orange },
    unsold = { "유찰", C.dim }, record = { "기록", C.dim }, de = { "뽀각", C.orange },
}
local W, H = 960, 560

-- ---------------------------------------------------------------- 부품
local function tex(parent, layer, c, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(c[1], c[2], c[3], a or 1)
    return t
end

local function fs(parent, size, c, justify)
    local t = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local font = t:GetFont()
    t:SetFont(font or STANDARD_TEXT_FONT, size or 12, "")
    c = c or C.text
    t:SetTextColor(c[1], c[2], c[3])
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

local function color(t, c) t:SetTextColor(c[1], c[2], c[3]) end

-- 1픽셀 테두리. 반환값의 Color(c, a)로 색을 바꾼다.
local function border(f, c, a)
    local b = { parts = {} }
    for i = 1, 4 do b.parts[i] = tex(f, "BORDER", c, a) end
    local t, bt, l, r = b.parts[1], b.parts[2], b.parts[3], b.parts[4]
    t:SetHeight(1) t:SetPoint("TOPLEFT") t:SetPoint("TOPRIGHT")
    bt:SetHeight(1) bt:SetPoint("BOTTOMLEFT") bt:SetPoint("BOTTOMRIGHT")
    l:SetWidth(1) l:SetPoint("TOPLEFT") l:SetPoint("BOTTOMLEFT")
    r:SetWidth(1) r:SetPoint("TOPRIGHT") r:SetPoint("BOTTOMRIGHT")
    function b:Color(col, alpha)
        for i = 1, 4 do self.parts[i]:SetColorTexture(col[1], col[2], col[3], alpha or 1) end
    end
    return b
end

-- 이름에 직업 색을 입힌다. (직업을 모르면 기본 글자색)
local function cname(name)
    if not name then return "?" end
    local r, g, b = ns.ClassColor(name)
    if not r then return name end
    return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, name)
end

local COIN = "Interface\\MoneyFrame\\UI-GoldIcon"

local function panel(parent, title, x, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f:SetPoint("TOPLEFT", x, -48)
    tex(f, "BACKGROUND", C.panel):SetAllPoints()
    border(f, C.line)
    f.title = fs(f, 13, C.text)
    f.title:SetPoint("TOPLEFT", 14, -12)
    f.title:SetText(title)
    f.note = fs(f, 11, C.dim, "RIGHT")
    f.note:SetPoint("TOPRIGHT", -12, -13)
    local line = tex(f, "ARTWORK", C.line)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 0, -36)
    line:SetPoint("TOPRIGHT", 0, -36)
    return f
end

-- 공유받은 화면은 보기 전용: 이동(탭, 목록 전환)을 뺀 모든 버튼과 입력을 막는다. 설정 탭은 내 설정이라 그대로 둔다.
local lockNoticeAt = -100
function UI.Locked()
    local s = ns.View()
    return s and s.remote and (UI.page or "auction") ~= "settings" or false
end
local function lockNotice()
    if GetTime() - lockNoticeAt > 5 then
        lockNoticeAt = GetTime()
        ns.Print("공유받은 화면은 보기 전용입니다. 조작은 진행자만 할 수 있습니다.")
    end
end

local function button(parent, text, w, h, kind)
    local b = CreateFrame("Button", nil, parent)
    local rawSetScript = b.SetScript
    function b:SetScript(event, fn)
        if event == "OnClick" and fn then
            rawSetScript(self, event, function(...)
                if not self.nav and UI.Locked() then lockNotice() return end
                return fn(...)
            end)
        else
            rawSetScript(self, event, fn)
        end
    end
    b:SetSize(w, h or 26)
    b.bg = tex(b, "BACKGROUND", C.row)
    b.bg:SetAllPoints()
    b.label = fs(b, 12, C.text, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    b.edge = border(b, C.line)
    function b:SetKind(k)
        self.kind = k
        local c, edge, label = C.row, C.line, C.text
        if k == "primary" then
            c, edge, label = C.accent, C.accent, C.ink
        elseif k == "danger" then
            c, edge, label = C.redBg, C.redLine, C.red
        elseif k == "on" then
            c, edge, label = C.rowSel, C.accent, C.accent
        elseif k == "quiet" then
            c, edge, label = C.bg, C.bg, C.dim
        end
        self.base = c
        self.bg:SetColorTexture(c[1], c[2], c[3], 1)
        self.edge:Color(edge, (k == "on") and 0.55 or 1)
        color(self.label, label)
    end
    function b:SetOn(on)
        if on then
            self:Enable()
            self:SetAlpha(1)
        else
            self:Disable()
            self:SetAlpha(0.35)
        end
    end
    b:SetKind(kind)
    b:SetScript("OnEnter", function(self)
        local c = self.base
        self.bg:SetColorTexture(math.min(1, c[1] + 0.07), math.min(1, c[2] + 0.07), math.min(1, c[3] + 0.07), 1)
    end)
    b:SetScript("OnLeave", function(self)
        local c = self.base
        self.bg:SetColorTexture(c[1], c[2], c[3], 1)
    end)
    return b
end

local allEdits = {}
local function commitEdits()
    for _, e in ipairs(allEdits) do
        if e:HasFocus() then e:ClearFocus() end
    end
end

local function edit(parent, w, numeric, onCommit)
    local e = CreateFrame("EditBox", nil, parent)
    allEdits[#allEdits + 1] = e
    e:SetSize(w, 24)
    e:SetAutoFocus(false)
    local font = GameFontHighlight:GetFont()
    e:SetFont(font or STANDARD_TEXT_FONT, 12, "")
    e:SetTextColor(C.text[1], C.text[2], C.text[3])
    e:SetJustifyH("CENTER")
    e:SetMaxLetters(7)
    if numeric then e:SetNumeric(true) end
    tex(e, "BACKGROUND", C.input):SetAllPoints()
    local under = tex(e, "BORDER", C.line)
    under:SetHeight(1)
    under:SetPoint("BOTTOMLEFT")
    under:SetPoint("BOTTOMRIGHT")
    local function commit(self)
        if self.committing then return end
        self.committing = true
        if onCommit and not UI.Locked() then onCommit(tonumber(self:GetText())) elseif onCommit then ns.Refresh() end
        self.committing = false
    end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEditFocusLost", commit)
    function e:Set(v)
        if not self:HasFocus() then self:SetText(tostring(v or "")) end
    end
    return e
end

local function check(parent, text, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(300, 22)
    local box = tex(b, "BACKGROUND", C.input)
    box:SetSize(16, 16)
    box:SetPoint("LEFT")
    b.mark = tex(b, "ARTWORK", C.accent)
    b.mark:SetSize(10, 10)
    b.mark:SetPoint("CENTER", box, "CENTER")
    local l = fs(b, 12)
    l:SetPoint("LEFT", box, "RIGHT", 8, 0)
    l:SetText(text)
    function b:Update() self.mark:SetShown(get() and true or false) end
    b:SetScript("OnClick", function(self)
        set(not get())
        self:Update()
        ns.Refresh()
    end)
    return b
end

local function list(parent, w, h, rowH, create, update)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(w, h)
    f.rows, f.data, f.offset = {}, {}, 0
    local n = math.floor(h / rowH)
    for i = 1, n do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(w, rowH - 2)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        r.bg = tex(r, "BACKGROUND", C.rowSel, 0)
        r.bg:SetAllPoints()
        r.selBar = tex(r, "ARTWORK", C.accent)
        r.selBar:SetWidth(2)
        r.selBar:SetPoint("TOPLEFT")
        r.selBar:SetPoint("BOTTOMLEFT")
        r.selBar:Hide()
        local under = tex(r, "BORDER", C.line)
        under:SetHeight(1)
        under:SetPoint("BOTTOMLEFT", 0, -1)
        under:SetPoint("BOTTOMRIGHT", 0, -1)
        local hover = tex(r, "HIGHLIGHT", { 1, 1, 1 }, 0.035)
        hover:SetAllPoints()
        function r:SetSel(on, bar)
            self.bg:SetColorTexture(C.rowSel[1], C.rowSel[2], C.rowSel[3], on and 1 or 0)
            self.selBar:SetShown(on and bar ~= false)
        end
        create(r)
        r:Hide()
        f.rows[i] = r
    end
    function f:Render()
        for i = 1, n do
            local r, d = self.rows[i], self.data[i + self.offset]
            r.data = d
            if d then
                r:Show()
                update(r, d, i + self.offset)
            else
                r:Hide()
            end
        end
    end
    function f:SetData(data)
        self.data = data
        self.offset = math.max(0, math.min(#data - n, self.offset))
        self:Render()
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(self, delta)
        self.offset = math.max(0, math.min(#self.data - n, self.offset - delta))
        self:Render()
    end)
    return f
end

local function icon(itemID)
    local t
    if itemID then
        if GetItemIcon then t = GetItemIcon(itemID) end
        if not t and C_Item and C_Item.GetItemIconByID then t = C_Item.GetItemIconByID(itemID) end
    end
    return t or 134400
end

local function clock(t) return date("%H:%M", t or 0) end

local function gold(n) return ("%d골"):format(n or 0) end

local function plain(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cnIQ%d:", ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|r", "")
    return text
end

-- 뽀각 결과 표시: 아이콘 + 등급 색 이름 + 개수  (예: [아이콘] 눈부신 큰 결정 x1)
local function deResult(it, size)
    local out = it.deOut
    if not out then return "?" end
    local link = out:match("(|c.-|Hitem:.-|h%[.-%]|h|r)")
    if not link then return plain(out) end
    local count = tonumber(out:match("|rx(%d+)$")) or 1
    local id = tonumber(link:match("item:(%d+)"))
    local q = QUALITY[ns.LinkQuality(link)] or C.text
    return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t |cff%02x%02x%02x%s|r x%d"):format(tostring(icon(id)), size or 14, size or 14,
        math.floor(q[1] * 255), math.floor(q[2] * 255), math.floor(q[3] * 255), link:match("%[(.-)%]") or "?", count)
end

-- ---------------------------------------------------------------- 선택 상태
local function session() return ns.View() end

local function selected()
    local s = session()
    return s and UI.sel and s.items[UI.sel] or nil
end

local function isLive(s) return s and ns.db.live == s.id end

-- ---------------------------------------------------------------- 왼쪽: 전리품
local function buildLoot(page)
    local p = panel(page, "전리품", 12, 280, 500)
    UI.loot = p
    p.fAuc = button(p, "경매 대상", 126, 22)
    p.fAuc:SetPoint("TOPLEFT", 12, -44)
    p.fAll = button(p, "전체 획득 기록", 126, 22)
    p.fAll:SetPoint("LEFT", p.fAuc, "RIGHT", 4, 0)
    p.fAuc.nav, p.fAll.nav = true, true
    p.fAuc:SetScript("OnClick", function() UI.showAll = false ns.Refresh() end)
    p.fAll:SetScript("OnClick", function() UI.showAll = true ns.Refresh() end)

    p.list = list(p, 256, 336, 42, function(r)
        r.iconBox = CreateFrame("Frame", nil, r)
        r.iconBox:SetSize(30, 30)
        r.iconBox:SetPoint("LEFT", 8, 0)
        r.icon = r.iconBox:CreateTexture(nil, "ARTWORK")
        r.icon:SetPoint("TOPLEFT", 1, -1)
        r.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        r.iconEdge = border(r.iconBox, C.line)
        r.name = fs(r, 12)
        r.name:SetPoint("TOPLEFT", 46, -6)
        r.name:SetWidth(146)
        r.sub = fs(r, 10, C.dim)
        r.sub:SetPoint("BOTTOMLEFT", 46, 6)
        r.sub:SetWidth(146)
        r.pill = CreateFrame("Frame", nil, r)
        r.pill:SetSize(44, 17)
        r.pill:SetPoint("RIGHT", -8, 0)
        r.pillBg = tex(r.pill, "BACKGROUND", C.accent, 0)
        r.pillBg:SetAllPoints()
        r.pillEdge = border(r.pill, C.line)
        r.tag = fs(r.pill, 10, C.dim, "CENTER")
        r.tag:SetPoint("CENTER")
        r:SetScript("OnClick", function(self)
            UI.sel = self.data and self.data.id
            ns.Refresh()
        end)
        r:SetScript("OnEnter", function(self)
            if self.data and self.data.link then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, self.data.link)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end, function(r, it)
        r.icon:SetTexture(icon(it.itemID))
        r.name:SetText(it.name .. ((it.count or 1) > 1 and (" x" .. it.count) or ""))
        color(r.name, QUALITY[it.q] or C.text)
        r.iconEdge:Color(QUALITY[it.q] or C.line, 0.9)
        if it.price then
            r.sub:SetText(("%s  %s"):format(cname(it.winner), gold(it.price)))
        else
            r.sub:SetText(("%s  %s"):format(clock(it.t), cname(it.looter)))
        end
        local st = STATUS[it.status] or STATUS.record
        r.tag:SetText(st[1])
        if it.status == "dice" then
            if it.winner then
                r.tag:SetText(it.delivered and "전달" or "당첨")
                r.sub:SetText(("%s%s"):format(cname(it.winner), it.rollN and ("  주사위 " .. it.rollN) or ""))
            elseif it.mat then
                r.tag:SetText("재료")
            end
        elseif it.status == "de" then
            r.tag:SetText(it.deDone and "뽀각 완료" or "뽀각 대기")
            if it.deDone then r.sub:SetText(it.deOut and deResult(it, 12) or ("%s 뽀각 · 재료만 기록"):format(cname(it.deBy))) end
        end
        local live = it.status == "bidding"
        color(r.tag, live and C.ink or st[2])
        r.pillBg:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], live and 1 or 0)
        r.pillEdge:Color(st[2], live and 1 or 0.4)
        r.pill:SetWidth(math.max(40, (r.tag:GetStringWidth() or 30) + 14))
        r:SetSel(UI.sel == it.id)
    end)
    p.list:SetPoint("TOPLEFT", 12, -74)

    p.empty = fs(p, 12, C.dim, "CENTER")
    p.empty:SetPoint("TOPLEFT", 20, -150)
    p.empty:SetWidth(240)
    p.empty:SetWordWrap(true)

    p.rules = button(p, "경매 룰 고지", 256, 28)
    p.rules:SetPoint("BOTTOMLEFT", 12, 42)
    p.rules:SetScript("OnClick", function() ns.AnnounceRules() end)
    p.rules:SetScript("OnEnter", function(self)
        local c = self.base
        self.bg:SetColorTexture(math.min(1, c[1] + 0.07), math.min(1, c[2] + 0.07), math.min(1, c[3] + 0.07), 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("공격대 채팅으로 아래 내용을 알립니다")
        for _, line in ipairs(ns.RuleLines()) do
            GameTooltip:AddLine((line:gsub("^%[경매 룰%] ", "")), 0.85, 0.85, 0.85, true)
        end
        GameTooltip:Show()
    end)
    p.rules:SetScript("OnLeave", function(self)
        local c = self.base
        self.bg:SetColorTexture(c[1], c[2], c[3], 1)
        GameTooltip:Hide()
    end)

    p.add = button(p, "아이템 추가", 126, 26)
    p.add:SetPoint("BOTTOMLEFT", 12, 12)
    p.add:SetScript("OnClick", function()
        ns.Print("채팅 입력창에 /rga add 가 입력됩니다. 뒤에 아이템을 Shift+클릭으로 넣고 Enter를 누르세요.")
        if ChatFrame_OpenChat then ChatFrame_OpenChat("/rga add ") end
    end)
    p.out = button(p, "목록 출력", 126, 26)
    p.out:SetPoint("LEFT", p.add, "RIGHT", 4, 0)
    p.out:SetScript("OnClick", function()
        local s = session()
        if not s then return end
        local lines, chunk, n = {}, {}, 0
        for _, it in ipairs(s.items) do
            if it.auc and (it.status == "wait" or it.status == "unsold") then
                n = n + 1
                chunk[#chunk + 1] = it.link
                if #chunk == 3 then
                    lines[#lines + 1] = table.concat(chunk, " ")
                    chunk = {}
                end
            end
        end
        if #chunk > 0 then lines[#lines + 1] = table.concat(chunk, " ") end
        if n == 0 then ns.Print("경매 대기 중인 아이템이 없습니다.") return end
        table.insert(lines, 1, ("경매 대기 %d건"):format(n))
        ns.SayLines(lines, "raid")
    end)
end

local function refreshLoot()
    local p, s = UI.loot, session()
    local data, auc, all = {}, 0, 0
    if s then
        for i = #s.items, 1, -1 do
            local it = s.items[i]
            if it.status ~= "removed" then
                all = all + 1
                if it.auc then auc = auc + 1 end
                if UI.showAll or it.auc then data[#data + 1] = it end
            end
        end
    end
    p.fAuc:SetKind(not UI.showAll and "on" or nil)
    p.fAll:SetKind(UI.showAll and "on" or nil)
    p.note:SetText(("경매 %d · 전체 %d"):format(auc, all))
    p.list:SetData(data)
    if #data == 0 then
        p.empty:SetText(s and "아직 기록된 아이템이 없습니다.\n\n공격대가 레이드 안에서 아이템을 획득하면 여기에 자동으로 쌓입니다."
            or "기록된 레이드가 없습니다.\n\n레이드 던전에 들어가면 자동으로 기록을 시작합니다.")
        p.empty:Show()
    else
        p.empty:Hide()
    end
end

-- ---------------------------------------------------------------- 가운데: 경매 진행
local function buildAuction(page)
    local p = panel(page, "경매 진행", 300, 336, 500)
    UI.auc = p

    p.icon = p:CreateTexture(nil, "ARTWORK")
    p.icon:SetSize(40, 40)
    p.icon:SetPoint("TOPLEFT", 12, -48)
    p.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    p.name = fs(p, 15)
    p.name:SetPoint("TOPLEFT", 62, -50)
    p.name:SetWidth(262)
    p.sub = fs(p, 11, C.dim)
    p.sub:SetPoint("TOPLEFT", 62, -71)
    p.sub:SetWidth(262)

    p.lStart = fs(p, 11, C.dim)
    p.lStart:SetPoint("TOPLEFT", 12, -106)
    p.lStart:SetText("시작가")
    p.eStart = edit(p, 64, true, function(v)
        local it = selected()
        if it and v and v > 0 then it.start = v end
        ns.Refresh()
    end)
    p.eStart:SetPoint("LEFT", p.lStart, "RIGHT", 8, 0)
    p.lInc = fs(p, 11, C.dim)
    p.lInc:SetPoint("LEFT", p.eStart, "RIGHT", 18, 0)
    p.lInc:SetText("최소 인상")
    p.eInc = edit(p, 64, true, function(v)
        local it = selected()
        if it and v and v > 0 then it.inc = v end
        ns.Refresh()
    end)
    p.eInc:SetPoint("LEFT", p.lInc, "RIGHT", 8, 0)
    p.lGold = fs(p, 11, C.dim)
    p.lGold:SetPoint("LEFT", p.eInc, "RIGHT", 8, 0)
    p.lGold:SetText("골드")
    -- 같은 아이템이 여러 개 대기 중일 때만 보이는 묶음 수량 버튼 (누를 때마다 수량이 바뀐다)
    p.qty = button(p, "", 62, 24)
    p.qty:SetPoint("TOPRIGHT", -12, -100)
    p.qty:SetScript("OnClick", function()
        local s, it = session(), selected()
        if not s or not it then return end
        local qty, max = ns.BundleQty(s, it)
        it.qty = (qty >= max) and 1 or (qty + 1)
        ns.Refresh()
    end)
    p.qty:SetScript("OnEnter", function(self)
        local c = self.base
        self.bg:SetColorTexture(math.min(1, c[1] + 0.07), math.min(1, c[2] + 0.07), math.min(1, c[3] + 0.07), 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("묶음 경매")
        GameTooltip:AddLine("같은 아이템을 한 번에 경매합니다.", 0.85, 0.85, 0.85, true)
        GameTooltip:AddLine("2개면 상위 2명이 2등 가격에, 3개면 상위 3명이 3등 가격에 낙찰받습니다.", 0.85, 0.85, 0.85, true)
        GameTooltip:AddLine("누르면 묶는 수량이 바뀝니다. (최대 3개)", 0.85, 0.85, 0.85, true)
        GameTooltip:Show()
    end)
    p.qty:SetScript("OnLeave", function(self)
        local c = self.base
        self.bg:SetColorTexture(c[1], c[2], c[3], 1)
        GameTooltip:Hide()
    end)

    local box = CreateFrame("Frame", nil, p)
    box:SetSize(312, 70)
    box:SetPoint("TOPLEFT", 12, -140)
    p.priceLabel = fs(box, 11, C.dim)
    p.priceLabel:SetPoint("TOPLEFT", 0, 0)
    p.price = fs(box, 32, C.gold)
    p.price:SetPoint("TOPLEFT", 0, -15)
    p.coin = box:CreateTexture(nil, "ARTWORK")
    p.coin:SetTexture(COIN)
    p.coin:SetSize(18, 18)
    p.coin:SetPoint("LEFT", p.price, "RIGHT", 6, -1)
    p.bidder = fs(box, 13, C.text)
    p.bidder:SetPoint("TOPLEFT", 0, -53)
    p.bidder:SetWidth(230)
    p.count = fs(box, 32, C.text, "RIGHT")
    p.count:SetPoint("TOPRIGHT", 0, -15)
    p.countLabel = fs(box, 11, C.dim, "RIGHT")
    p.countLabel:SetPoint("TOPRIGHT", 0, 0)

    local bar = CreateFrame("Frame", nil, p)
    bar:SetSize(312, 3)
    bar:SetPoint("TOPLEFT", 12, -220)
    tex(bar, "BACKGROUND", C.row):SetAllPoints()
    p.fill = tex(bar, "ARTWORK", C.accent)
    p.fill:SetPoint("TOPLEFT")
    p.fill:SetPoint("BOTTOMLEFT")
    p.fill:SetWidth(1)
    p.bar = bar

    p.bidTitle = fs(p, 11, C.dim)
    p.bidTitle:SetPoint("TOPLEFT", 12, -248)
    p.bids = list(p, 312, 154, 22, function(r)
        r.no = fs(r, 11, C.dim)
        r.no:SetPoint("LEFT", 8, 0)
        r.who = fs(r, 12)
        r.who:SetPoint("LEFT", 40, 0)
        r.amt = fs(r, 12, C.gold, "RIGHT")
        r.amt:SetPoint("RIGHT", -8, 0)
    end, function(r, b)
        r.no:SetText("#" .. b.no)
        r.who:SetText(cname(b.name))
        r.amt:SetText(tostring(b.amount))
        r:SetSel(b.top, false)
        color(r.amt, b.top and C.gold or C.dim)
    end)
    p.bids:SetPoint("TOPLEFT", 12, -266)

    p.gave = fs(p, 11, C.dim)
    p.gave:SetPoint("TOPLEFT", 12, -426)
    p.gave:SetWidth(312)

    p.b1 = button(p, "", 102, 30, "primary")
    p.b1:SetPoint("BOTTOMLEFT", 12, 12)
    p.b2 = button(p, "", 102, 30)
    p.b2:SetPoint("LEFT", p.b1, "RIGHT", 3, 0)
    p.b3 = button(p, "", 102, 30, "danger")
    p.b3:SetPoint("LEFT", p.b2, "RIGHT", 3, 0)
    p.b4 = button(p, "", 75, 30, "danger")
    p.b4:SetPoint("LEFT", p.b3, "RIGHT", 3, 0)
    p.b4:Hide()
    p.b4:SetScript("OnClick", function() if p.act4 then p.act4() end end)
    function p:Widths(four)
        local w = four and 76 or 102
        self.b1:SetWidth(w) self.b2:SetWidth(w) self.b3:SetWidth(w)
        if not four then self.b4:Hide() self.act4 = nil end
    end
    p.b1:SetScript("OnClick", function() if p.act1 then p.act1() end end)
    p.b2:SetScript("OnClick", function() if p.act2 then p.act2() end end)
    p.b3:SetScript("OnClick", function() if p.act3 then p.act3() end end)

    p.hint = fs(p, 12, C.dim, "CENTER")
    p.hint:SetPoint("CENTER", 0, 20)
    p.hint:SetWidth(280)
    p.hint:SetWordWrap(true)
    p.hint:SetText("왼쪽 목록에서 아이템을 선택하세요.")
end

local function setButton(b, text, kind, enabled, act)
    if not text then b:Hide() return nil end
    b:Show()
    b.label:SetText(text)
    b:SetKind(kind)
    b:SetOn(enabled)
    return act
end

local function refreshAuction()
    local p, s, it = UI.auc, session(), selected()
    local widgets = { p.icon, p.name, p.sub, p.lStart, p.eStart, p.lInc, p.eInc, p.lGold, p.bar, p.bidTitle, p.bids, p.gave,
        p.priceLabel, p.bidder, p.price, p.count, p.countLabel }
    if not it then
        for _, w in ipairs(widgets) do w:Hide() end
        p.price:GetParent():Hide()
        p.b1:Hide() p.b2:Hide() p.b3:Hide()
        p.hint:Show()
        p.note:SetText("")
        return
    end
    for _, w in ipairs(widgets) do w:Show() end
    p.price:GetParent():Show()
    p.bidder:SetWidth(230)
    p.hint:Hide()

    local a = (ns.auctionItem == it) and ns.auction or nil
    if s.remote then a = (s.auction and s.auctionIds and s.auctionIds[it.id]) and s.auction or nil end
    local st = STATUS[it.status] or STATUS.record
    p.icon:SetTexture(icon(it.itemID))
    p.name:SetText(it.name)
    color(p.name, QUALITY[it.q] or C.text)
    p.sub:SetText(("%s 획득 · %s%s"):format(it.looter or "?", clock(it.t), it.where and (" · " .. it.where) or ""))
    p.note:SetText(st[1])
    color(p.note, st[2])

    local editable = (it.status == "wait" or it.status == "unsold") and not a
    local bundleQty, bundleMax = 1, 1
    if editable then bundleQty, bundleMax = ns.BundleQty(s, it) end
    if a then bundleQty = a.qty end
    p.qty:SetShown((editable and bundleMax > 1) or (a ~= nil and a.qty > 1))
    p.qty.label:SetText(bundleQty > 1 and ("묶음 x" .. bundleQty) or "1개씩")
    p.qty:SetKind(bundleQty > 1 and "on" or nil)
    p.qty:SetOn(editable)
    if a and a.qty > 1 then p.qty:SetAlpha(1) end
    p.lGold:SetShown(not p.qty:IsShown())
    p.eStart:Set(it.start or ns.cfg.start)
    p.eInc:Set(it.inc or ns.cfg.inc)
    if p.eStart.SetEnabled then
        p.eStart:SetEnabled(editable)
        p.eInc:SetEnabled(editable)
    end
    p.eStart:SetAlpha(editable and 1 or 0.5)
    p.eInc:SetAlpha(editable and 1 or 0.5)

    -- 최고가 / 낙찰가
    local bids, gave = {}, nil
    if a then
        local top = a:Top()
        if a.qty > 1 then
            -- 묶음 경매: 낙찰가(낙찰권 중 최저 입찰가)와 낙찰권에 든 사람들을 보여 준다.
            local w, price = a:Winners()
            local list, inside = {}, {}
            for i, x in ipairs(w) do
                list[i] = cname(x.name)
                inside[x.name .. ":" .. x.amount] = true
            end
            p.priceLabel:SetText(top and ("현재 낙찰가 (x%d 묶음, %d등가)"):format(a.qty, #w) or ("시작가 (x%d 묶음)"):format(a.qty))
            p.price:SetText(tostring(price or a.start))
            p.bidder:SetText(top and table.concat(list, "  ") or "입찰 대기 중")
            for i = #a.bids, 1, -1 do
                local b = a.bids[i]
                bids[#bids + 1] = { no = i, name = b.name, amount = b.amount, top = inside[b.name .. ":" .. b.amount] or false }
            end
        else
            p.priceLabel:SetText(top and "최고 입찰가" or "시작가")
            p.price:SetText(tostring(top and top.amount or a.start))
            p.bidder:SetText(top and cname(top.name) or "입찰 대기 중")
            for i = #a.bids, 1, -1 do
                bids[#bids + 1] = { no = i, name = a.bids[i].name, amount = a.bids[i].amount, top = (i == #a.bids) }
            end
        end
        p.coin:Show()
        gave = a.gaveupOrder
    else
        if it.price then
            p.priceLabel:SetText((it.bundle or 1) > 1 and ("낙찰가 (x%d 묶음)"):format(it.bundle) or "낙찰가")
            p.price:SetText(tostring(it.price))
            p.coin:Show()
            local paid = it.paid or 0
            local info = cname(it.winner)
            if it.status == "sold" then
                info = info .. (paid > 0 and (" · 수금 " .. Ledger.FormatMoney(paid)) or " · 수금 대기")
            end
            p.bidder:SetText(info .. (it.delivered and " · 전달함" or ""))
        else
            p.bidder:SetWidth(312)
            p.priceLabel:SetText(it.status == "dice" and "주사위 분배" or "시작가")
            p.price:SetText(it.status == "dice" and "-" or tostring(it.start or ns.cfg.start))
            p.coin:SetShown(it.status ~= "dice")
            p.priceLabel:SetText(it.status == "dice" and (it.mat and "뽀각 재료 · 주사위 분배" or "주사위 분배") or (it.status == "de" and "뽀각" or "시작가"))
            if it.status == "de" then
                p.price:SetText("-")
                p.coin:Hide()
            end
            p.bidder:SetText(it.status == "dice" and (it.winner and ((it.rollN and ("당첨 " .. cname(it.winner) .. " (주사위 " .. it.rollN .. ")") or cname(it.winner))
                    .. (it.delivered and " · 전달함" or (it.mat and (" · 재료 보유 " .. cname(it.looter)) or " · 전달 대기")))
                or (it.mat and ("재료 보유 " .. cname(it.looter) .. " · 주사위 탭에서 굴리기") or "경매 제외 · 주사위 탭에서 굴리기")) or
                (it.status == "de" and (it.deDone and (it.deOut and ("%s 뽀각 → %s"):format(cname(it.deBy), deResult(it, 16)) or ("%s 뽀각 · 재료만 기록 (뽀각 탭)"):format(cname(it.deBy)))
                    or (it.deGiven and ("담당 " .. cname(it.deGiven) .. "에게 넘김 · 재료 대기")
                        or "뽀각 대기 · 재료가 나오면 주사위 탭으로"))) or
                (it.status == "unsold" and "유찰 - 재경매 가능" or ""))
        end
        for i = #(it.bids or {}), 1, -1 do
            bids[#bids + 1] = { no = i, name = it.bids[i].name, amount = it.bids[i].amount, top = (i == #it.bids) }
        end
        gave = it.gaveup
    end
    p.bidTitle:SetText(("입찰 내역 · %d건"):format(#bids))
    p.bids:SetData(bids)
    local gaveNames = {}
    for i, name in ipairs(gave or {}) do gaveNames[i] = cname(name) end
    p.gave:SetText(#gaveNames > 0 and ("포기  " .. table.concat(gaveNames, "  ")) or "")

    -- 버튼
    local live = isLive(s)
    p:Widths(false)
    if a then
        p.act1 = setButton(p.b1, "입찰 취소", nil, a.phase ~= "pre" and a:Top() ~= nil, function() a:Undo(GetTime()) end)
        p.act2 = setButton(p.b2, "즉시 마감", nil, a.phase ~= "pre", function() a:ForceEnd() end)
        p.act3 = setButton(p.b3, "경매 취소", "danger", true, function() a:Cancel() end)
    elseif it.status == "wait" or it.status == "unsold" then
        p:Widths(true)
        p.act1 = setButton(p.b1, it.status == "unsold" and "재경매" or "경매 시작", "primary", live and not ns.auction, function()
            commitEdits()
            ns.StartAuction(it, it.start or ns.cfg.start, it.inc or ns.cfg.inc)
        end)
        p.act2 = setButton(p.b2, "주사위", nil, true, function() ns.SetDice(it, true) end)
        p.act3 = setButton(p.b3, "뽀각", nil, ns.CanDE(it), function() ns.SetDE(it, true) end)
        p.act4 = setButton(p.b4, "삭제", "danger", ns.CanRemove(it), function() ns.RemoveItem(it) end)
    elseif it.status == "dice" then
        p.act1 = setButton(p.b1, "대기로 되돌리기", nil, not it.delivered and not ns.InRoll(it), function() ns.SetDice(it, false) end)
        p.act2 = setButton(p.b2, "뽀각", nil, ns.CanDE(it), function() ns.SetDE(it, true) end)
        p.act3 = setButton(p.b3, "목록에서 삭제", "danger", ns.CanRemove(it), function() ns.RemoveItem(it) end)
    elseif it.status == "de" then
        p.act1 = setButton(p.b1, "뽀각 취소", nil, not it.deDone, function() ns.SetDE(it, false) end)
        p.act2 = setButton(p.b2)
        p.act3 = setButton(p.b3, "목록에서 삭제", "danger", ns.CanRemove(it), function() ns.RemoveItem(it) end)
    elseif it.status == "record" then
        p.act1 = setButton(p.b1, "경매 대상 추가", nil, true, function()
            it.auc, it.status = true, "wait"
            ns.Log(s, "loot", it.id, "진행자가 경매 대상에 추가")
            ns.Refresh()
        end)
        p.act2 = setButton(p.b2)
        p.act3 = setButton(p.b3, "목록에서 삭제", "danger", ns.CanRemove(it), function() ns.RemoveItem(it) end)
    elseif it.status == "sold" and (it.paid or 0) == 0 and not it.delivered then
        -- 대금을 받기 전의 낙찰은 경매를 다시 열 수 있다. (마감 직전 입찰이 누락된 경우 등)
        p.act1 = setButton(p.b1, "경매 재개", nil, live and ns.CanResume(it), function() ns.ResumeAuction(it) end)
        p.act2 = setButton(p.b2)
        p.act3 = setButton(p.b3)
    else
        p.act1 = setButton(p.b1)
        p.act2 = setButton(p.b2)
        p.act3 = setButton(p.b3)
    end
end

local PHASE_TEXT = { pre = "시작 예고", open = "입찰 대기", wait = "추가 입찰 대기", closing = "마감 카운트", final = "마감 판정 중" }

local function updateBar()
    local p = UI.auc
    if not p or not p.bar:IsVisible() then return end
    local it = selected()
    local a = (it and ns.auctionItem == it) and ns.auction or nil
    local vs = session()
    if vs and vs.remote then a = (it and vs.auction and vs.auctionIds and vs.auctionIds[it.id]) and vs.auction or nil end
    if not a then
        p.fill:Hide()
        p.count:SetText("")
        p.countLabel:SetText("")
        return
    end
    local total = (a.phase == "pre" and a.pre) or (a.phase == "open" and a.nobid) or (a.phase == "wait" and a.wait) or a.count
    if a.phase == "final" then
        p.fill:Hide()
        p.count:SetText("0")
        color(p.count, C.red)
        p.countLabel:SetText(PHASE_TEXT.final)
        return
    end
    local remain = a.phaseEnd and math.max(0, a.phaseEnd - GetTime()) or 0
    local ratio = (total and total > 0) and math.min(1, remain / total) or 0
    local c = (a.phase == "closing") and C.red or (a.phase == "pre" and C.orange or C.accent)
    p.fill:SetColorTexture(c[1], c[2], c[3], 1)
    p.fill:SetWidth(math.max(1, 312 * ratio))
    p.fill:Show()
    p.count:SetText(tostring(math.ceil(remain)))
    color(p.count, c)
    p.countLabel:SetText(PHASE_TEXT[a.phase] or "")
end

-- ---------------------------------------------------------------- 오른쪽: 거래 · 정산
local function divisorOf(s)
    if s.payout then return s.payout.divisor end
    if s.divisor then return s.divisor end
    return math.max(1, #ns.Roster())
end

local function payoutHasPayments(s)
    local p = s.payout
    if not p then return false end
    for _, x in pairs(p.parties) do if x.paid > 0 then return true end end
    for _, x in pairs(p.people) do if x.paid > 0 then return true end end
    return false
end

local function settlementLines(s)
    local total, pending = Ledger.Total(s), Ledger.Pending(s)
    local div = divisorOf(s)
    local share = s.payout and s.payout.share or Ledger.Share(total, div)
    local lines, n = {}, 0
    for _, it in ipairs(s.items) do
        if it.price then
            n = n + 1
            lines[#lines + 1] = ("%s - %s %s%s"):format(it.link, it.winner or "?", gold(it.price),
                it.status == "done" and "" or (it.status == "anomaly" and " (이상거래)" or " (미수금)"))
        end
    end
    table.insert(lines, 1, ("[정산] 낙찰 %d건 / 총 정산 %s / 분배 %d명 / 1인당 %s"):format(n, Ledger.FormatMoney(total), div, Ledger.FormatMoney(share)))
    if pending > 0 then lines[#lines + 1] = ("미수금 %s - 수금이 끝나면 정산 금액에 반영됩니다."):format(Ledger.FormatMoney(pending)) end
    local open = Ledger.OpenAnomalies(s)
    if open > 0 then lines[#lines + 1] = ("주의: 해소되지 않은 이상거래 %d건"):format(open) end
    local p = s.payout
    if p and p.mode == "party" then
        local groups = {}
        for g in pairs(p.parties) do groups[#groups + 1] = g end
        table.sort(groups)
        for _, g in ipairs(groups) do
            local party = p.parties[g]
            if party.expected > 0 then
                lines[#lines + 1] = ("%d파티 %s: %s"):format(g, party.first or "?", Ledger.FormatMoney(party.expected))
            end
        end
    end
    return lines
end

local function buildSettle(page)
    local p = panel(page, "거래 · 정산", 644, 304, 500)
    UI.settle = p

    p.warn = CreateFrame("Frame", nil, p)
    p.warn:SetSize(280, 36)
    p.warn:SetPoint("TOPLEFT", 12, -44)
    tex(p.warn, "BACKGROUND", C.redBg):SetAllPoints()
    border(p.warn, C.redLine)
    p.warnText = fs(p.warn, 11, { 0.94, 0.66, 0.64 })
    p.warnText:SetPoint("TOPLEFT", 8, -5)
    p.warnText:SetPoint("BOTTOMRIGHT", -8, 5)
    p.warnText:SetWordWrap(true)
    p.warnText:SetJustifyV("MIDDLE")

    p.body = CreateFrame("Frame", nil, p)
    p.body:SetSize(280, 410)

    local labels = { "낙찰 합계", "정산 금액", "미수금", "이상거래" }
    p.stat = {}
    for i, text in ipairs(labels) do
        local col, rowN = (i - 1) % 2, math.floor((i - 1) / 2)
        local l = fs(p.body, 11, C.dim)
        l:SetPoint("TOPLEFT", col * 146, -96 - rowN * 20)
        l:SetText(text)
        local v = fs(p.body, 12, C.text, "RIGHT")
        v:SetPoint("TOPRIGHT", p.body, "TOPLEFT", col * 146 + 134, -95 - rowN * 20)
        p.stat[i] = v
    end
    local line = tex(p.body, "ARTWORK", C.line)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 0, -84)
    line:SetPoint("TOPRIGHT", 0, -84)

    local l = fs(p.body, 11, C.dim)
    l:SetPoint("TOPLEFT", 0, -58)
    l:SetText("분배 인원")
    p.eDiv = edit(p.body, 52, true, function(v)
        local s = session()
        if not s or not v or v < 1 then ns.Refresh() return end
        if s.payout then
            Ledger.SetPayoutDivisor(s, v, time())
        elseif v ~= divisorOf(s) then
            ns.Log(s, "payout", nil, ("분배 인원 설정: %d명"):format(v))
            s.divisor = v
        end
        ns.Refresh()
    end)
    p.eDiv:SetPoint("LEFT", l, "RIGHT", 10, 0)
    p.divNote = fs(p.body, 11, C.dim)
    p.divNote:SetPoint("LEFT", p.eDiv, "RIGHT", 8, 0)

    local l2 = fs(p.body, 11, C.dim)
    l2:SetPoint("TOPLEFT", 0, 0)
    l2:SetText("1인당 분배")
    p.share = fs(p.body, 24, C.gold)
    p.share:SetPoint("TOPLEFT", 0, -16)

    p.mParty = button(p.body, "파티 경유", 138, 24)
    p.mParty:SetPoint("TOPLEFT", 0, -146)
    p.mEach = button(p.body, "개별 지급", 138, 24)
    p.mEach:SetPoint("LEFT", p.mParty, "RIGHT", 4, 0)
    local function setMode(mode)
        local s = session()
        if s and s.payout then
            if payoutHasPayments(s) then ns.Print("이미 지급을 시작해 방식을 바꿀 수 없습니다.") return end
            Ledger.SetPayoutMode(s, mode, time())
        end
        ns.cfg.payMode = mode
        ns.Refresh()
    end
    p.mParty:SetScript("OnClick", function() setMode("party") end)
    p.mEach:SetScript("OnClick", function() setMode("each") end)

    p.start = button(p.body, "분배 시작", 138, 28, "primary")
    p.start:SetPoint("TOPLEFT", 0, -176)
    p.start:SetScript("OnClick", function()
        commitEdits()
        local s = session()
        if not s or not isLive(s) then return end
        if Ledger.Total(s) <= 0 then ns.Print("수금이 끝난 낙찰이 없어 분배할 금액이 없습니다.") return end
        Ledger.StartPayout(s, ns.Roster(), ns.Me(), ns.cfg.payMode, s.divisor, time(), s.payout ~= nil)
        UI.tab2 = "pay"
        ns.Refresh()
    end)
    p.print = button(p.body, "정산 출력", 138, 28)
    p.print:SetPoint("LEFT", p.start, "RIGHT", 4, 0)
    p.print:SetScript("OnClick", function()
        local s = session()
        if s then ns.SayLines(settlementLines(s), "raid") end
    end)

    p.tDeal = button(p.body, "거래 내역", 138, 22)
    p.tDeal:SetPoint("TOPLEFT", 0, -216)
    p.tPay = button(p.body, "분배 현황", 138, 22)
    p.tDeal.nav, p.tPay.nav = true, true
    p.tPay:SetPoint("LEFT", p.tDeal, "RIGHT", 4, 0)
    p.tDeal:SetScript("OnClick", function() UI.tab2 = "deal" ns.Refresh() end)
    p.tPay:SetScript("OnClick", function() UI.tab2 = "pay" ns.Refresh() end)

    p.list = list(p.body, 280, 144, 36, function(r)
        r.a = fs(r, 12)
        r.a:SetPoint("TOPLEFT", 8, -5)
        r.a:SetWidth(170)
        r.b = fs(r, 10, C.dim)
        r.b:SetPoint("BOTTOMLEFT", 8, 5)
        r.b:SetWidth(180)
        r.c = fs(r, 11, C.dim, "RIGHT")
        r.c:SetPoint("RIGHT", -8, 0)
        r:SetScript("OnClick", function(self)
            if self.data and self.data.itemId then
                UI.sel = self.data.itemId
                ns.Refresh()
            end
        end)
    end, function(r, d)
        r.a:SetText(d.a)
        color(r.a, d.ac or C.text)
        r.b:SetText(d.b or "")
        r.c:SetText(d.c or "")
        color(r.c, d.cc or C.dim)
    end)
    p.list:SetPoint("TOPLEFT", 0, -244)

    p.empty = fs(p.body, 11, C.dim, "CENTER")
    p.empty:SetPoint("TOPLEFT", 10, -280)
    p.empty:SetWidth(260)
    p.empty:SetWordWrap(true)
end

local function refreshSettle()
    local p, s = UI.settle, session()
    local warn
    if ns.tradeWarning then
        warn = ns.tradeWarning
    elseif s and Ledger.OpenAnomalies(s) > 0 then
        for i = #s.anomalies, 1, -1 do
            if not s.anomalies[i].resolved then
                warn = ("이상거래 %d건 미해소 · %s"):format(Ledger.OpenAnomalies(s), s.anomalies[i].text)
                break
            end
        end
    end
    p.warn:SetShown(warn ~= nil)
    p.warnText:SetText(warn or "")
    p.body:ClearAllPoints()
    p.body:SetPoint("TOPLEFT", 12, warn and -86 or -48)

    if not s then
        for i = 1, 4 do p.stat[i]:SetText("-") end
        p.share:SetText("-")
        p.list:SetData({})
        p.empty:SetText("")
        p.note:SetText("")
        return
    end
    local sold, total, pending, open = Ledger.SoldTotal(s), Ledger.Total(s), Ledger.Pending(s), Ledger.OpenAnomalies(s)
    p.stat[1]:SetText(Ledger.FormatMoney(sold))
    p.stat[2]:SetText(Ledger.FormatMoney(total))
    color(p.stat[2], C.green)
    p.stat[3]:SetText(Ledger.FormatMoney(pending))
    color(p.stat[3], pending > 0 and C.gold or C.dim)
    p.stat[4]:SetText(("%d건"):format(open))
    color(p.stat[4], open > 0 and C.red or C.dim)

    local pay = s.payout
    local div = divisorOf(s)
    p.eDiv:Set(div)
    p.divNote:SetText(("명 (현재 공대원 %d명)"):format(#ns.Roster()))
    p.share:SetText(Ledger.FormatMoney(pay and pay.share or Ledger.Share(total, div)))

    local mode = pay and pay.mode or ns.cfg.payMode
    p.mParty:SetKind(mode == "party" and "on" or nil)
    p.mEach:SetKind(mode == "each" and "on" or nil)

    local done = pay and Ledger.PayoutDone(s)
    local started = pay and payoutHasPayments(s)
    p.start.label:SetText(done and "분배 완료" or (started and "분배 진행 중" or (pay and "분배 다시 계산" or "분배 시작")))
    p.start:SetOn(isLive(s) and not started and not done)
    p.note:SetText(pay and (done and "분배 완료" or "분배 중") or "")
    color(p.note, done and C.green or C.accent)

    local tab = UI.tab2 or "deal"
    p.tDeal:SetKind(tab == "deal" and "on" or nil)
    p.tPay:SetKind(tab == "pay" and "on" or nil)
    local data = {}
    if tab == "deal" then
        for i = #s.items, 1, -1 do
            local it = s.items[i]
            if it.price then
                local st = STATUS[it.status] or STATUS.sold
                local right = st[1]
                if it.status == "sold" then
                    local remain = it.price * 10000 - (it.paid or 0)
                    right = (it.paid or 0) > 0 and ("미수 " .. Ledger.FormatMoney(remain)) or "수금 대기"
                end
                data[#data + 1] = { itemId = it.id, a = it.name, ac = QUALITY[it.q],
                    b = ("%s  %s  %s"):format(cname(it.winner), gold(it.price), it.delivered and "전달함" or "미전달"),
                    c = right, cc = st[2] }
            end
        end
        p.empty:SetText(#data == 0 and "낙찰된 아이템이 없습니다." or "")
    else
        if pay and pay.mode == "party" then
            local groups = {}
            for g in pairs(pay.parties) do groups[#groups + 1] = g end
            table.sort(groups)
            for _, g in ipairs(groups) do
                local x = pay.parties[g]
                data[#data + 1] = { a = ("%d파티  %s"):format(g, cname(x.to or x.first)),
                    b = ("%d명  %s"):format(#x.members, Ledger.FormatMoney(x.expected)),
                    c = x.done and (x.expected == 0 and "지급 없음" or "지급 완료") or (x.paid > 0 and ("지급 " .. Ledger.FormatMoney(x.paid)) or "대기"),
                    cc = x.done and C.green or (x.paid > 0 and C.gold or C.dim) }
            end
        elseif pay then
            for _, name in ipairs(pay.order) do
                local x = pay.people[name]
                if x then
                    data[#data + 1] = { a = cname(name), b = Ledger.FormatMoney(x.expected),
                        c = x.done and "지급 완료" or (x.paid > 0 and ("지급 " .. Ledger.FormatMoney(x.paid)) or "대기"),
                        cc = x.done and C.green or (x.paid > 0 and C.gold or C.dim) }
                end
            end
        end
        p.empty:SetText(not pay and "분배 시작을 누르면 그 시점의 공격대 구성으로 지급 목록이 만들어집니다." or "")
    end
    p.list:SetData(data)
end

-- ---------------------------------------------------------------- 주사위
local function itemRow(r, w)
    r.iconBox = CreateFrame("Frame", nil, r)
    r.iconBox:SetSize(24, 24)
    r.iconBox:SetPoint("LEFT", 8, 0)
    r.icon = r.iconBox:CreateTexture(nil, "ARTWORK")
    r.icon:SetPoint("TOPLEFT", 1, -1)
    r.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.iconEdge = border(r.iconBox, C.line)
    r.name = fs(r, 12)
    r.name:SetPoint("LEFT", 40, 0)
    r.name:SetWidth(w)
    r.name:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
        if self.data and self.data.link then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            pcall(GameTooltip.SetHyperlink, GameTooltip, self.data.link)
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function fillItemRow(r, it, showCount)
    r.icon:SetTexture(icon(it.itemID))
    r.name:SetText((it.mat and "|cfff2994a[재료]|r " or "") .. it.name .. ((showCount ~= false and (it.count or 1) > 1) and (" x" .. it.count) or ""))
    color(r.name, QUALITY[it.q] or C.text)
    r.iconEdge:Color(QUALITY[it.q] or C.line, 0.9)
end

local function buildPile(page, mode, y)
    local label = ns.Roll.MODE_NAME[mode]
    local p = panel(page, label .. (mode == "high" and " · 가장 높은 사람" or " · 가장 낮은 사람"), 320, 312, 246)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", 320, y)
    p.list = list(p, 288, 180, 30, function(r)
        itemRow(r, 190)
        r.out = button(r, "빼기", 44, 20)
        r.out:SetPoint("RIGHT", -6, 0)
        r.out:SetScript("OnClick", function() if r.data then ns.SetRollMode(r.data, nil) end end)
    end, function(r, it)
        fillItemRow(r, it)
        r.out:SetOn(not ns.InRoll(it))
    end)
    p.list:SetPoint("TOPLEFT", 12, -44)
    p.empty = fs(p, 11, C.dim, "CENTER")
    p.empty:SetPoint("TOPLEFT", 20, -96)
    p.empty:SetWidth(272)
    p.empty:SetWordWrap(true)
    p.empty:SetText(("왼쪽 목록에서 [%s]를 눌러 아이템을 넣으세요.\n여러 개를 넣으면 %s 사람이 모두 가져갑니다."):format(label, mode == "high" and "가장 높은" or "가장 낮은"))
    return p
end

local function buildDice(page)
    local p = panel(page, "주사위 대상", 12, 300, 500)
    UI.dicePool = p
    p.add = button(p, "아이템 추가", 136, 26)
    p.add:SetPoint("BOTTOMLEFT", 12, 12)
    p.say = button(p, "하이 · 로우 고지", 136, 26)
    p.say:SetPoint("LEFT", p.add, "RIGHT", 4, 0)
    p.say:SetScript("OnClick", function() ns.AnnounceDice() end)
    p.add:SetScript("OnClick", function()
        ns.Print("채팅 입력창에 /rga dice 가 입력됩니다. 뒤에 아이템을 Shift+클릭으로 넣고 Enter를 누르세요. 링크 뒤에 숫자를 쓰면 개수입니다. 예: [룬무늬 옷감] 20")
        if ChatFrame_OpenChat then ChatFrame_OpenChat("/rga dice ") end
    end)
    p.list = list(p, 276, 390, 30, function(r)
        itemRow(r, 96)
        r.low = button(r, "로우", 42, 20)
        r.low:SetPoint("RIGHT", -6, 0)
        r.high = button(r, "하이", 42, 20)
        r.high:SetPoint("RIGHT", r.low, "LEFT", -3, 0)
        r.cnt = edit(r, 34, true, function(v)
            if r.editItem and v and v >= 1 then ns.SetCount(r.editItem, v) else ns.Refresh() end
        end)
        r.cnt:SetSize(34, 20)
        r.cnt:SetMaxLetters(4)
        r.cnt:SetPoint("RIGHT", r.high, "LEFT", -4, 0)
        r.cnt:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("개수")
            GameTooltip:AddLine("옷감, 정수처럼 여러 개를 한꺼번에 나눌 때 개수를 적습니다.", 0.85, 0.85, 0.85, true)
            GameTooltip:Show()
        end)
        r.cnt:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.high:SetScript("OnClick", function() if r.data then ns.SetRollMode(r.data, "high") end end)
        r.low:SetScript("OnClick", function() if r.data then ns.SetRollMode(r.data, "low") end end)
    end, function(r, it)
        fillItemRow(r, it, false)
        if not r.cnt:HasFocus() then r.editItem = it end
        r.cnt:Set(it.count or 1)
    end)
    p.list:SetPoint("TOPLEFT", 12, -44)
    p.empty = fs(p, 12, C.dim, "CENTER")
    p.empty:SetPoint("TOPLEFT", 20, -150)
    p.empty:SetWidth(260)
    p.empty:SetWordWrap(true)
    p.empty:SetText("주사위로 나눌 아이템이 없습니다.\n\n유찰된 아이템과 경매 탭에서 [주사위]로 넘긴 아이템, [뽀각] 처리 후 부숴서 나온 재료가 여기에 나옵니다.\n\n빠진 아이템은 아래 [아이템 추가]로 넣으세요.")

    UI.pileHigh = buildPile(page, "high", -48)
    UI.pileLow = buildPile(page, "low", -302)

    local q = panel(page, "진행 · 결과", 640, 308, 500)
    UI.diceBoard = q
    q.go = button(q, "", 188, 30, "primary")
    q.go:SetPoint("TOPLEFT", 12, -46)
    q.stop = button(q, "취소", 93, 30, "danger")
    q.stop:SetPoint("LEFT", q.go, "RIGHT", 3, 0)
    q.go:SetScript("OnClick", function()
        if ns.roll then ns.roll:ForceEnd() else commitEdits() ns.StartRoll() end
    end)
    q.stop:SetScript("OnClick", function() if ns.roll then ns.roll:Cancel() end end)
    q.state = fs(q, 12, C.text)
    q.state:SetPoint("TOPLEFT", 14, -86)
    q.state:SetWidth(280)
    q.state:SetWordWrap(true)
    q.board = list(q, 284, 176, 22, function(r)
        r.no = fs(r, 11, C.dim)
        r.no:SetPoint("LEFT", 8, 0)
        r.who = fs(r, 12)
        r.who:SetPoint("LEFT", 36, 0)
        r.mark = fs(r, 11, C.dim, "RIGHT")
        r.mark:SetPoint("RIGHT", -52, 0)
        r.n = fs(r, 12, C.text, "RIGHT")
        r.n:SetPoint("RIGHT", -8, 0)
    end, function(r, b, i)
        r.no:SetText(tostring(i))
        r.who:SetText(cname(b.name))
        r.n:SetText(tostring(b.n))
        r.mark:SetText(b.tied and "동수 탈락" or (b.win and (b.win .. " 당첨") or ""))
        color(r.mark, b.tied and C.red or C.gold)
        color(r.n, b.tied and C.dim or (b.win and C.gold or C.text))
        r:SetSel(b.win and true or false, false)
    end)
    q.board:SetPoint("TOPLEFT", 12, -122)
    q.doneTitle = fs(q, 11, C.dim)
    q.doneTitle:SetPoint("TOPLEFT", 14, -300)
    q.done = list(q, 284, 168, 28, function(r)
        itemRow(r, 110)
        r.who = fs(r, 11, C.text, "RIGHT")
        r.who:SetPoint("RIGHT", -52, 0)
        r.undo = button(r, "취소", 40, 20)
        r.undo:SetPoint("RIGHT", -6, 0)
        r.undo:SetScript("OnClick", function() if r.data then ns.ClearRoll(r.data) end end)
    end, function(r, it)
        fillItemRow(r, it)
        r.who:SetText(("%s%s"):format(cname(it.winner), it.rollN and (" " .. it.rollN) or ""))
        r.undo:SetShown(not it.delivered)
    end)
    q.done:SetPoint("TOPLEFT", 12, -318)
end

local function refreshDice()
    local s = session()
    local live = isLive(s)
    local pool, hi, lo, done = {}, {}, {}, {}
    if s then
        for _, it in ipairs(ns.DicePool(s)) do
            if it.rollMode == "high" then hi[#hi + 1] = it
            elseif it.rollMode == "low" then lo[#lo + 1] = it
            else pool[#pool + 1] = it end
        end
        for i = #s.items, 1, -1 do
            local it = s.items[i]
            if it.status == "dice" and it.winner then done[#done + 1] = it end
        end
    end
    UI.dicePool.list:SetData(pool)
    UI.dicePool.empty:SetShown(#pool == 0)
    local waitDE = s and #ns.PendingDE(s) or 0
    UI.dicePool.note:SetText(waitDE > 0 and ("%d건 · 뽀각 대기 %d"):format(#pool, waitDE) or ("%d건"):format(#pool))
    local r = ns.roll
    local lastRoll = ns.lastRoll
    if s and s.remote then r, lastRoll = s.roll, s.lastRoll end
    for mode, p in pairs({ high = UI.pileHigh, low = UI.pileLow }) do
        local data = (mode == "high") and hi or lo
        p.list:SetData(data)
        p.empty:SetShown(#data == 0)
        p.note:SetText(("%d개"):format(#data))
    end
    local q = UI.diceBoard
    q.go.label:SetText(r and "즉시 마감" or ((#hi > 0 and #lo > 0) and "하이 · 로우 함께 굴리기" or (#lo > 0 and "로우 굴리기 시작" or "하이 굴리기 시작")))
    q.go:SetKind(r and nil or "primary")
    q.go:SetOn(r ~= nil or (live and not ns.auction and (#hi + #lo) > 0))
    q.stop:SetShown(r ~= nil)
    local board = {}
    if r then
        board = r:Board()
    elseif lastRoll and s and lastRoll.session == s.id then
        board = lastRoll.board
        local lr, parts = lastRoll, {}
        for _, mode in ipairs({ "high", "low" }) do
            if lr.winners[mode] then parts[#parts + 1] = ns.Roll.MODE_NAME[mode] .. " " .. cname(lr.winners[mode]) end
        end
        q.state:SetText(lr.result == "won" and ("결과 · " .. table.concat(parts, " / "))
            or (lr.result == "none" and "결과 · 당첨자 없음 (다시 굴리세요)" or "주사위가 취소되었습니다."))
    else
        q.state:SetText(live and "하이 · 로우 칸에 아이템을 넣고 굴리기를 시작하세요.\n한 번 굴려 가장 높은 사람이 하이, 가장 낮은 사람이 로우를 가져갑니다."
            or (s and s.remote and "진행자가 주사위를 시작하면 여기에 순위가 나옵니다. (보기 전용)" or "지난 레이드입니다. (보기 전용)"))
    end
    q.board:SetData(board)
    q.note:SetText(r and ("참여 %d명"):format(#board) or "")
    q.doneTitle:SetText(("당첨 내역 · %d건"):format(#done))
    q.done:SetData(done)
end

local function updateRollClock()
    local r = ns.roll
    local vs = session()
    if vs and vs.remote then r = vs.roll end
    if not r or not UI.diceBoard or (UI.page or "auction") ~= "dice" then return end
    UI.diceBoard.state:SetText(("진행 중 · 남은 시간 %d초\n공대원이 /주사위 100 을 굴리면 아래에 쌓입니다."):format(
        math.ceil(r:Remaining(GetTime()))))
end

-- ---------------------------------------------------------------- 뽀각
local function buildDE(page)
    local p = panel(page, "뽀각한 아이템", 12, 540, 500)
    UI.deList = p
    p.list = list(p, 516, 384, 32, function(r)
        itemRow(r, 170)
        r.who = fs(r, 11, C.dim)
        r.who:SetPoint("LEFT", 218, 0)
        r.who:SetWidth(96)
        r.who:SetWordWrap(false)
        r.out = fs(r, 12, C.text)
        r.out:SetPoint("LEFT", 318, 0)
        r.out:SetWidth(150)
        r.out:SetWordWrap(false)
        r.fin = button(r, "완료", 40, 20)
        r.fin:SetPoint("RIGHT", -6, 0)
        r.fin:SetScript("OnClick", function() if r.data then ns.MarkDEDone(r.data) end end)
    end, function(r, it)
        fillItemRow(r, it)
        r.who:SetText(it.deDone and cname(it.deBy) or (it.deGiven and (cname(it.deGiven) .. "에게 넘김") or "뽀각 대기"))
        if it.deDone then
            r.out:SetText(it.deOut and deResult(it, 14) or "재료만 기록")
            color(r.out, it.deOut and C.text or C.dim)
        else
            r.out:SetText("")
        end
        r.fin:SetShown(not it.deDone)
    end)
    p.list:SetPoint("TOPLEFT", 12, -44)
    p.empty = fs(p, 12, C.dim, "CENTER")
    p.empty:SetPoint("TOPLEFT", 40, -150)
    p.empty:SetWidth(460)
    p.empty:SetWordWrap(true)
    p.empty:SetText("뽀각한 아이템이 없습니다.\n\n경매 탭에서 유찰 아이템을 고르고 [뽀각]을 누르면 여기에 올라옵니다.")
    p.hint = fs(p, 11, C.dim)
    p.hint:SetPoint("BOTTOMLEFT", 14, 14)
    p.hint:SetWidth(512)
    p.hint:SetWordWrap(true)
    p.hint:SetText("공대장이 직접 부수면 아이템마다 무엇이 나왔는지까지 자동으로 기록됩니다.\n마법부여가 없어 공대원이 부숴서 건네주는 경우에는 재료(종류와 개수)만 기록됩니다.")

    local q = panel(page, "총 산출물", 560, 388, 500)
    UI.deTotal = q
    q.list = list(q, 364, 384, 32, function(r)
        itemRow(r, 118)
        r:SetScript("OnEnter", function(self)
            if self.data and self.data.link then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                pcall(GameTooltip.SetHyperlink, GameTooltip, self.data.link)
                GameTooltip:Show()
            end
        end)
        r.del = button(r, "삭제", 38, 20, "danger")
        r.del:SetPoint("RIGHT", -6, 0)
        r.del:SetScript("OnClick", function() if r.data then ns.SetMatTotal(r.data.itemID, r.data.count - r.data.open) end end)
        r.state = fs(r, 11, C.dim, "RIGHT")
        r.state:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
        r.state:SetWidth(92)
        r.state:SetWordWrap(false)
        r.cnt = edit(r, 40, true, function(v)
            if r.editItem and v then ns.SetMatTotal(r.editItem, v) else ns.Refresh() end
        end)
        r.cnt:SetSize(40, 20)
        r.cnt:SetMaxLetters(4)
        r.cnt:SetPoint("RIGHT", r.state, "LEFT", -6, 0)
    end, function(r, t)
        r.icon:SetTexture(icon(t.itemID))
        r.name:SetText(t.name)
        color(r.name, QUALITY[t.q] or C.text)
        r.iconEdge:Color(QUALITY[t.q] or C.line, 0.9)
        if not r.cnt:HasFocus() then r.editItem = t.itemID end
        r.cnt:Set(t.count)
        r.del:SetOn(t.open > 0)
        local parts = {}
        if t.open > 0 then parts[#parts + 1] = "미분배 " .. t.open end
        if t.won > 0 then parts[#parts + 1] = "당첨 " .. t.won end
        if t.given > 0 then parts[#parts + 1] = "전달 " .. t.given end
        r.state:SetText(table.concat(parts, " · "))
    end)
    q.list:SetPoint("TOPLEFT", 12, -44)
    q.empty = fs(q, 12, C.dim, "CENTER")
    q.empty:SetPoint("TOPLEFT", 30, -150)
    q.empty:SetWidth(330)
    q.empty:SetWordWrap(true)
    q.empty:SetText("기록된 재료가 없습니다.\n\n부숴서 나온 재료는 주사위 탭에서 나눕니다.")
    q.add = button(q, "산출물 추가", 180, 28)
    q.add:SetPoint("BOTTOMLEFT", 12, 12)
    q.add:SetScript("OnClick", function()
        ns.Print("채팅 입력창에 /rga mat 가 입력됩니다. 뒤에 재료를 Shift+클릭으로 넣고 Enter를 누르세요. 링크 뒤에 숫자를 쓰면 개수입니다. 예: [눈부신 큰 결정] 2")
        if ChatFrame_OpenChat then ChatFrame_OpenChat("/rga mat ") end
    end)
    q.say = button(q, "산출물 고지", 180, 28)
    q.say:SetPoint("LEFT", q.add, "RIGHT", 4, 0)
    q.say:SetScript("OnClick", function() ns.AnnounceDE() end)
end

local function refreshDE()
    local s = session()
    local items, wait = {}, 0
    if s then
        for i = #s.items, 1, -1 do
            local it = s.items[i]
            if it.status == "de" then
                items[#items + 1] = it
                if not it.deDone then wait = wait + 1 end
            end
        end
    end
    local totals = ns.DETotals(s)
    local sum = 0
    for _, t in ipairs(totals) do sum = sum + t.count end
    UI.deList.list:SetData(items)
    UI.deList.empty:SetShown(#items == 0)
    UI.deList.note:SetText(("%d건 · 대기 %d"):format(#items, wait))
    UI.deTotal.list:SetData(totals)
    UI.deTotal.empty:SetShown(#totals == 0)
    UI.deTotal.note:SetText(("%d종 · %d개"):format(#totals, sum))
    UI.deTotal.say:SetOn(isLive(s) and #totals > 0)
end

-- ---------------------------------------------------------------- 로그
local LOG_FILTERS = {
    { "summary", "정산 요약" }, { "all", "전체" }, { "item", "선택 아이템" }, { "loot", "전리품" }, { "trade", "거래 · 분배" },
    { "anomaly", "이상거래" },
}
local LOG_KINDS = {
    loot = { loot = true, boss = true, dice = true, remove = true, roll = true },
    trade = { trade = true, pay = true, done = true, deliver = true, refund = true, resolve = true, payout = true, anomaly = true },
    anomaly = { anomaly = true, resolve = true, refund = true },
}


local function logText(s, filter, sel)
    local rows = {}
    local kinds = LOG_KINDS[filter]
    for n, e in ipairs(s.log) do
        local ok = (filter == "all") or (filter == "item" and e.i == sel) or (kinds and kinds[e.k])
        if ok then rows[#rows + 1] = { t = e.t, n = e.n or n, s = e.s } end
    end
    if filter == "all" or filter == "item" then
        for n, e in ipairs(s.chat) do
            if filter == "all" or e.i == sel then
                rows[#rows + 1] = { t = e.t, n = e.q or (n + 0.5), s = ("<%s> %s"):format(e.n, e.s) }
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return a.n < b.n
    end)
    local out, from = {}, math.max(1, #rows - 1999)
    if from > 1 then out[1] = ("(앞부분 %d줄 생략 - 필터를 좁히면 볼 수 있습니다)"):format(from - 1) end
    for i = from, #rows do
        out[#out + 1] = ("[%s] %s"):format(date("%H:%M:%S", rows[i].t), plain(rows[i].s))
    end
    if #out == 0 then return "해당하는 기록이 없습니다." end
    return table.concat(out, "\n")
end

-- 디스코드 등에 붙여 넣기 좋은 정산 요약
local function summaryText(s)
    local total, sold, pending = Ledger.Total(s), Ledger.SoldTotal(s), Ledger.Pending(s)
    local pay = s.payout
    local div = pay and pay.divisor or s.divisor or math.max(1, #ns.Roster())
    local share = pay and pay.share or Ledger.Share(total, div)
    local mode = (pay and pay.mode or ns.cfg.payMode) == "party" and "파티 경유" or "개별 지급"
    local out, deals, dice, des = {}, {}, {}, {}
    for _, it in ipairs(s.items) do
        if it.price then
            local st = (it.status == "done" and "완료") or (it.status == "anomaly" and "이상거래") or
                ((it.paid or 0) > 0 and ("미수 " .. Ledger.FormatMoney(it.price * 10000 - it.paid)) or "수금 대기")
            deals[#deals + 1] = ("- %s: %s %d골 (%s)"):format(it.name, it.winner or "?", it.price, st)
        elseif it.status == "de" then
            des[#des + 1] = ("- %s: %s"):format(it.name, it.deDone and (it.deOut and ("%s 뽀각 -> %s"):format(it.deBy or "?", plain(it.deOut)) or ("%s 뽀각 (재료만 기록)"):format(it.deBy or "?")) or "뽀각 대기")
        elseif it.status == "dice" then
            dice[#dice + 1] = ("- %s%s%s%s"):format(it.name .. ((it.count or 1) > 1 and (" x" .. it.count) or ""), it.mat and " (뽀각 재료)" or "", it.winner and (": " .. it.winner) or ": 미정",
                it.rollN and (" (주사위 " .. it.rollN .. ", " .. (ns.Roll.MODE_NAME[it.rollMode] or "") .. ")") or "")
        end
    end
    out[#out + 1] = ("[공대 경매 정산] %s · %s"):format(s.name or "레이드", date("%Y-%m-%d", s.started))
    out[#out + 1] = ("낙찰 %d건 · 낙찰 합계 %s · 정산 금액 %s · 미수금 %s"):format(#deals, Ledger.FormatMoney(sold),
        Ledger.FormatMoney(total), Ledger.FormatMoney(pending))
    out[#out + 1] = ("분배 %d명 · 1인당 %s (%s)"):format(div, Ledger.FormatMoney(share), mode)
    out[#out + 1] = ""
    out[#out + 1] = "낙찰 내역"
    if #deals == 0 then deals[1] = "- 없음" end
    for _, line in ipairs(deals) do out[#out + 1] = line end
    if #dice > 0 then
        out[#out + 1] = ""
        out[#out + 1] = "주사위 분배"
        for _, line in ipairs(dice) do out[#out + 1] = line end
    end
    if #des > 0 then
        out[#out + 1] = ""
        out[#out + 1] = "뽀각"
        for _, line in ipairs(des) do out[#out + 1] = line end
    end
    local totals = ns.DETotals(s)
    if #totals > 0 then
        out[#out + 1] = ""
        out[#out + 1] = "뽀각 산출물 합계"
        for _, t in ipairs(totals) do out[#out + 1] = ("- %s x%d"):format(t.name, t.count) end
    end
    if pay then
        out[#out + 1] = ""
        out[#out + 1] = "분배 현황"
        if pay.mode == "party" then
            local groups = {}
            for g in pairs(pay.parties) do groups[#groups + 1] = g end
            table.sort(groups)
            for _, g in ipairs(groups) do
                local x = pay.parties[g]
                out[#out + 1] = ("- %d파티 %s: %s (%s)"):format(g, x.to or x.first or "?", Ledger.FormatMoney(x.expected),
                    x.done and (x.expected == 0 and "지급 없음" or "지급 완료") or "대기")
            end
        else
            for _, name in ipairs(pay.order) do
                local x = pay.people[name]
                if x then out[#out + 1] = ("- %s: %s (%s)"):format(name, Ledger.FormatMoney(x.expected), x.done and "지급 완료" or "대기") end
            end
        end
    end
    local open = {}
    for _, a in ipairs(s.anomalies) do
        if not a.resolved then open[#open + 1] = "- " .. a.text end
    end
    if #open > 0 then
        out[#out + 1] = ""
        out[#out + 1] = ("해소되지 않은 이상거래 %d건"):format(#open)
        for _, line in ipairs(open) do out[#out + 1] = line end
    end
    return table.concat(out, "\n")
end

local function buildLog(page)
    local p = panel(page, "로그", 12, 936, 500)
    UI.log = p
    p.filters = {}
    for i, f in ipairs(LOG_FILTERS) do
        local b = button(p, f[2], 110, 22)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 114, -44)
        b.nav = true
        b:SetScript("OnClick", function() UI.logFilter = f[1] ns.Refresh() end)
        p.filters[f[1]] = b
    end
    p.note:SetText("글 상자를 클릭하고 Ctrl+A, Ctrl+C로 복사할 수 있습니다.")

    local sf = CreateFrame("ScrollFrame", nil, p)
    sf:SetPoint("TOPLEFT", 12, -74)
    sf:SetSize(912, 414)
    tex(sf, "BACKGROUND", C.input):SetAllPoints()
    local e = CreateFrame("EditBox", nil, sf)
    e:SetMultiLine(true)
    e:SetAutoFocus(false)
    e:SetWidth(896)
    local font = GameFontHighlight:GetFont()
    e:SetFont(font or STANDARD_TEXT_FONT, 12, "")
    e:SetTextColor(C.text[1], C.text[2], C.text[3])
    e:SetTextInsets(8, 8, 8, 8)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    sf:SetScrollChild(e)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local max = math.max(0, e:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 60)))
    end)
    p.edit, p.scroll = e, sf
end

local function refreshLog()
    local p, s = UI.log, session()
    local filter = UI.logFilter or "summary"
    for key, b in pairs(p.filters) do b:SetKind(key == filter and "on" or nil) end
    if p.edit:HasFocus() then return end
    local text = "기록된 레이드가 없습니다."
    if s then text = (filter == "summary") and summaryText(s) or logText(s, filter, UI.sel) end
    if text ~= p.lastText then
        p.lastText = text
        p.edit:SetText(text)
        p.scroll:SetVerticalScroll(0)
    end
end

-- ---------------------------------------------------------------- 설정
local function buildSettings(page)
    local p = panel(page, "설정", 12, 460, 500)
    UI.set = p
    local rows = {
        { "start", "시작가 (골드)" }, { "inc", "최소 인상폭 (골드)" },
        { "pre", "시작 전 카운트 (초, 0이면 바로 시작)" },
        { "wait", "최고가 후 대기 시간 (초)" }, { "count", "종료 카운트 (초)" }, { "nobid", "무입찰 유찰 시간 (초)" },
        { "rollTime", "주사위 제한 시간 (초, 5 이상)" },
    }
    p.edits = {}
    for i, r in ipairs(rows) do
        local l = fs(p, 12)
        l:SetPoint("TOPLEFT", 16, -52 - (i - 1) * 28)
        l:SetText(r[2])
        local e = edit(p, 80, true, function(v)
            if r[1] == "rollTime" then
                if v and v >= 5 then ns.cfg.rollTime = v end
            elseif v and v >= 0 and (v > 0 or r[1] == "pre" or r[1] == "nobid") then ns.cfg[r[1]] = v end
            ns.Refresh()
        end)
        e:SetPoint("TOPLEFT", 300, -48 - (i - 1) * 28)
        p.edits[r[1]] = e
    end
    local ls = fs(p, 12)
    ls:SetPoint("TOPLEFT", 16, -52 - 7 * 28)
    ls:SetText("금액 단위")
    p.step = button(p, "", 140, 24)
    p.step:SetPoint("TOPLEFT", 300, -48 - 7 * 28)
    p.step:SetScript("OnClick", function()
        ns.cfg.step = (ns.Step() == 10) and 5 or 10
        ns.Refresh()
    end)

    local lq = fs(p, 12)
    lq:SetPoint("TOPLEFT", 16, -52 - 8 * 28)
    lq:SetText("경매 대상 등급")
    p.quality = button(p, "", 140, 24)
    p.quality:SetPoint("TOPLEFT", 300, -48 - 8 * 28)
    p.quality:SetScript("OnClick", function()
        ns.cfg.minQuality = (ns.cfg.minQuality >= 4) and 2 or (ns.cfg.minQuality + 1)
        ns.Refresh()
    end)

    local checks = {
        { "roundDown", "금액 단위에 안 맞는 입찰은 내림해서 인정 (끄면 무효)" },
        { "autoNext", "낙찰 후 다음 아이템 자동 진행" },
        { "announceBids", "유효 입찰마다 최고가를 채팅으로 알림" },
        { "raidWarning", "경매 시작과 낙찰을 공격대 경보(화면 중앙)로도 알림" },
        { "autoFill", "거래창을 열면 줄 금액(분배금, 초과분 반환)을 자동 입력" },
        { "chatAll", "레이드 전체 시간의 채팅 저장 (끄면 경매 구간만)" },
        { "recordParty", "5인 던전에서도 기록 (시험용)" },
        { "share", "공격대장·부공격대장일 때 내 경매 화면을 설치자에게 공유" },
        { "shareRecv", "진행자가 공유하는 화면 받기 (보기 전용)" },
    }
    p.checks = {}
    for i, c in ipairs(checks) do
        local b = check(p, c[2], function() return ns.cfg[c[1]] end, function(v) ns.cfg[c[1]] = v end)
        b:SetPoint("TOPLEFT", 16, -306 - (i - 1) * 20)
        p.checks[i] = b
    end
    local note = fs(p, 11, C.dim)
    note:SetPoint("BOTTOMLEFT", 16, 16)
    note:SetWidth(430)
    note:SetWordWrap(true)
    note:SetText("입찰: 숫자만 입력 (예: 60, 150골)   포기: ㅈㅈ 또는 gg - 번복할 수 없습니다.\n무입찰 유찰 시간을 0으로 두면 입찰이 들어올 때까지 기다립니다.")

    local q = panel(page, "레이드 기록 관리", 480, 468, 500)
    UI.manage = q
    q.info = fs(q, 12)
    q.info:SetPoint("TOPLEFT", 16, -52)
    q.info:SetWidth(436)
    q.info:SetWordWrap(true)
    q.info:SetJustifyV("TOP")
    q.info:SetSpacing(5)

    q.new = button(q, "새 레이드 시작", 142, 28)
    q.new:SetPoint("TOPLEFT", 16, -190)
    q.new:SetScript("OnClick", function()
        if ns.auction then ns.Print("경매 진행 중에는 새 레이드를 시작할 수 없습니다.") return end
        ns.NewSessionHere()
    end)
    q.save = button(q, "저장 (UI 재시작)", 142, 28, "primary")
    q.save:SetPoint("LEFT", q.new, "RIGHT", 5, 0)
    q.save:SetScript("OnClick", function()
        if ns.auction then ns.Print("경매 진행 중에는 저장할 수 없습니다.") return end
        ReloadUI()
    end)
    q.del = button(q, "이 레이드 삭제", 142, 28, "danger")
    q.del:SetPoint("LEFT", q.save, "RIGHT", 5, 0)
    q.del:SetScript("OnClick", function()
        local s = session()
        if not s then return end
        if ns.auction then ns.Print("경매 진행 중에는 삭제할 수 없습니다.") return end
        StaticPopupDialogs["RAIDGOLDAUCTION_DELETE"] = StaticPopupDialogs["RAIDGOLDAUCTION_DELETE"] or {
            text = "이 레이드의 기록을 모두 삭제합니다. 되돌릴 수 없습니다.", button1 = "삭제", button2 = "취소",
            timeout = 0, whileDead = true, hideOnEscape = true,
            OnAccept = function(_, id) ns.DeleteSession(id) end,
        }
        StaticPopup_Show("RAIDGOLDAUCTION_DELETE", nil, nil, s.id)
    end)

    local help = fs(q, 11, C.dim)
    help:SetPoint("TOPLEFT", 16, -240)
    help:SetWidth(436)
    help:SetWordWrap(true)
    help:SetJustifyV("TOP")
    help:SetSpacing(5)
    help:SetText(table.concat({
        "기록은 접속을 종료하거나 UI를 재시작할 때 파일에 저장됩니다.",
        "게임이 비정상 종료되면 그 접속의 기록이 사라질 수 있으니, 레이드가 끝나면 [저장]을 누르세요.",
        "",
        "명령어",
        "/rga  또는  /공대경매     창 열기 / 닫기",
        "/rga add [아이템]        전리품 목록에 수동 추가 (Shift+클릭으로 입력)",
        "/rga dice [아이템]       주사위 대상에 바로 추가",
        "/rga mat [재료] 개수     뽀각 산출물에 바로 추가",
        "/rga new                  새 레이드 기록 시작",
        "/rga rules                경매 룰 고지",
        "/rga demo                 화면 확인용 더미 레이드 만들기",
        "/rga sim 이름 내용       혼자 시험: 그 사람이 채팅을 친 것으로 처리",
        "/rga roll 이름 숫자      혼자 시험: 그 사람이 주사위를 굴린 것으로 처리",
    }, "\n"))
end

local function refreshSettings()
    local p = UI.set
    for key, e in pairs(p.edits) do e:Set(ns.cfg[key]) end
    p.step.label:SetText(("%d골 단위"):format(ns.Step()))
    local q = QUALITY_NAME[ns.cfg.minQuality] and ns.cfg.minQuality or 4
    p.quality.label:SetText(QUALITY_NAME[q])
    color(p.quality.label, QUALITY[q])      -- 등급 이름에 그 등급의 아이템 색을 입힌다
    p.quality.edge:Color(QUALITY[q], 0.6)
    for _, c in ipairs(p.checks) do c:Update() end
    local q, s = UI.manage, session()
    if s then
        local nAuc, nSold = 0, 0
        for _, it in ipairs(s.items) do
            if it.auc then nAuc = nAuc + 1 end
            if it.price then nSold = nSold + 1 end
        end
        q.info:SetText(("%s\n시작 %s%s\n획득 %d건 · 경매 대상 %d건 · 낙찰 %d건 · 거래 %d건\n%s"):format(
            s.name or "레이드", date("%Y-%m-%d %H:%M", s.started), s.lockId and (" · 귀속 번호 " .. s.lockId) or "",
            #s.items, nAuc, nSold, #s.trades,
            isLive(s) and "|cff5cd685지금 기록 중인 레이드입니다.|r" or "|cff8f99ab지난 레이드입니다. (보기 전용)|r"))
    else
        q.info:SetText("기록된 레이드가 없습니다.")
    end
end

-- ---------------------------------------------------------------- 창
local function build()
    local f = CreateFrame("Frame", "RaidGoldAuctionFrame", UIParent)
    UI.frame = f
    f:SetSize(W, H)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tex(f, "BACKGROUND", C.bg, 0.96):SetAllPoints()
    border(f, C.line)
    tinsert(UISpecialFrames, "RaidGoldAuctionFrame")

    local title = fs(f, 15, C.gold)
    title:SetPoint("TOPLEFT", 16, -15)
    title:SetText("Raid Gold Auction")

    f.prev = button(f, "<", 22, 22, "quiet")
    f.prev:SetPoint("TOPLEFT", 104, -12)
    f.sess = fs(f, 12, C.text, "CENTER")
    f.sess:SetPoint("LEFT", f.prev, "RIGHT", 6, 0)
    f.sess:SetWidth(300)
    f.next = button(f, ">", 22, 22, "quiet")
    f.next:SetPoint("LEFT", f.sess, "RIGHT", 6, 0)
    local function step(d)
        local cur = session()
        if not cur then return end
        local list = {}
        for i, x in ipairs(ns.db.sessions) do list[i] = x end
        if ns.Share and ns.Share.remote then list[#list + 1] = ns.Share.remote end   -- 공유받은 화면은 맨 뒤에 둔다
        for i, x in ipairs(list) do
            if x.id == cur.id and list[i + d] then
                ns.viewId = list[i + d].id
                UI.sel = nil
                break
            end
        end
        ns.Refresh()
    end
    f.prev.nav, f.next.nav = true, true
    f.prev:SetScript("OnClick", function() step(-1) end)
    f.next:SetScript("OnClick", function() step(1) end)

    local close = button(f, "닫기", 44, 22, "quiet")
    close.nav = true
    close:SetPoint("TOPRIGHT", -12, -12)
    close:SetScript("OnClick", function() f:Hide() end)

    f.tabs, f.pages = {}, {}
    local names = { { "settings", "설정" }, { "log", "로그" }, { "de", "뽀각" }, { "dice", "주사위" }, { "auction", "경매" } }
    for i, t in ipairs(names) do
        local b = button(f, t[2], 56, 22, "quiet")
        b:SetPoint("TOPRIGHT", -64 - (i - 1) * 60, -12)
        b.under = tex(b, "ARTWORK", C.accent)
        b.under:SetHeight(2)
        b.under:SetPoint("BOTTOMLEFT", 8, -2)
        b.under:SetPoint("BOTTOMRIGHT", -8, -2)
        b.nav = true
        b:SetScript("OnClick", function() commitEdits() UI.page = t[1] ns.Refresh() end)
        f.tabs[t[1]] = b
        local page = CreateFrame("Frame", nil, f)
        page:SetAllPoints()
        f.pages[t[1]] = page
    end
    buildLoot(f.pages.auction)
    buildAuction(f.pages.auction)
    buildSettle(f.pages.auction)
    buildDice(f.pages.dice)
    buildDE(f.pages.de)
    buildLog(f.pages.log)
    buildSettings(f.pages.settings)

    f:SetScript("OnUpdate", function()
        if UI.dirty then
            UI.dirty = false
            UI.Draw()
        end
        updateBar()
        updateRollClock()
    end)
    f:SetScript("OnShow", function() UI.dirty = true end)
    f:SetScript("OnHide", commitEdits)
    f:Hide()
end

function UI.Draw()
    local f = UI.frame
    local s = session()
    if s and UI.sel and (not s.items[UI.sel] or s.items[UI.sel].status == "removed") then UI.sel = nil end
    if ns.auctionGroup and UI.sel then
        for _, it in ipairs(ns.auctionGroup) do
            if it.id == UI.sel then UI.sel = ns.auctionItem.id break end
        end
    end
    if ns.auctionItem and s and isLive(s) and UI.lastAuction ~= ns.auctionItem then
        UI.sel = ns.auctionItem.id     -- 경매가 시작되면 그 아이템을 보여 준다
    end
    UI.lastAuction = ns.auctionItem
    if s and s.remote then
        -- 진행자가 새 경매를 시작하면 그 아이템을 보여 준다.
        local cur
        for id in pairs(s.auctionIds or {}) do if not cur or id < cur then cur = id end end
        if cur and UI.lastRemoteAuction ~= cur then UI.sel = cur end
        UI.lastRemoteAuction = cur
    end
    local page = UI.page or "auction"
    for key, frame in pairs(f.pages) do frame:SetShown(key == page) end
    for key, b in pairs(f.tabs) do
        b:SetKind("quiet")
        color(b.label, key == page and C.accent or C.dim)
        b.under:SetShown(key == page)
    end
    if s and s.remote then
        f.sess:SetText(("|cff5cd685공유|r · %s의 화면 · %s (보기 전용)"):format(s.host or "?", s.name or "레이드"))
    elseif s then
        f.sess:SetText(("%s · %s%s"):format(s.name or "레이드", date("%m/%d %H:%M", s.started), isLive(s) and " · 기록 중" or ""))
    else
        f.sess:SetText("기록된 레이드 없음")
    end
    if page == "auction" then
        refreshLoot()
        refreshAuction()
        refreshSettle()
    elseif page == "dice" then
        refreshDice()
    elseif page == "de" then
        refreshDE()
    elseif page == "log" then
        refreshLog()
    else
        refreshSettings()
    end
end

function UI.Refresh()
    UI.dirty = true
end

function UI.Toggle()
    if not UI.frame then return end
    UI.frame:SetShown(not UI.frame:IsShown())
end

-- ---------------------------------------------------------------- 미니맵 버튼
local function buildMinimap()
    if not Minimap then return end
    local b = CreateFrame("Button", "RaidGoldAuctionMinimapButton", Minimap)
    b:SetSize(30, 30)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    ic:SetSize(20, 20)
    ic:SetPoint("CENTER")
    ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    local ring = b:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(52, 52)
    ring:SetPoint("TOPLEFT")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local function place()
        local a = math.rad(ns.cfg.minimapAngle or 215)
        b:ClearAllPoints()
        b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
    end
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            ns.cfg.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
            place()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", UI.Toggle)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Raid Gold Auction")
        GameTooltip:AddLine("클릭: 창 열기 / 닫기", 0.8, 0.8, 0.8)
        GameTooltip:AddLine("끌기: 버튼 위치 이동", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    place()
end

-- ---------------------------------------------------------------- 거래창 도우미
-- 거래창 옆에 "이 사람에게 받을 금액 / 줄 아이템 / 줄 금액"을 보여 준다. 공대 경매 창이 닫혀 있어도 뜬다.
local helper
local function buildTradeHelper()
    local f = CreateFrame("Frame", "RaidGoldAuctionTradeHelper", UIParent)
    f:SetSize(250, 150)
    f:SetFrameStrata("HIGH")
    if TradeFrame then
        f:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", 6, -12)
    else
        f:SetPoint("CENTER", 320, 120)
    end
    tex(f, "BACKGROUND", C.bg, 0.96):SetAllPoints()
    f.edge = border(f, C.line)
    f.title = fs(f, 12, C.gold)
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.who = fs(f, 12, C.text, "RIGHT")
    f.who:SetPoint("TOPRIGHT", -12, -10)
    f.lines = {}
    for i = 1, 5 do
        local l = fs(f, 11, C.dim)
        l:SetPoint("TOPLEFT", 12, -14 - i * 21)
        local v = fs(f, 12, C.text, "RIGHT")
        v:SetPoint("TOPRIGHT", -12, -13 - i * 21)
        v:SetWidth(170)
        f.lines[i] = { l = l, v = v }
    end
    f:Hide()
    return f
end

function UI.UpdateTrade()
    if not helper then return end
    local cur = ns.tradeCur
    local s = ns.Live()
    if not ns.tradeOpen or not cur or not s then helper:Hide() return end
    local owed = Ledger.Owed(s, cur.who)
    local give = Ledger.ItemsToGive(s, cur.who)
    local due, _, dueLabel = Ledger.PayDue(s, cur.who)
    local got, gave = cur.gotMoney or 0, cur.gaveMoney or 0
    if owed <= 0 and #give == 0 and (due or 0) <= 0 and got <= 0 then helper:Hide() return end

    local rows = {}
    local function row(label, value, c) rows[#rows + 1] = { label, value, c or C.text } end
    if owed > 0 or got > 0 then
        row("받을 금액", Ledger.FormatMoney(owed), C.gold)
        local state, c
        if got == owed then
            state, c = "일치", C.green
        elseif got < owed then
            state, c = (got == 0) and "아직 안 올림" or ("부족 " .. Ledger.FormatMoney(owed - got)), C.gold
        else
            state, c = "초과 " .. Ledger.FormatMoney(got - owed) .. " - 수락 금지", C.red
        end
        row("올라온 금액", ("%s · %s"):format(Ledger.FormatMoney(got), state), c)
    end
    if #give > 0 then
        local names = {}
        for i, it in ipairs(give) do names[i] = it.name end
        local onTable = {}
        for _, link in ipairs(cur.gaveItems or {}) do onTable[tonumber(link:match("item:(%d+)")) or 0] = true end
        local missing = 0
        for _, it in ipairs(give) do if not onTable[it.itemID or -1] then missing = missing + 1 end end
        row("줄 아이템", table.concat(names, ", "), missing == 0 and C.green or C.text)
        row("", missing == 0 and "모두 올림" or (missing .. "개 아직 안 올림"), missing == 0 and C.green or C.gold)
    end
    if (due or 0) > 0 then
        row(dueLabel or "줄 금액", Ledger.FormatMoney(due), C.gold)
        local c = (gave == due) and C.green or C.gold
        row("올린 금액", ("%s · %s"):format(Ledger.FormatMoney(gave), gave == due and "일치" or "불일치"), c)
    end
    if cur.fillNote and #rows < 5 then row("", cur.fillNote, C.dim) end

    helper.title:SetText("Raid Gold Auction")
    helper.who:SetText(cname(cur.who))
    for i = 1, 5 do
        local line, r = helper.lines[i], rows[i]
        if r then
            line.l:SetText(r[1])
            line.v:SetText(r[2])
            color(line.v, r[3])
            line.l:Show()
            line.v:Show()
        else
            line.l:Hide()
            line.v:Hide()
        end
    end
    helper:SetHeight(42 + math.min(#rows, 5) * 21)
    helper.edge:Color(got > owed and C.red or C.line)
    helper:Show()
end

function UI.Init()
    helper = buildTradeHelper()
    UI.helper = helper
    build()
    buildMinimap()
    UI.dirty = true
end
