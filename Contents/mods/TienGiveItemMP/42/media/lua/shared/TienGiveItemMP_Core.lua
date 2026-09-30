TienGiveItemMP = TienGiveItemMP or {}

TienGiveItemMP.MODULE = "TienGiveItemMP"
TienGiveItemMP.DEFAULT_DISTANCE = 2
TienGiveItemMP.CLIENT_SLACK = 1
TienGiveItemMP.SERVER_SLACK = 2
TienGiveItemMP.BATCH_SIZE = 20
TienGiveItemMP.BATCH_MAX_WEIGHT = 0.1
TienGiveItemMP.FLOOR_CAPACITY = 50

function TienGiveItemMP.GetGiveDistance()
    local vars = SandboxVars and SandboxVars.TienGiveItemMP
    local distance = vars and tonumber(vars.GiveDistance)
    if not distance or distance < 1 then
        return TienGiveItemMP.DEFAULT_DISTANCE
    end
    return distance
end

function TienGiveItemMP.IsInRange(giver, receiver, slack)
    if math.floor(giver:getZ()) ~= math.floor(receiver:getZ()) then
        return false
    end
    local distance = TienGiveItemMP.GetGiveDistance() + (slack or 0)
    return math.abs(giver:getX() - receiver:getX()) <= distance
        and math.abs(giver:getY() - receiver:getY()) <= distance
end

function TienGiveItemMP.CanReceive(giver, receiver)
    if not giver or not receiver or receiver == giver then
        return false
    end
    if not instanceof(receiver, "IsoPlayer") or receiver:isAnimal() then
        return false
    end
    return not receiver:isDead()
end

function TienGiveItemMP.IsGiftable(item)
    if not item then
        return false
    end
    if item:isHumanCorpse() or item:isForceDropHeavyItem() then
        return false
    end
    if instanceof(item, "AnimalInventoryItem") then
        return false
    end
    local itemType = item:getType()
    if itemType == "CandleLit" or itemType == "Lantern_HurricaneLit" or item:hasTag(ItemTag.LIT_LANTERN) then
        return false
    end
    return true
end

function TienGiveItemMP.IsCarriedBy(item, character)
    local container = item and item:getContainer()
    return container ~= nil and container:isInCharacterInventory(character)
end

function TienGiveItemMP.GetDuration(character, items)
    if character:isTimedActionInstant() then
        return 1
    end
    local maxTime = 0
    for i = 0, items:size() - 1 do
        local weight = math.min(items:get(i):getActualWeight(), 3)
        maxTime = math.max(maxTime, 50 * weight * 0.1)
    end
    if character:hasTrait(CharacterTrait.DEXTROUS) then
        maxTime = maxTime * 0.5
    end
    if character:hasTrait(CharacterTrait.ALL_THUMBS) or character:isWearingAwkwardGloves() then
        maxTime = maxTime * 2.0
    end
    return maxTime
end

function TienGiveItemMP.Notify(player, command, args)
    args.target = player:getOnlineID()
    if isServer() then
        sendServerCommand(player, TienGiveItemMP.MODULE, command, args)
    elseif not isClient() and TienGiveItemMP.OnNotify then
        TienGiveItemMP.OnNotify(player, command, args)
    end
end
