--!strict
-- How loud each recording from the library really is, measured in Studio on Dec 25 with an
-- AudioAnalyzer at Volume 1: `peak` of full scale, and `starts`, the seconds of silence
-- before anything is heard. All volumes in the game were first guessed from the titles, and
-- some of these files are fifty times quieter than others: Samuel could not hear the gun.
--
-- A new recording: measure it and put it in. tests_pure/sound_levels.spec.luau asks for it.

local SoundLevels = {}

export type Level = { peak: number, starts: number? }
SoundLevels.LEVELS = {
	[1837831782] = { peak = 0.95 },
	[9112910429] = { peak = 0.53 },
	[9113015345] = { peak = 0.29, starts = 0.6 },
	[9113015925] = { peak = 0.88, starts = 0.3 },
	[9113022904] = { peak = 0.44, starts = 0.6 },
	[9113073742] = { peak = 0.38, starts = 0.4 },
	[9113073796] = { peak = 0.43, starts = 0.5 },
	[9113104337] = { peak = 0.80 },
	[9113432516] = { peak = 0.20 },
	[9113630798] = { peak = 0.23 },
	[9113632396] = { peak = 0.62 },
	[9113633463] = { peak = 0.03 },
	[9113846674] = { peak = 1.00 },
	[9114007186] = { peak = 1.00, starts = 0.2 },
	[9114057128] = { peak = 0.07 },
	[9114205783] = { peak = 0.49, starts = 1.0 },
	[9114206542] = { peak = 1.00, starts = 2.0 },
	[9114224432] = { peak = 0.56 },
	[9114237705] = { peak = 0.87, starts = 0.4 },
	[9114362396] = { peak = 0.43 },
	[9114362625] = { peak = 0.23 },
	[9114373678] = { peak = 0.06 },
	[9114374050] = { peak = 0.06, starts = 0.2 },
	[9114377713] = { peak = 0.58, starts = 0.7 },
	[9114408980] = { peak = 0.29, starts = 0.4 },
	[9114523345] = { peak = 0.26 },
	[9114583503] = { peak = 0.82 },
	[9114692325] = { peak = 0.75 },
	[9114693911] = { peak = 0.60 },
	[9116275998] = { peak = 0.76 },
	[9116276051] = { peak = 0.67 },
	[9116276946] = { peak = 0.77 },
	[9116362998] = { peak = 0.20 },
	[9116495722] = { peak = 0.17 },
	[9116495977] = { peak = 0.19 },
	[9116496074] = { peak = 0.17 },
	[9116546326] = { peak = 0.53 },
	[9116546593] = { peak = 0.52 },
	[9116546968] = { peak = 0.57 },
	[9116547012] = { peak = 0.52 },
	[9116646197] = { peak = 0.48, starts = 0.2 },
	[9116646419] = { peak = 0.85 },
	[9116646433] = { peak = 1.00 },
	[9116669528] = { peak = 0.48 },
	[9116669896] = { peak = 0.50 },
	[9116699396] = { peak = 0.74, starts = 0.3 },
	[9116718912] = { peak = 1.00 },
	[9116893799] = { peak = 0.87 },
	[9116982942] = { peak = 0.51 },
	[9116983417] = { peak = 0.35 },
	[9116983420] = { peak = 0.38 },
	[9117037749] = { peak = 0.47 },
	[9117070077] = { peak = 1.00 },
	[9117158538] = { peak = 0.24, starts = 0.2 },
	[9117307194] = { peak = 0.65 },
	[9117726024] = { peak = 0.30 },
	[9117873165] = { peak = 0.46, starts = 0.7 },
	[9117873333] = { peak = 0.23, starts = 0.3 },
	[9117873396] = { peak = 0.20, starts = 0.9 },
	[9117882503] = { peak = 0.17, starts = 0.2 },
	[9117888197] = { peak = 0.52, starts = 0.3 },
	[9117911726] = { peak = 0.14, starts = 0.2 },
	[9117911872] = { peak = 0.57, starts = 0.5 },
	[9118046160] = { peak = 0.66 },
	[9118138684] = { peak = 0.44 },
	[9118138693] = { peak = 0.47 },
	[9118199054] = { peak = 0.83 },
	[9118201324] = { peak = 1.00 },
	[9118201896] = { peak = 1.00 },
	[9118327718] = { peak = 0.28 },
	[9118348761] = { peak = 0.21 },
	[9118358110] = { peak = 0.19 },
	[9118365353] = { peak = 0.14 },
	[9118686201] = { peak = 0.09 },
	[9118687051] = { peak = 0.05 },
	[9118688017] = { peak = 0.21 },
	[9119159035] = { peak = 0.02 },
	[9119186021] = { peak = 0.67, starts = 3.7 },
	[9119413402] = { peak = 0.24 },
	[9119414082] = { peak = 0.32 },
	[9119630175] = { peak = 0.64 },
	[9119651975] = { peak = 0.19 },
	[9119727134] = { peak = 0.78 },
	[9120093264] = { peak = 0.30 },
	[9120094547] = { peak = 0.28 },
	[9120102194] = { peak = 0.34 },
	[9120378686] = { peak = 0.70 },
	[9120484518] = { peak = 0.55 },
	[9120560453] = { peak = 0.62 },
	[9120610374] = { peak = 0.57 },
	[9120707659] = { peak = 0.65, starts = 0.2 },
	[9120806242] = { peak = 0.03, starts = 0.3 },
	[9120806410] = { peak = 0.04 },
	[9120880067] = { peak = 0.12 },
	[9120880314] = { peak = 0.10 },
	[9120888623] = { peak = 0.90 },
	[9120985853] = { peak = 0.56 },
	[9125404340] = { peak = 0.58 },
	[9125484367] = { peak = 0.79 },
	[9125484526] = { peak = 0.77 },
	[9125484709] = { peak = 0.77 },
	[9125484743] = { peak = 0.77 },
	[9125661443] = { peak = 0.61 },
	[9125661444] = { peak = 0.68 },
	[9125981410] = { peak = 0.44, starts = 0.3 },
	[9125982245] = { peak = 0.44, starts = 0.5 },
	[9126103903] = { peak = 0.98, starts = 0.2 },
	[9126104015] = { peak = 0.18 },
	[9126138070] = { peak = 0.27 },
	[9126138210] = { peak = 0.19 },
	[9126149486] = { peak = 0.38, starts = 0.7 },
	[83499239189264] = { peak = 0.53 },
	[128372311890958] = { peak = 0.49 },
	[138728682241099] = { peak = 0.51 },
} :: { [number]: Level }

local MOST = 3 -- what an AudioPlayer takes
local EVEN = 3 -- a quiet take is raised this much at most

-- Where to start the file, so that it is heard at once.
function SoundLevels.starts(id: number): number
	local level = SoundLevels.LEVELS[id]
	return if level and level.starts then level.starts else 0
end

-- The volume for one of these takes, so that all of them are about as loud as the loudest.
function SoundLevels.volume(volume: number, ids: { number }, id: number): number
	local own = SoundLevels.LEVELS[id]
	if not own then
		return math.min(volume, MOST)
	end
	local loudest = own.peak
	for _, other in ids do
		local level = SoundLevels.LEVELS[other]
		loudest = math.max(loudest, if level then level.peak else 0)
	end
	return math.min(volume * math.min(loudest / own.peak, EVEN), MOST)
end

return SoundLevels
