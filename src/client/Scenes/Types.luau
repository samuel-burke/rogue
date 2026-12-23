--!strict
-- What a file of shots is made of. How it all works is at the top of init.luau.

local SceneCues = require(game:GetService("ReplicatedStorage").Shared.SceneCues)

export type Stage = {
	name: string,
	lines: { SceneCues.Line },
	room: Instance, -- the CommandRoom
	round: Instance,
	isStill: boolean, -- reduced motion: things may change, but should not move
	folder: Folder, -- in Workspace. Gone with everything in it when this stage ends
	-- Cleans it up when this stage ends: destroys an instance, disconnects a
	-- connection, calls a function. Gives the same thing back.
	own: <T>(item: T) -> T,
	-- Sets a property for as long as this stage lasts, whatever the rest of the
	-- game does to it, and then puts it back. Call what it gives back to end it
	-- sooner.
	force: (item: Instance, property: string, value: any) -> () -> (),
}

-- A shot of Cinema.luau without its seconds, which come from the plan.
export type Frame = {
	from: CFrame,
	to: CFrame,
	view: number?,
	viewTo: number?,
	on: BasePart?, -- from and to are measured from this, wherever it goes
	follow: BasePart?,
	under: number?,
	rumble: number?,
}

export type Picture = {
	-- Runs as the shot begins. What it gives back runs every frame with the
	-- seconds into the shot, and must look right from any moment on.
	start: ((stage: Stage, seconds: number) -> ((t: number) -> ())?)?,
	-- Read after `start`, so it can be a function that uses what that made.
	camera: Frame | (stage: Stage, seconds: number) -> Frame,
}

export type Film = {
	-- Runs once, behind the black, with a stage that lasts the whole film. Build
	-- anything heavy here, so no cut has to wait for it.
	prepare: ((stage: Stage) -> ())?,
	-- By the shot's number in SceneCues. One that is not here, or that breaks, is
	-- the words on black.
	shots: { [number]: Picture },
}

return nil
