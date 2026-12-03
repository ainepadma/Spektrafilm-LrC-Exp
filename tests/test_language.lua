package.path="Spektrafilm.lrplugin/?.lua;"..package.path
_PLUGIN={path="project/Spektrafilm.lrplugin"}
local host, file, writeResult = "zh_CN", nil, 0
local sdk={
    LrFileUtils={exists=function() return file and "file" end,readFile=function() return file end},
    LrPathUtils={parent=function() return "project" end, child=function(a,b) return a.."/"..b end},
    LrLocalization={currentLanguage=function()return host end},
}
function import(name)return assert(sdk[name])end
package.loaded.WindowsProcess=function(fields)
    assert(fields[1]=="project/.runtime/workspace-language.txt")
    if writeResult==0 then file=fields[2] end
    return writeResult
end
local lang=require "Language"
local errors=require "RenderErrors"
lang.open()
assert(lang.preference()=="auto" and lang.code()=="zh")
assert(errors.text("Output exists: D:/照片/image.jpg"):find("D:/照片/image.jpg",1,true))
assert(lang.setPreference("en") and lang.code()=="en" and file=="en")
assert(lang.t("工作区错误 · %s","my-photo")=="Workspace error · my-photo")
assert(errors.text("图片水印需要 PNG 文件。")=="Choose a PNG file for the image watermark.")
assert(errors.text("EACCES: 我的照片")=="EACCES: 我的照片")
host="zh-TW"
lang.open()
assert(lang.preference()=="en" and lang.code()=="en")
assert(lang.setPreference("auto") and lang.code()=="zh")
host="fr"
lang.open()
assert(lang.preference()=="auto" and lang.code()=="en")
assert(lang.setPreference("zh") and lang.code()=="zh")
assert(not lang.setPreference("unexpected") and file=="zh")
writeResult=1
assert(not pcall(lang.setPreference,"en") and lang.code()=="zh" and file=="zh")
file="corrupt"
lang.open()
assert(lang.preference()=="auto" and lang.code()=="en")
sdk.LrLocalization.currentLanguage=function() error("no locale available") end
lang.open()
assert(lang.code()=="en")
print("Passed host language detection, persisted override, reset, write failure and renderer messages.")
