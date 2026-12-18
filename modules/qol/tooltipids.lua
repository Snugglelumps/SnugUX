--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
--==#  Item and spell IDs on tooltips
--==###====---- - - -  -  -  -   -    -     -    -   -  -  -  - - - ----====###
local addonName, S = ...

S.core.declareModule("tooltipids", {
    group   = "qol",
    title   = "Show Item and Spell IDs",
    blurb   = "Adds the item or spell ID to the bottom of its tooltip.",
    default = false,
    was     = { "qol", "showIDs" },
})

-- A grey "Item ID 2589" or "Spell ID 774" line at the bottom of the tooltip.
local function addID(label)
    return function(tooltip, data)
        if data.id == nil then return end   -- some tooltips carry no id
        tooltip:AddLine(label .. " " .. data.id, 0.6, 0.6, 0.6)
    end
end

-- Hooks run in the order they were added, and most addons add theirs as they
-- load, so adding ours at login puts the ID below their lines.
S.register.playerLogin(function()
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addID("Item ID"))
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Spell, addID("Spell ID"))
end)
