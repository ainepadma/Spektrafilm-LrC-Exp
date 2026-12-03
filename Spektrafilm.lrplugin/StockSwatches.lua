local LrFileUtils = import "LrFileUtils"
local LrPathUtils = import "LrPathUtils"
local LrTasks = import "LrTasks"
local Json = require "Json"
local Panel = require "RecipePanel"

local Swatches = {}
Swatches.__index = Swatches

function Swatches.new(session, lists, render, dirty)
    local stocks = {film={}, paper={}}
    for kind, group in pairs(stocks) do
        for _, stock in ipairs(lists[kind]) do group[stock.value] = stock end
    end
    return setmetatable({session=session, lists=lists, stocks=stocks, render=render,
        dirty=dirty, revision=0, sequence=0, cache={}, waiting={},
        paths={film={},paper={}}, errors={film={},paper={}}}, Swatches)
end

function Swatches:update(photo, inputVersion, recipe, directScan)
    local source = photo and Json.encode({id=tostring(photo.localIdentifier),
        edit=photo:getRawMetadata("lastEditTime"), version=inputVersion})
    local settings = {film=recipe.film, paper=recipe.paper, options=recipe.options}
    local signature = Json.encode(settings)
    if source == self.source and signature == self.signature and directScan == self.directScan then return end
    self.photo, self.source, self.signature, self.directScan = photo, source, signature, directScan
    self.settings = settings
    self.revision = self.revision + 1
    self.waiting, self.paths, self.errors = {}, {film={},paper={}}, {film={},paper={}}
end

function Swatches:allowed(kind, id)
    local group = self.stocks[kind]
    if not group or not group[id] then return false end
    if kind == "film" then return true end
    local film = self.stocks.film[self.settings.film]
    return not self.directScan and film and film.channel == group[id].channel
end

function Swatches:request(kind, ids, revision)
    if revision ~= self.revision or not self.photo or not self.stocks[kind] or type(ids) ~= "table" then return end
    self.kind, self.waiting = kind, {}
    for _, id in ipairs(ids) do
        if self:allowed(kind, id) then self.waiting[#self.waiting+1] = id end
    end
end

function Swatches:renderOne(kind, id, revision, idle)
    if self.revision ~= revision or not idle() or not self:wanted(kind, id) then return end
    local settings = Json.clone(self.settings)
    settings[kind] = id
    local recipe = Panel.forRender(settings, self.lists)
    local source, photo = self.source, self.photo
    local key = Json.encode({source=source, recipe=recipe})
    for i, entry in ipairs(self.cache) do
        if entry.key == key then
            table.remove(self.cache, i)
            table.insert(self.cache, 1, entry)
            return entry.path
        end
    end
    if not self.input or self.inputSource ~= source then
        if self.input then LrFileUtils.delete(self.input); self.input = nil end
        self.input = self.render.input(photo, self.session, 192, 192)
        self.inputSource = source
    end
    if self.revision ~= revision or not idle() or not self:wanted(kind, id) then return end
    self.sequence = self.sequence + 1
    local path = LrPathUtils.child(self.session, "swatch-" .. self.sequence .. ".jpg")
    self.render.film(self.session, self.input, path, recipe.film, recipe.paper, "fast-color",
                     recipe.options, {inputSpace="prophoto",outputSpace="srgb",paperBorder="none",quality=90,stockSwatch=true})
    table.insert(self.cache, 1, {key=key,path=path})
    if #self.cache > 48 then
        local removed = table.remove(self.cache).path
        -- A previously scrolled card may still reference this entry in this revision.
        for _, paths in pairs(self.paths) do
            for stock, cached in pairs(paths) do if cached == removed then paths[stock] = nil end end
        end
        LrFileUtils.delete(removed)
    end
    return path
end

function Swatches:wanted(kind, id)
    if kind ~= self.kind then return false end
    for _, stock in ipairs(self.waiting) do if stock == id then return true end end
    return false
end

-- Issue at most one background render at a time. Let interactive previews and
-- queued exports take the worker as soon as the current small rendition ends.
function Swatches:tick(idle)
    if self.busy or not idle() then return end
    local kind, revision = self.kind, self.revision
    for _, id in ipairs(self.waiting) do
        if not self.paths[kind][id] and not self.errors[kind][id] then
            self.busy = true
            LrTasks.startAsyncTask(function()
                local ok, path = LrTasks.pcall(self.renderOne, self, kind, id, revision, idle)
                if revision == self.revision then
                    if ok then self.paths[kind][id] = path
                    else self.errors[kind][id] = tostring(path) end
                    if path then self.dirty() end
                end
                self.busy = false
            end)
            return
        end
    end
end

return Swatches
