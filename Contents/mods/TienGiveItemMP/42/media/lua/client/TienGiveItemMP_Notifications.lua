require "TienGiveItemMP_Core"
require "TienGiveItemMP_Options"

local GATHER_MS = 1000

local pending = {}
local pendingCount = 0

local function playerName(onlineId, fallback)
    local player = onlineId and onlineId >= 0 and getPlayerByOnlineID(onlineId) or nil
    if player then
        return player:getDisguisedDisplayName()
    end
    return fallback or ""
end

local function describe(fullType, count)
    local name = fullType and fullType ~= "" and getItemNameFromFullType(fullType) or nil
    if not name then
        return getText("IGUI_TienGiveItemMP_Items", string.format("%d", count))
    end
    if count == 1 then
        return name
    end
    return getText("IGUI_TienGiveItemMP_ItemCount", name, string.format("%d", count))
end

local function show(entry)
    local fullType = not entry.mixed and entry.fullType or nil
    local items = describe(fullType, entry.count)
    if entry.kind == "received" then
        HaloTextHelper.addGoodText(entry.player, getText("IGUI_TienGiveItemMP_Received", entry.other, items))
        if entry.dropped > 0 then
            HaloTextHelper.addBadText(entry.player, getText("IGUI_TienGiveItemMP_ReceivedFloor", describe(fullType, entry.dropped)))
        end
    else
        HaloTextHelper.addGoodText(entry.player, getText("IGUI_TienGiveItemMP_Given", items, entry.other))
        if entry.dropped > 0 then
            HaloTextHelper.addBadText(entry.player, getText("IGUI_TienGiveItemMP_GivenFloor", entry.other, describe(fullType, entry.dropped)))
        end
    end
end

local function gather(player, kind, other, args)
    local key = string.format("%d|%s|%s", player:getPlayerNum(), kind, other)
    local entry = pending[key]
    if not entry then
        entry = { player = player, kind = kind, other = other, count = 0, dropped = 0, fullType = args.fullType, mixed = false }
        pending[key] = entry
        pendingCount = pendingCount + 1
    end
    if args.fullType == "" or entry.fullType ~= args.fullType then
        entry.mixed = true
    end
    entry.count = entry.count + (tonumber(args.count) or 0)
    entry.dropped = entry.dropped + (tonumber(args.dropped) or 0)
    entry.due = getTimestampMs() + GATHER_MS
end

local function onTick()
    if pendingCount == 0 then
        return
    end
    local now = getTimestampMs()
    local done = {}
    for key, entry in pairs(pending) do
        if now >= entry.due then
            table.insert(done, key)
        end
    end
    for _, key in ipairs(done) do
        local entry = pending[key]
        pending[key] = nil
        pendingCount = pendingCount - 1
        if entry.player and not entry.player:isDead() then
            show(entry)
        end
    end
end

function TienGiveItemMP.OnNotify(player, command, args)
    if not player or not args then
        return
    end
    local Options = TienGiveItemMP.Options
    if command == "received" then
        if Options.IsEnabled(Options.NOTIFY_RECEIVED) then
            gather(player, "received", playerName(args.giverId, args.giverName), args)
        end
    elseif command == "given" then
        if Options.IsEnabled(Options.NOTIFY_GIVEN) then
            gather(player, "given", playerName(args.receiverId, args.receiverName), args)
        end
    elseif command == "tooFar" then
        HaloTextHelper.addBadText(player, getText("IGUI_TienGiveItemMP_TooFar", playerName(args.receiverId, args.receiverName)))
    end
end

local function findLocalPlayer(onlineId)
    for i = 0, getNumActivePlayers() - 1 do
        local player = getSpecificPlayer(i)
        if player and player:getOnlineID() == onlineId then
            return player
        end
    end
    return getPlayer()
end

local function onServerCommand(module, command, args)
    if module ~= TienGiveItemMP.MODULE or not args then
        return
    end
    TienGiveItemMP.OnNotify(findLocalPlayer(args.target), command, args)
end

Events.OnServerCommand.Add(onServerCommand)
Events.OnTick.Add(onTick)
