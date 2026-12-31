-- 거래창을 지켜보다가 성사된 거래를 장부에 반영한다. 골드 수령은 거래창으로만 이루어진다.
local _, ns = ...
local Ledger = ns.Ledger

local cur   -- 열려 있는 거래의 현재 상태

local function money(fn)
    local ok, v = pcall(fn)
    v = ok and tonumber(v) or 0
    return v or 0
end

local function links(fn, slots)
    local list = {}
    for i = 1, slots do
        local ok, link = pcall(fn, i)
        if ok and link and not ns.isSecret(link) then list[#list + 1] = link end
    end
    return list
end

local function snapshot()
    if not cur then return end
    cur.gaveMoney = money(GetPlayerTradeMoney)
    cur.gotMoney = money(GetTargetTradeMoney)
    -- 7번 칸은 "거래하지 않음" 칸이라 제외한다.
    cur.gaveItems = links(GetTradePlayerItemLink, 6)
    cur.gotItems = links(GetTradeTargetItemLink, 6)
    -- 받은 아이템의 개수 (뽀각 재료를 건네받을 때 쓴다)
    cur.gotCounts = {}
    for i = 1, 6 do
        local ok, link = pcall(GetTradeTargetItemLink, i)
        if ok and link and not ns.isSecret(link) then
            local n = 1
            if GetTradeTargetItemInfo then
                local ok2, _, _, qty = pcall(GetTradeTargetItemInfo, i)
                if ok2 and tonumber(qty) and tonumber(qty) > 0 then n = tonumber(qty) end
            end
            cur.gotCounts[#cur.gotCounts + 1] = n
        end
    end
    local session = ns.Live()
    if session then
        local excess = Ledger.ExcessIfAccepted(session, cur.who, cur.gotMoney)
        if excess > 0 and excess ~= cur.warned then
            cur.warned = excess
            local owed = Ledger.Owed(session, cur.who)
            ns.tradeWarning = ("%s: 받을 금액 %s, 올라온 금액 %s (%s 초과) - 수락하면 이상거래로 기록됩니다."):format(
                cur.who, Ledger.FormatMoney(owed), Ledger.FormatMoney(cur.gotMoney), Ledger.FormatMoney(excess))
            ns.Print("|cffff5555경고|r " .. ns.tradeWarning)
            if UIErrorsFrame then UIErrorsFrame:AddMessage("[Raid Gold Auction] 초과 금액입니다. 수락하지 마세요.", 1, 0.3, 0.3) end
            if PlaySound then pcall(PlaySound, 8959) end
        elseif excess == 0 and cur.warned then
            cur.warned = nil
            ns.tradeWarning = nil
        end
    end
    ns.Refresh()
    if ns.UI and ns.UI.UpdateTrade then ns.UI.UpdateTrade() end
end

-- 기록 대상 레이드 (마지막 활동 후 8시간이 지나면 거래를 더 붙이지 않는다)
local function activeSession()
    local session = ns.Live()
    if session and (time() - (session.last or 0)) > 8 * 3600 then return nil end
    return session
end

-- 거래창을 열면 이 사람에게 줄 금액(초과분 반환 또는 분배금)을 자동으로 올린다.
local function autoFill()
    local c = cur
    local session = activeSession()
    if not c or not session or not ns.cfg.autoFill then return end
    local amount, _, label = Ledger.PayDue(session, c.who)
    if not amount or amount <= 0 or money(GetPlayerTradeMoney) > 0 then return end
    if GetMoney and (GetMoney() or 0) < amount then
        c.fillNote = ("소지금 부족 - %s %s"):format(label, Ledger.FormatMoney(amount))
        if ns.UI.UpdateTrade then ns.UI.UpdateTrade() end
        return
    end
    if MoneyInputFrame_SetCopper and TradePlayerInputMoneyFrame then
        pcall(MoneyInputFrame_SetCopper, TradePlayerInputMoneyFrame, amount)
    end
    if money(GetPlayerTradeMoney) ~= amount and SetTradeMoney then pcall(SetTradeMoney, amount) end
    C_Timer.After(0.3, function()
        if cur ~= c then return end
        if money(GetPlayerTradeMoney) == amount then
            c.fillNote = ("%s %s 자동 입력됨"):format(label, Ledger.FormatMoney(amount))
        else
            c.fillNote = ("자동 입력 실패 - %s %s 직접 입력"):format(label, Ledger.FormatMoney(amount))
        end
        snapshot()
    end)
end

ns.On("TRADE_SHOW", function()
    local who = ns.UnitFull("NPC")
    if not who and TradeFrameRecipientNameText then who = TradeFrameRecipientNameText:GetText() end
    cur = { who = (who and who ~= "" and who) or "?" }
    ns.tradeWarning = nil
    ns.tradeWith = cur.who
    ns.tradeOpen = true
    ns.tradeCur = cur
    snapshot()
    C_Timer.After(0.2, autoFill)
end)

ns.On("TRADE_CLOSED", function()
    ns.tradeOpen = false
    if ns.UI and ns.UI.UpdateTrade then ns.UI.UpdateTrade() end
end)

ns.On("TRADE_MONEY_CHANGED", snapshot)
ns.On("TRADE_PLAYER_ITEM_CHANGED", snapshot)
ns.On("TRADE_TARGET_ITEM_CHANGED", snapshot)
-- 수락 버튼이 눌린 시점의 내용을 따로 보관한다. (거래가 닫히면서 값이 비워지는 경우 대비)
ns.On("TRADE_ACCEPT_UPDATE", function(playerAccepted, targetAccepted)
    snapshot()
    if not cur then return end
    if playerAccepted == 1 or targetAccepted == 1 then
        cur.final = { gaveMoney = cur.gaveMoney, gotMoney = cur.gotMoney, gaveItems = cur.gaveItems, gotItems = cur.gotItems, gotCounts = cur.gotCounts }
    else
        cur.final = nil
    end
end)

local function discard()
    cur = nil
    ns.tradeCur = nil
    ns.tradeWarning = nil
    ns.tradeWith = nil
    ns.Refresh()
    if ns.UI and ns.UI.UpdateTrade then ns.UI.UpdateTrade() end
end

ns.On("TRADE_REQUEST_CANCEL", discard)

local function onMessage(_, msg)
    if not cur or ns.isSecret(msg) or type(msg) ~= "string" then return end
    if msg == ERR_TRADE_COMPLETE then
        local tx = cur
        cur = nil
        ns.tradeCur = nil
        ns.tradeWarning = nil
        ns.tradeWith = nil
        tx.t = time()
        if tx.final then
            tx.gaveMoney, tx.gotMoney, tx.gaveItems, tx.gotItems = tx.final.gaveMoney, tx.final.gotMoney, tx.final.gaveItems, tx.final.gotItems
            tx.gotCounts = tx.final.gotCounts or tx.gotCounts
            tx.final = nil
        end
        local session = activeSession()
        if not session then
            return
        end
        local before = Ledger.OpenAnomalies(session)
        Ledger.ApplyTrade(session, tx)
        ns.OnMaterialTrade(session, tx)
        session.last = time()
        if Ledger.OpenAnomalies(session) > before then
            local a = session.anomalies[#session.anomalies]
            ns.Print("|cffff5555이상거래 기록|r " .. (a and a.text or ""))
        end
        ns.Refresh()
        if ns.UI and ns.UI.UpdateTrade then ns.UI.UpdateTrade() end
    elseif msg == ERR_TRADE_CANCELLED or msg == ERR_TRADE_BAG_FULL or msg == ERR_TRADE_TARGET_BAG_FULL then
        discard()
    end
end

ns.On("UI_INFO_MESSAGE", onMessage)
ns.On("UI_ERROR_MESSAGE", onMessage)
