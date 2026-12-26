local P = require("../../src/shared/MapPlan")
local fs = require("@lune/fs")
local o = {}
local function a(s) table.insert(o, s) end
a('<svg xmlns="http://www.w3.org/2000/svg" viewBox="-700 -100 1340 1500" width="1340" height="1500"><rect x="-700" y="-100" width="1340" height="1500" fill="#5b6e50"/>')
for x=-700,640,10 do for z=-100,1400,10 do local h=P.height(x,z) if h>0 then a(`<rect x="{x}" y="{z}" width="10.5" height="10.5" fill="rgb({120+h//1},{105+h//1},{80+h//1})"/>`) end end end
for _,p in P.PITS do for _,r in p do a(`<rect x="{r.x0}" y="{r.z0}" width="{r.x1-r.x0}" height="{r.z1-r.z0}" fill="#27506b"/>`) end end
for _,r in P.BASE_ROADS do local s={} for _,p in r.points do table.insert(s,`{p.x},{p.z}`) end a(`<polyline points="{table.concat(s," ")}" fill="none" stroke="#333" stroke-width="{r.half*2}"/>`) end
for _,r in P.ROADS do local s={} for _,p in P.smooth(r.points,r.bend or 0,20) do table.insert(s,`{p.x},{p.z}`) end a(`<polyline points="{table.concat(s," ")}" fill="none" stroke="{if r.isDirt then "#8a6a45" else "#333"}" stroke-width="{r.wide}"/>`) print(r.name, P.length(P.smooth(r.points,r.bend or 0,20))//1) end
for _,b in P.BRIDGES do local r=b.lane a(`<rect x="{r.x0}" y="{r.z0}" width="{r.x1-r.x0}" height="{r.z1-r.z0}" fill="#bbb"/>`) end
for _,h in P.HOUSES do a(`<rect x="{h.x-h.wide/2}" y="{h.z-h.deep/2}" width="{h.wide}" height="{h.deep}" fill="#b55"/>`) end
for _,t in P.trees() do a(`<circle cx="{t.x}" cy="{t.z}" r="4" fill="#234d28"/>`) end
for _,p in P.PLACES do a(`<circle cx="{p.x}" cy="{p.z}" r="14" fill="#f33"/>`) end
for _,p in require("../../src/shared/HidePlaces").LIST do a(`<circle cx="{p.x}" cy="{p.z}" r="9" fill="#f90"/>`) end
a('<rect x="-42" y="-34" width="84" height="68" fill="#ddd"/></svg>')
fs.writeFile("/private/tmp/claude-502/s/924049852071/scratchpad/plan.svg", table.concat(o))
