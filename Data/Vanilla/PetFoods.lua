-- ToonAge/Data/Vanilla/PetFoods.lua  (Classic Era / Hardcore / SoD — 11509)
--
-- Classic Era (Lv 1-60) pet-food lookup by diet category for PetCare.lua.
-- Vendor food ladder spans levels 5-55 (no TBC Outland Lv 65 items).

local TA = ToonAge
TA.Data = TA.Data or {}
TA.Data.PetFoods = {}
local F = TA.Data.PetFoods

local function ladder(diet, names)
    local levels = { 5, 15, 25, 35, 45, 55 }
    for i, name in ipairs(names) do
        if name then F.ITEMS[name] = { diet = diet, level = levels[i] } end
    end
end

F.ITEMS = {}

ladder("Meat",   { "Tough Jerky", "Haunch of Meat", "Mutton Chop", "Wild Hog Shank", "Cured Ham Steak", "Roasted Quail" })
ladder("Bread",  { "Tough Hunk of Bread", "Freshly Baked Bread", "Moist Cornbread", "Mulgore Spice Bread", "Soft Banana Bread", "Homemade Cherry Pie" })
ladder("Cheese", { "Darnassian Bleu", "Dalaran Sharp", "Dwarven Mild", "Stormwind Brie", "Fine Aged Cheddar", "Alterac Swiss" })
ladder("Fruit",  { "Shiny Red Apple", "Tel'Abim Banana", "Snapvine Watermelon", "Goldenbark Apple", "Moon Harvest Pumpkin", "Deep Fried Plantains" })
ladder("Fungus", { "Forest Mushroom Cap", "Red-speckled Mushroom", "Spongy Morel", "Delicious Cave Mold", "Raw Black Truffle", "Dried King Bolete" })
ladder("Fish",   { "Slitherskin Mackerel", "Longjaw Mud Snapper", "Bristle Whisker Catfish", "Rockscale Cod", "Striped Yellowtail", "Spinefin Halibut" })

local function extras(diet, names)
    for _, name in ipairs(names) do
        if not F.ITEMS[name] then F.ITEMS[name] = { diet = diet } end
    end
end

extras("Meat", {
    "Stringy Wolf Meat", "Chunk of Boar Meat", "Charred Wolf Meat", "Roasted Boar Meat",
    "Coyote Meat", "Bear Meat", "Lean Wolf Flank", "Tough Condor Meat", "Tender Wolf Meat",
    "Mystery Meat", "Red Wolf Meat", "Tiger Meat", "Raptor Flesh", "White Spider Meat",
    "Sandworm Meat", "Heavy Kodo Meat", "Stag Meat", "Giant Clam Meat", "Zesty Clam Meat",
    "Smoked Bear Meat", "Lean Venison", "Kodo Meat", "Raptor Egg",
})
extras("Fish", {
    "Raw Brilliant Smallfish", "Raw Longjaw Mud Snapper", "Raw Loch Frenzy", "Raw Rainbow Fin Albacore",
    "Raw Bristle Whisker Catfish", "Raw Mithril Head Trout", "Raw Rockscale Cod", "Raw Glossy Mightfish",
    "Raw Redgill", "Raw Nightfin Snapper", "Raw Sunscale Salmon", "Raw Spotted Yellowtail",
    "Raw Whitescale Salmon", "Raw Summer Bass", "Raw Winter Squid", "Baked Salmon",
})
extras("Bread",  { "Conjured Muffin", "Conjured Bread", "Conjured Rye", "Conjured Pumpernickel", "Conjured Sourdough", "Conjured Sweet Roll", "Conjured Cinnamon Roll" })

for _, name in ipairs({
    "Conjured Muffin", "Conjured Bread", "Conjured Rye",
    "Conjured Pumpernickel", "Conjured Sourdough", "Conjured Sweet Roll", "Conjured Cinnamon Roll",
}) do
    if F.ITEMS[name] then F.ITEMS[name].conjured = true end
end

function F:Get(name)
    if type(name) ~= "string" then return nil end
    return self.ITEMS[name]
end

function F:IsEdible(entry, petLevel)
    if not entry then return false end
    if not petLevel or not entry.level then return true end
    return (petLevel - entry.level) < 30
end

function F:Rank(entry, petLevel)
    if entry.conjured then return 4, -(entry.level or 0) end
    if not petLevel or not entry.level then return 3, 0 end
    if entry.level >= petLevel then
        return 1, entry.level
    end
    return 2, -entry.level
end
