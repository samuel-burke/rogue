--!nocheck
-- What a spec gives in place of src/server/Props: nothing is uploaded, so the parts are
-- what is seen. With ROGUE_MODELS=DIR (tools/make_models.py --pretend DIR) it is the real one
-- with all the models, and the same checks run with those.
--
--   Props.use(world)      before anything that asks for Props is loaded

local process = require("@lune/process")

local Props = {}

local function none() end

function Props.use(world)
	if process.env.ROGUE_MODELS then
		world.useModels("Props")
		return
	end
	world.stubs["src/server/Props"] = {
		has = function()
			return false
		end,
		swap = function(_, p)
			return p
		end,
		place = none,
		fit = none,
		wear = none,
		stand = none,
		hide = none,
		stretch = none,
		layer = none,
		run = none,
	}
end

return Props
