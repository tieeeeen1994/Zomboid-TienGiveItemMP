require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISTransferAction"
require "TienGiveItemMP_Core"

TienGiveItemAction = ISBaseTimedAction:derive("TienGiveItemAction")

local function floorHasRoom(square, item)
    local capacity = TienGiveItemMP.FLOOR_CAPACITY
    local total = square:getTotalWeightOfItemsOnFloor()
    if total >= capacity then
        return false
    end
    local weight = item:getUnequippedWeight()
    return ItemContainer.floatingPointCorrection(total) + weight <= capacity or weight >= capacity
end

local function getBaseSquare(character)
    local vehicle = character:getVehicle()
    if vehicle then
        local door = vehicle:getPassengerDoor(vehicle:getSeat(character))
        local square = door and vehicle:getSquareForArea(door:getArea())
        if square then
            return square
        end
    end
    return character:getCurrentSquare()
end

local function findDropSquare(character, item)
    local square = getBaseSquare(character)
    if not square then
        return nil
    end
    if ISTransferAction:canDropOnFloor(square, character) and floorHasRoom(square, item) then
        return square
    end
    for dy = -1, 1 do
        for dx = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                local other = getCell():getGridSquare(square:getX() + dx, square:getY() + dy, square:getZ())
                if ISTransferAction:canDropOnFloor(other, character) and floorHasRoom(other, item) then
                    return other
                end
            end
        end
    end
    return square
end

local function addRadioObject(worldItem)
    local square = worldItem:getWorldItem():getSquare()
    local radio = IsoRadio.new(getCell(), square, nil)
    local deviceData = worldItem:getDeviceData()
    if deviceData then
        radio:setDeviceData(deviceData)
    end
    radio:getModData().RadioItemID = worldItem:getID()
    square:AddSpecialObject(radio, square:getObjects():size())
    radio:transmitCompleteItemToClients()
    radio:transmitModData()
    triggerEvent("OnObjectAdded", radio)
    square:RecalcProperties()
    square:RecalcAllWithNeighbours(true)
end

local function dropOnFloor(character, square, item)
    local x, y, z = ISTransferAction.GetDropItemOffset(character, square, item)
    local worldItem = square:AddWorldInventoryItem(item, x, y, z, false)
    if worldItem and worldItem:getWorldItem() then
        worldItem:getWorldItem():setIgnoreRemoveSandbox(true)
        worldItem:getWorldItem():transmitCompleteItemToClients()
        if instanceof(worldItem, "Radio") then
            addRadioObject(worldItem)
        end
    end
end

local function removeFromGiver(giver, item)
    local source = item:getContainer()
    ISTransferAction:removeItemOnCharacter(giver, item)
    source:DoRemoveItem(item)
    sendRemoveItemFromContainer(source, item)
    source:setDrawDirty(true)
end

local function moveItem(giver, receiver, item)
    local inventory = receiver:getInventory()
    if inventory:hasRoomFor(receiver, item) then
        removeFromGiver(giver, item)
        inventory:AddItem(item)
        sendAddItemToContainer(inventory, item)
        inventory:setDrawDirty(true)
        return "inventory"
    end
    local square = findDropSquare(receiver, item)
    if not square then
        return nil
    end
    removeFromGiver(giver, item)
    dropOnFloor(receiver, square, item)
    return "floor"
end

function TienGiveItemAction:hasItemsLeft()
    for i = 0, self.items:size() - 1 do
        if TienGiveItemMP.IsCarriedBy(self.items:get(i), self.character) then
            return true
        end
    end
    return false
end

function TienGiveItemAction:isValid()
    if not TienGiveItemMP.CanReceive(self.character, self.receiver) then
        return false
    end
    if not TienGiveItemMP.IsInRange(self.character, self.receiver, TienGiveItemMP.CLIENT_SLACK) then
        return false
    end
    return self.started or self:hasItemsLeft()
end

function TienGiveItemAction:setItemsJob(jobType, delta)
    for i = 0, self.items:size() - 1 do
        local item = self.items:get(i)
        if jobType then
            item:setJobType(jobType)
        end
        item:setJobDelta(delta)
    end
end

function TienGiveItemAction:update()
    self:setItemsJob(nil, self:getJobDelta())
    self.character:setMetabolicTarget(Metabolics.LightWork)
end

function TienGiveItemAction:start()
    self.started = true
    self:setItemsJob(getText("IGUI_TienGiveItemMP_Giving", self.receiver:getDisguisedDisplayName()), 0.0)
    if self.character:isPlayerMoving() or self.character:pressedMovement(false) then
        self:setActionAnim("DropWhileMoving")
    else
        self:setActionAnim("Loot")
        self:setAnimVariable("LootPosition", "")
        self.character:reportEvent("EventLootItem")
    end
    self.sound = self.character:playSound("PutItemInBag")
end

function TienGiveItemAction:stopSound()
    if self.sound then
        self.character:stopOrTriggerSound(self.sound)
        self.sound = nil
    end
end

function TienGiveItemAction:stop()
    self:stopSound()
    self:setItemsJob(nil, 0.0)
    ISBaseTimedAction.stop(self)
end

function TienGiveItemAction:perform()
    self:stopSound()
    self:setItemsJob(nil, 0.0)
    if ISInventoryPage then
        ISInventoryPage.renderDirty = true
    end
    ISBaseTimedAction.perform(self)
end

function TienGiveItemAction:complete()
    local giver = self.character
    local receiver = self.receiver
    if not TienGiveItemMP.CanReceive(giver, receiver) then
        return true
    end
    if not TienGiveItemMP.IsInRange(giver, receiver, TienGiveItemMP.SERVER_SLACK) then
        TienGiveItemMP.Notify(giver, "tooFar", {
            receiverId = receiver:getOnlineID(),
            receiverName = receiver:getDisplayName(),
        })
        return true
    end

    local count, dropped = 0, 0
    local fullType, mixed = nil, false
    local logTypes = {}
    for i = 0, self.items:size() - 1 do
        local item = self.items:get(i)
        if TienGiveItemMP.IsGiftable(item) and TienGiveItemMP.IsCarriedBy(item, giver) then
            local itemType = item:getFullType()
            local result = moveItem(giver, receiver, item)
            if result then
                count = count + 1
                if result == "floor" then
                    dropped = dropped + 1
                end
                if fullType and fullType ~= itemType then
                    mixed = true
                end
                fullType = fullType or itemType
                table.insert(logTypes, itemType)
            end
        end
    end
    if count == 0 then
        return true
    end

    local args = {
        giverId = giver:getOnlineID(),
        giverName = giver:getDisplayName(),
        receiverId = receiver:getOnlineID(),
        receiverName = receiver:getDisplayName(),
        count = count,
        dropped = dropped,
        fullType = not mixed and fullType or "",
    }
    TienGiveItemMP.Notify(receiver, "received", args)
    TienGiveItemMP.Notify(giver, "given", args)
    if isServer() then
        print(string.format("[TienGiveItemMP] %s gave %s to %s (%d dropped at their feet)",
            giver:getUsername(), table.concat(logTypes, ", "), receiver:getUsername(), dropped))
    end
    return true
end

function TienGiveItemAction:getDuration()
    return TienGiveItemMP.GetDuration(self.character, self.items)
end

function TienGiveItemAction:adjustMaxTime(maxTime)
    return maxTime
end

function TienGiveItemAction:new(character, receiver, items)
    local o = ISBaseTimedAction.new(self, character)
    o.receiver = receiver
    o.items = items
    o.stopOnWalk = false
    o.stopOnRun = true
    o.maxTime = o:getDuration()
    return o
end
