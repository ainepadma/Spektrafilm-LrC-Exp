package.path="Spektrafilm.lrplugin/?.lua;"..package.path
local pending, inputs, renders, deleted = {}, {}, {}, {}
local sdk = {
    LrTasks={startAsyncTask=function(f) pending[#pending+1]=f end, pcall=pcall},
    LrFileUtils={delete=function(path) deleted[path]=true end},
    LrPathUtils={child=function(a,b) return a.."/"..b end},
}
function import(name) return assert(sdk[name]) end
local Swatches = require "StockSwatches"
local stocks = {
    film={{value="f1",channel="color",type="negative",targetPrint="p2"},
          {value="f2",channel="color",type="negative",targetPrint="p2"},
          {value="black",channel="bw",type="negative",targetPrint="silver"},
          {value="slide",channel="color",type="positive"}},
    paper={{value="p1",channel="color",title="P1"},{value="p2",channel="color",title="P2"},
           {value="silver",channel="bw",title="Silver"}},
}
local afterRender, fail = nil, false
local render = {
    input=function(photo,session,w,h)
        assert(w==192 and h==192)
        inputs[#inputs+1]=photo
        return session.."/input"..#inputs
    end,
    film=function(session,input,path,film,paper,mode,options,printing)
        assert(mode=="fast-color" and printing.inputSpace=="prophoto" and printing.paperBorder=="none" and printing.stockSwatch)
        renders[#renders+1]={input=input,film=film,paper=paper,options=options}
        if afterRender then afterRender(); afterRender=nil end
        if fail then error("failed to render") end
    end,
}
local function photo(id) return {localIdentifier=id,getRawMetadata=function()return 1 end} end
local a,b=photo(10),photo(20)
local recipe={film="f1",paper="p1",options={film_ev=0.5}}
local changed=0
local samples=Swatches.new("session",stocks,render,function() changed=changed+1 end)
local function run(idle)
    samples:tick(function()return idle end)
    if #pending>0 then table.remove(pending,1)() end
end
samples:update(a,0,recipe,false)
samples:request("film",{"f2","black","slide"},samples.revision)
run(false)
assert(#renders==0)
run(true)
assert(#renders==1 and renders[1].film=="f2" and renders[1].paper=="p1")
run(true)
assert(renders[2].paper=="silver" and renders[2].options.film_ev==0.5)
run(true)
assert(renders[3].options.scan and #inputs==1)
samples:request("paper",{"silver","unknown","p2"},samples.revision)
run(true)
assert(#renders==4 and renders[4].film=="f1" and renders[4].paper=="p2")
local previous=samples.revision
samples:update(b,0,recipe,false)
samples:request("film",{"f1"},previous)
run(true)
assert(#renders==4 and not next(samples.paths.film))
samples:request("film",{"f2"},samples.revision)
afterRender=function()samples:update(a,0,recipe,false)end
run(true)
assert(#renders==5 and not next(samples.paths.film) and #inputs==2 and deleted["session/input1"])
samples:request("film",{"f2"},samples.revision)
run(true)
assert(#renders==5 and samples.paths.film.f2) -- back to the first photo
samples:update(a,1,recipe,false)
samples:request("film",{"f2"},samples.revision)
fail=true
run(true)
assert(samples.errors.film.f2 and not samples.paths.film.f2)
run(true)
assert(#renders==6)
samples:request("film",{},samples.revision)
run(true)
assert(#renders==6 and changed>0)
print("Visible stock previews follow the photo, paper compatibility, render priority and revision.")
