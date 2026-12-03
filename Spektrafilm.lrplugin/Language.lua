local Language = {}
local choice, host = "auto", "en"
local supported = {auto=true, en=true, zh=true}

local function settingsPath()
    local path = import "LrPathUtils"
    return path.child(path.child(path.parent(_PLUGIN.path), ".runtime"), "workspace-language.txt")
end

local function hostLanguage()
    local ok, locale = pcall(function() return (import "LrLocalization").currentLanguage() end)
    local tag = ok and type(locale) == "string" and locale:lower():gsub("_", "-") or ""
    return (tag == "zh" or tag:match("^zh%-")) and "zh" or "en"
end

function Language.open()
    host = hostLanguage()
    local files = import "LrFileUtils"
    local path = settingsPath()
    local value
    if files.exists(path) == "file" then
        local ok, contents = pcall(files.readFile, path)
        if ok and type(contents) == "string" then value = contents:match("^%s*(%a+)%s*$") end
    end
    choice = supported[value] and value or "auto"
end

function Language.preference() return choice end
function Language.code() return choice == "auto" and host or choice end

function Language.t(source, ...)
    local translated = Language.code() == "en" and require("EnglishStrings")[source] or source
    if select("#", ...) > 0 then return string.format(translated, ...) end
    return translated
end

function Language.setPreference(value)
    if not supported[value] then return false end
    if choice ~= value then
        -- This preference is needed even when Python failed to install. The
        -- same-directory replace also supports Unicode paths on Windows.
        local run = require "WindowsProcess"
        local code = run({settingsPath(), value}, {
            "$ErrorActionPreference='Stop'",
            "$dir=[IO.Path]::GetDirectoryName($v[0])",
            "[void][IO.Directory]::CreateDirectory($dir)",
            "$temp=[IO.Path]::Combine($dir,[Guid]::NewGuid().ToString('N')+'.tmp')",
            "try { [IO.File]::WriteAllText($temp,$v[1],[Text.Encoding]::ASCII); " ..
                "if ([IO.File]::Exists($v[0])) { [IO.File]::Replace($temp,$v[0],[Management.Automation.Language.NullString]::Value) } " ..
                "else { [IO.File]::Move($temp,$v[0]) } } finally { [IO.File]::Delete($temp) }",
        })
        if code ~= 0 then error(Language.t("无法保存界面语言。"), 0) end
        choice = value
    end
    if value == "auto" then host = hostLanguage() end
    return true
end

return Language
