# Only real sounds

Samuel, Jan 1, 2027: "No generated sounds in the game. All real sound effects."

- No sound effect may come from a script, a tone in code or a synthesizer, not even as a stand-in while something loads. Until a recording is there it is silent.
- In Roblox's library, look at Category on the store page. Spaceships, Energy, Stings and Electric - Tonalities are made in a studio: don't use them. Motors, Vehicles, Traffic, Ambience, Horns and the like are recordings.
- From elsewhere: read the license on the sound's own page and write down author, page and license. An upload to Roblox needs Samuel's yes. He gave it for the eight footsteps.
- The four generated backup music tracks are out too ("Yes, swap them", Jan 1): licensed tracks from the score take their place. EON's text to speech voice stays.
- tests_pure/real_sounds.spec.luau fails if one of the old numbers comes back.
- Origin unknown, kept for now: the three silenced shots in GunSound.luau (uploaded by players), four whooshes, and the robots' footsteps in the cutscenes.
- All volumes, speeds and `from`/`to` set on Jan 1 are first guesses. Nobody had listened.
