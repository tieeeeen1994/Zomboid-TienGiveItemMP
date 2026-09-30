require "TienGiveItemMP_Core"
require "TienGiveItemMP_Options"
require "TimedActions/TienGiveItemAction"

local function canSee(playerObj, other)
    if not other:isInvisible() then
        return true
    end
    local role = playerObj:getRole()
    return role ~= nil and role:hasCapability(Capability.SeesInvisiblePlayers)
end

local function getReceivers(playerObj)
    local receivers = {}
    local seen = {}
    local function consider(other)
        if not other or seen[other] then
            return
        end
        seen[other] = true
        if TienGiveItemMP.CanReceive(playerObj, other) and canSee(playerObj, other)
            and TienGiveItemMP.IsInRange(playerObj, other, 0) then
            local dx = other:getX() - playerObj:getX()
            local dy = other:getY() - playerObj:getY()
            table.insert(receivers, {
                player = other,
                name = other:getDisguisedDisplayName(),
                distance = dx * dx + dy * dy,
            })
        end
    end

    local online = getOnlinePlayers()
    if online then
        for i = 0, online:size() - 1 do
            consider(online:get(i))
        end
    end
    for i = 0, getNumActivePlayers() - 1 do
        consider(getSpecificPlayer(i))
    end

    table.sort(receivers, function(a, b)
        if a.distance ~= b.distance then
            return a.distance < b.distance
        end
        return a.name < b.name
    end)
    return receivers
end

local function getGiftableItems(playerObj, items)
    local giftable = {}
    for _, item in ipairs(ISInventoryPane.getActualItems(items)) do
        if not item:isFavorite() and TienGiveItemMP.IsGiftable(item) and TienGiveItemMP.IsCarriedBy(item, playerObj) then
            table.insert(giftable, item)
        end
    end
    return giftable
end

local function queueUnequip(playerObj, item)
    playerObj:removeAttachedItem(item)
    if playerObj:isHandItem(item) then
        ISTimedActionQueue.add(ISUnequipAction:new(playerObj, item, 1, "drop"))
    elseif playerObj:isEquipped(item) then
        ISTimedActionQueue.add(ISUnequipAction:new(playerObj, item, 50))
    end
end

local function makeBatches(items)
    local batches = {}
    local openBatches = {}
    for _, item in ipairs(items) do
        local fullType = item:getFullType()
        local light = round(item:getWeight(), 3) <= TienGiveItemMP.BATCH_MAX_WEIGHT
        local batch = light and openBatches[fullType] or nil
        if batch and batch:size() >= TienGiveItemMP.BATCH_SIZE then
            batch = nil
        end
        if not batch then
            batch = ArrayList.new()
            table.insert(batches, batch)
            if light then
                openBatches[fullType] = batch
            end
        end
        batch:add(item)
    end
    return batches
end

local function onGive(playerObj, receiver, items)
    local ready = {}
    for _, item in ipairs(items) do
        if TienGiveItemMP.IsCarriedBy(item, playerObj) then
            queueUnequip(playerObj, item)
            table.insert(ready, item)
        end
    end
    for _, batch in ipairs(makeBatches(ready)) do
        ISTimedActionQueue.add(TienGiveItemAction:new(playerObj, receiver, batch))
    end
end

local function onFillInventoryObjectContextMenu(playerNum, context, items)
    local playerObj = getSpecificPlayer(playerNum)
    if not playerObj or playerObj:isDead() then
        return
    end
    local giftable = getGiftableItems(playerObj, items)
    if #giftable == 0 then
        return
    end
    local receivers = getReceivers(playerObj)
    if #receivers == 0 then
        return
    end

    local anchor = getText("ContextMenu_Drop")
    if TienGiveItemMP.Options.IsRootLayout() then
        for _, receiver in ipairs(receivers) do
            local name = getText("ContextMenu_TienGiveItemMP_GiveTo", receiver.name)
            context:insertOptionAfter(anchor, name, playerObj, onGive, receiver.player, giftable)
            anchor = name
        end
        return
    end

    local option = context:insertOptionAfter(anchor, getText("ContextMenu_TienGiveItemMP_Give"), nil, nil)
    local subMenu = ISContextMenu:getNew(context)
    context:addSubMenu(option, subMenu)
    for _, receiver in ipairs(receivers) do
        subMenu:addOption(receiver.name, playerObj, onGive, receiver.player, giftable)
    end
end

Events.OnFillInventoryObjectContextMenu.Add(onFillInventoryObjectContextMenu)
