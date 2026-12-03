-- Drive the normal menu entry point and the same messages as the WPF sidebar.
package.path="Spektrafilm.lrplugin/?.lua;"..package.path
local Json=require "Json"
local catalog, photos, active, selected, visible={},{}
local stored,inputs,renders,events={}, {}, {}, {}
local deleted,files={},{}
local state,saved,closed,callback=nil,nil,false,nil
local now=0
for i=1,4 do
    photos[i]={localIdentifier=i,edited=1,
        requestJpegThumbnail=function(_,w,h,f) f("jpeg") end,
        getRawMetadata=function(self,key)
            if key=="uuid" and i==2 then return "2f692a71-916c-4e6a-a78f-ec25d3ce4fed" end
            if key=="uuid" and i==3 then error("unsupported metadata field") end
            if key=="lastEditTime" then return self.edited end
            if key=="dateTimeOriginal" then return "2026-11-0"..i end
            if key=="path" then return "/original/"..i..".tif" end
        end,
        getFormattedMetadata=function(_,key) if key=="fileName" then return i..".tif" end end}
end
active,selected,visible=nil,{},photos
catalog.getPath=function() return "/catalog" end
catalog.getTargetPhoto=function() return active end
catalog.getTargetPhotos=function() assert(active);return selected end
catalog.getMultipleSelectedOrAllPhotos=function() assert(#selected==1);return visible end
local modules={
    LrApplication={activeCatalog=function() return catalog end},
    LrLocalization={currentLanguage=function()return "zh_CN" end},
    LrDate={currentTime=function() return now end},
    LrPathUtils={child=function(a,b)return a.."/"..b end,parent=function()return "." end,
        standardizePath=function(s)return s end,removeExtension=function(s)return s:gsub("%.[^.]+$","")end,
        isAbsolute=function(s)return s:sub(1,1)=="/" end},
    LrFileUtils={delete=function(p)deleted[p]=true end,exists=function(p)return files[p] and "file" or false end,
        createAllDirectories=function()return true,true end,chooseUniqueFileName=function(p)return p end,
        readFile=function(p)return files[p] end},
    LrTasks={pcall=pcall,startAsyncTask=function(f)f()end,sleep=function()end},
    LrDialogs={showBezel=function(msg)error(msg,0)end},
    LrDigest={SHA256={digest=function(s)return s end}},
    LrFunctionContext={callWithContext=function(_,f)
        local cleanup={}
        f({addCleanupHandler=function(_,h)cleanup[#cleanup+1]=h end})
        for i=#cleanup,1,-1 do cleanup[i]() end
    end},
}
function import(name)return assert(modules[name],name) end
package.loaded.WindowsProcess=function(fields)
    assert(fields[1]=="./.runtime/workspace-language.txt")
    files[fields[1]]=fields[2]
    return 0
end
local grainKey=require("Printing").grainKey
assert(grainKey(photos[1])=="1" and grainKey(photos[3])=="3")
assert(grainKey(photos[2])=="2f692a71-916c-4e6a-a78f-ec25d3ce4fed")
_PLUGIN={path="Spektrafilm.lrplugin"}
package.loaded.ProjectData={
    read=function(folder,key)return stored[folder..key]end,
    write=function(folder,records)for k,v in pairs(records) do stored[folder..k]=Json.clone(v) end end,
}
package.loaded.ExportSettings={
    load=function()return {folder="/export",format="tif",edge=0,mode="full"}end,
    save=function(...) saved={...} end,
    presets=dofile("Spektrafilm.lrplugin/ExportSettings.lua").presets,
    savePreset=dofile("Spektrafilm.lrplugin/ExportSettings.lua").savePreset,
}
local Render={
    newSession=function()return "/session"end,stopSession=function()end,closeSession=function()end,
    profiles=function()return {film={{value="neg",channel="color",type="negative",title="Negative",targetPrint="paper"},
        {value="slide",channel="color",type="positive",title="Slide"},
        {value="ilford_hp5_plus_400",channel="bw",type="negative",title="HP5 Plus"}},
        paper={{value="paper",channel="color",title="Paper"},
        {value="ilford_multigrade_iv_rc",channel="bw",title="Multigrade"}}}end,
    input=function(photo,_,w,h,space)
        local path="/session/input-"..(#inputs+1)..".tif"
        inputs[#inputs+1]={id=photo.localIdentifier,w=w,h=h,space=space,path=path}
        return path
    end,
    film=function(_,input,path,film,paper,mode,options,printing)
        renders[#renders+1]={input=input,path=path,film=film,mode=mode,options=options,printing=Json.clone(printing)}
        if callback then local fn=callback;callback=nil;fn() end
    end,
}
package.loaded.Render=Render
package.loaded.WorkerSession={request=function(_,args)
    events[#events+1]=args
    if args[1]=="crop-input" then
        for i,v in ipairs(args)do if v=="--info" then files[args[i+1]]='{"fraction":0.5,"origin":[19,37]}' end end
    end
end}
local steps={}
local function step(fn)steps[#steps+1]=fn end
local function send(kind,a) return function(dispatch)dispatch(kind,a or {})end end
step(function() assert(state.position=="0 / 0" and not state.canExport);active,selected=photos[2],{photos[2]}end)
step(function(d)
    assert(state.photoId=="2" and state.position=="2 / 4" and #state.thumbs==4)
    assert(renders[1].printing.paperBorder=="auto" and renders[1].printing.displayProof and renders[1].mode=="full")
    assert(state.preview:match("%.png$") and state.thumbs[2].selected)
    d("viewport",{width=2260,height=1350})
end)
step(function(d)
    assert(inputs[#inputs].w==2260 and inputs[#inputs].h==1350)
    d("edit",{group="options",key="film_ev",value=.2,photoId="2",draft=true})
    assert(renders[#renders].printing.draft)
end)
step(function(d)
    assert(state.draft and state.status:find("快览",1,true))
    d("edit",{group="options",key="film_ev",value=.2,photoId="2",draft=false})
    assert(not renders[#renders].printing.draft and state.photoId=="2")
    local superseded
    callback=function()
        superseded=renders[#renders].path
        d("edit",{group="options",key="film_ev",value=.35,photoId="2"})
    end
    d("edit",{group="options",key="film_ev",value=.3,photoId="2",draft=true})
    assert(deleted[superseded] and renders[#renders].options.film_ev==.35 and not renders[#renders].printing.draft)
    d("edit",{group="printing",key="paperBorder",value="black",photoId="2"})
    d("edit",{group="printing",key="paperMargin",value=.1,photoId="2"})
    d("edit",{group="options",key="film_ev",value=.45,photoId="2"})
    d("copy",{photoId="2"})
end)
local cachedPath
step(function(d)
    cachedPath=state.preview
    assert(not state.draft)
    assert(renders[#renders].printing.paperBorder=="black" and renders[#renders].printing.paperMargin==.1)
    d("navigate",{delta=1})
    d("edit",{group="recipe",key="film",value="slide",photoId="2"})
end)
step(function(d)
    assert(state.photoId=="3" and active==photos[2] and state.recipe.film=="neg")
    d("edit",{group="recipe",key="film",value="slide",photoId="3"})
    d("edit",{group="options",key="film_ev",value=-.4,photoId="3"})
end)
step(function(d)
    assert(state.directScan and not state.canPaper)
    d("paste",{groups={2},photoId="3"})
end)
step(function(d)
    assert(state.recipe.options.film_ev==.45, "paste must restore the copied exposure")
    d("navigate",{delta=-1})
end)
step(function(d)
    assert(state.photoId=="2" and state.preview==cachedPath)
    d("inspect",{enabled=true,mode="split",zoom="fit",divider=34})
end)
step(function(d)
    assert(state.histogram and state.preview:match("view.png$") and events[#events][1]=="inspect")
    assert(table.concat(events[#events]," "):find("--before-space prophoto",1,true))
    local n=#renders;d("inspect",{enabled=true,mode="before",divider=51})
    assert(#renders==n,"moving the divider must reuse the inspected pixels")
    d("inspect",{enabled=true,mode="after",zoom="roi",x=37,y=45})
end)
step(function(d)
    assert(events[#events-1][1]=="crop-input" and renders[#renders].printing.frameFraction==.5)
    local proof=renders[#renders].printing
    assert(proof.grainKey==grainKey(photos[2]) and proof.grainX==19 and proof.grainY==37 and proof.inputSpace=="prophoto")
    d("inspect",{enabled=false})
    d("edit",{group="export",key="nameTemplate",value="{name}-proof"})
    d("preset",{operation="save",name="proof"})
end)
step(function(d)
    assert(state.preview==cachedPath and not state.histogram and package.loaded.ExportSettings.presets().proof.nameTemplate=="{name}-proof")
    d("export",{photoId="2"})
    local r=renders[#renders]
    assert(r.path=="/export/2-proof.tif" and r.printing.paperBorder=="black" and not r.printing.displayProof)
    assert(r.printing.grainKey==grainKey(photos[2]))
end)
step(function()
    assert(state.results:find("2%-proof.tif"))
end)
step(function(d)
    local drain
    callback=function()
        -- Queue the first batch while its display preview is still rendering.
        local start=modules.LrTasks.startAsyncTask
        modules.LrTasks.startAsyncTask=function(f)drain=f end
        d("export",{photoId="2"})
        modules.LrTasks.startAsyncTask=start
    end
    d("viewport",{width=2000,height=1250})
    assert(drain,"the preview must allow an export click")
    d("edit",{group="printing",key="paperBorder",value="warm"})
    d("navigate",{delta=1})
    d("edit",{group="export",key="folder",value="/second"})
    d("export",{photoId="3"})
    d("edit",{group="export",key="folder",value="/export"})
    drain()
    assert(renders[#renders-1].path=="/export/2-proof.tif" and renders[#renders-1].printing.paperBorder=="black")
    assert(renders[#renders].path=="/second/3-proof.tif" and renders[#renders].film=="slide")
    d("navigate",{delta=-1})
end)
step(function(d)
    d("edit",{group="export",key="format",value="di"})
    d("edit",{group="export",key="space",value="p3"})
    assert(renders[#renders].printing.cineon and renders[#renders].printing.outputSpace=="p3")
    d("edit",{group="export",key="format",value="tif"})
    active,selected=photos[2],{photos[2],photos[3],photos[4]}
end)
step(function(d)
    assert(state.selection=="已选 3 张");d("edit",{group="export",key="pair",value=true})
    d("export",{})
    assert(renders[#renders].printing.pairInput and renders[#renders].printing.pairFilm=="slide")
    assert(renders[#renders].printing.grainKey==grainKey(photos[2]) and renders[#renders].printing.pairGrainKey=="3")
end)
step(function(d)
    assert(state.results:find("缺少第二张",1,true))
    d("edit",{group="export",key="pair",value=false})
    callback=function()d("stop",{})end
    local before=#renders;d("export",{});assert(#renders==before+1)
end)
step(function(d)
    assert(state.status:find("队列已停止",1,true));d("sync",{groups={1,5}})
    d("instant",{stock="bw",photoId=state.photoId})
end)
step(function(d)
    assert(state.recipe.film=="ilford_hp5_plus_400" and state.recipe.paper=="ilford_multigrade_iv_rc")
    assert(state.recipe.printing.paperLayout=="instant" and state.recipe.printing.paperMargin==.06)
    d("edit",{group="printing",key="instantFrame",value="square"})
    d("edit",{group="printing",key="instantPosition",value=-.4})
    d("edit",{group="printing",key="paperCaption",value="记录 {date}"})
    d("filmPreset",{operation="save",name="proof"})
    d("edit",{group="printing",key="paperMargin",value=.13})
    d("filmPreset",{operation="current",name="proof"})
end)
step(function(d)
    assert(state.filmPresets[1]=="proof" and state.recipe.printing.paperMargin==.06)
    assert(package.loaded.ExportSettings.presets().proof.nameTemplate=="{name}-proof")
    d("filmPreset",{operation="selection",name="proof"})
    d("navigate",{index=2})
end)
step(function()
    assert(state.recipe.film=="ilford_hp5_plus_400" and state.recipe.printing.paperLayout=="instant")
    assert(state.recipe.printing.paperCaption=="记录 {date}" and state.recipe.printing.instantPosition==-.4)
    assert(renders[#renders].printing.paperCaption=="记录 2026-11-0"..state.photoId)
    assert(state.export.folder=="/export")
end)
step(function(d)
    d("swatches",{kind="film",ids={"neg"},photoId=state.photoId,revision=state.swatchRevision})
end)
step(function(d)
    assert(state.swatches.film.neg and renders[#renders].printing.stockSwatch and renders[#renders].mode=="fast-color")
    d("edit",{group="recipe",key="film",value="neg",swatch=true,photoId=state.photoId,revision=state.swatchRevision})
end)
step(function(d)
    assert(state.recipe.film=="neg" and state.recipe.paper=="paper" and not state.swatches.film.neg)
    d("edit",{group="recipe",key="film",value="slide",swatch=true,photoId=state.photoId,revision=state.swatchRevision-1})
    assert(renders[#renders].film=="neg", "late card clicks must not replace the new recipe")
end)
local priorPicture,priorRecipe,renderCount
step(function(d)
    assert(state.language=="zh" and state.languagePreference=="auto")
    priorPicture,priorRecipe,renderCount=state.preview,Json.encode(state.recipe),#renders
    d("language",{value="en"})
end)
step(function(d)
    assert(state.language=="en" and state.languagePreference=="en")
    assert(state.results:find("Skipped",1,true) and state.results:find("2-proof.tif",1,true))
    assert(state.preview==priorPicture and Json.encode(state.recipe)==priorRecipe and #renders==renderCount)
    assert(state.exportTitle:find("Export") and not state.selection:find("已选",1,true))
    d("language",{value="auto"})
end)
step(function()
    assert(state.language=="zh" and state.languagePreference=="auto" and state.selection:find("已选",1,true))
    assert(state.results:find("跳过",1,true) and state.results:find("2-proof.tif",1,true))
    active,selected=nil,{}
end)
step(function() assert(state.position=="0 / 0" and not state.canExport and not state.preview) end)
local ws={
    open=function(language)assert(language=="zh");return {}end,close=function()closed=true end,focus=function()end,
    status=function()return nil end,stage=function(_,name)return "/session/"..name end,
    publish=function(_,s)
        assert(not (s.status or ""):find("工作区错误",1,true),s.status)
        state=Json.clone(s)
    end,
    poll=function(_,dispatch)
        local f=table.remove(steps,1);if not f then return false end
        now=now+2;f(dispatch);return true
    end,
}
local original=dofile
function dofile(path)
    if path:match("/ExportSettings%.lua$") then return package.loaded.ExportSettings end
    if path:match("/WorkspaceSession%.lua$") then return ws end
    if path:match("/Render%.lua$") then return Render end
    return original(path)
end
dofile("Spektrafilm.lrplugin/FilmWindow.lua")
assert(closed and saved and not _G.spektrafilmWindow)
-- Even without Python, an English-speaking user can understand setup
-- instructions, and can change the language from that same error screen.
files["./.runtime/workspace-language.txt"]="en"
ws.open=function(language) assert(language=="en"); return {} end
ws.publish=function(_,data) state=Json.clone(data) end
Render.newSession=function()
    error(require("Language").t("渲染环境未就绪。请先按项目 README 完成 Windows 环境安装。"),0)
end
ws.poll=function(_,dispatch)
    if state.language=="en" then
        assert(state.status:find("The renderer is not ready.",1,true))
        dispatch("language",{value="auto"})
        return true
    end
    assert(state.language=="zh" and state.status:find("渲染环境未就绪",1,true))
    return false
end
dofile("Spektrafilm.lrplugin/FilmWindow.lua")
assert(not _G.spektrafilmWindow)
print("Passed single-window navigation, high-DPI previews, paper proof/export, inspector, presets, and batch controls.")
