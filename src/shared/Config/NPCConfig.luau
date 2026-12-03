--!strict
--[[
	NPCConfig.luau
	Comedic names, personalities, deeds, naughty crimes, and reaction dialogues for Kids & Adults.
]]

local NPCConfig = {}

NPCConfig.KidNames = {
	"Little Timmy",
	"Barnaby Jr.",
	"Pippa Peppermint",
	"Maximus Tinsel",
	"Daisy Snowball",
	"scooter McFrost",
	"Gwendolyn Glitter",
	"Toby Chimney",
	"Zoe Gingerbread",
	"Ollie Mistletoe",
	"Chloe Cranberry",
	"Billy Blizzard",
}

NPCConfig.AdultNames = {
	"Uncle Barnaby",
	"Aunt Mildred",
	"Grumpy Mr. Humbug",
	"Mayor Jingleheimer",
	"Chef Nutmeg",
	"Professor Eggnog",
	"Cousin Eddie Frost",
	"Madame Tinsel",
	"Sergeant Sleighbell",
	"Neighbor Ned",
	"Baroness Fruitcake",
	"Coach Kringle",
}

NPCConfig.Personalities = {
	"Over-Caffeinated",
	"Dramatic Opera Singer",
	"Suspiciously Polite",
	"Cookie Hoarder",
	"Competitive Caroler",
	"Sleepwalking Philosopher",
	"Amateur Magician",
	"Extreme Coupon Clipper",
	"Conspiracy Theorist (Believes Elves are Robots)",
	"Professional Snowball Sniper",
}

NPCConfig.NiceDeeds = {
	Kid = {
		"Shoveled the elderly neighbor's driveway and left hot cocoa.",
		"Shared their very last dinosaur nugget with their crying sibling.",
		"Left carrots, celery, AND a protein shake out for Rudolph.",
		"Knit tiny woolen mittens for every stray squirrel on the block.",
		"Volunteered to untangle 400 feet of knotted Christmas lights without complaining.",
		"Taught the family golden retriever how to sing Jingle Bells on pitch.",
		"Donated half their allowance to the North Pole Reindeer Dental Fund.",
	},
	Adult = {
		"Paid off the entire neighborhood's overdue snowplow bills anonymously.",
		"Baked 12 dozen fresh cinnamon rolls for the night-shift mail carriers.",
		"Wore an inflatable reindeer suit for 6 hours just to cheer up the block.",
		"Rescued a frozen caroler troupe with a thermos of homemade spiced cider.",
		"Never once played holiday music at 6 AM on a Sunday morning.",
		"Tipped the delivery drivers 100% and gave them hand-warmers.",
		"Hosted a free toy-repair workshop in their garage all December.",
	},
}

NPCConfig.NaughtyCrimes = {
	Kid = {
		"Replaced the family toothpaste tube with extra-sticky marshmallow fluff.",
		"Mailed their broccoli leftovers directly to the North Pole complaint desk.",
		"Built an unsanctioned ice-rink trap on the front porch steps.",
		"Used Mom's vintage wrapping paper to mummify the family cat.",
		"Programmed the smart speaker to blast polka remixes of Jingle Bells at 3 AM.",
		"Ate every single icing roof off the neighborhood gingerbread village.",
		"Tried to bribe the Elf on the Shelf with counterfeit Monopoly money.",
	},
	Adult = {
		"Double-parked their SUV across three reindeer landing zones.",
		"Re-gifted a petrified 1997 fruitcake for the seventh consecutive year.",
		"Stole the inflatable Santa from the neighbor's lawn during a blizzard.",
		"Told all the kids on the block that Santa outsourced delivery to drones.",
		"Rigged the chimney flue with a leaf-blower to prank the Santa Squad.",
		"Hoarded every last carton of peppermint ice cream in a 15-mile radius.",
		"Turned off their porch light on Christmas Eve and hid the cookies.",
	},
}

-- Reaction dialogues matrix: [Reputation][ActionCategory]
NPCConfig.ReactionDialogues = {
	Good_Gift = {
		"HOORAY! Best Christmas ever! Thank you, Santa Squad!",
		"I knew shoveling all that snow would pay off! You rock!",
		"WAIT—is this actually for me?! Warm holiday fuzzies activated!",
		"Bless your tinsel-covered boots! I'll leave extra cookies next year!",
	},
	Good_Punishment = {
		"WHAT?! I shared my last dino nugget for THIS?! Betrayal!",
		"HEY! Did you misread the Naughty & Nice clipboard?! I WAS GOOD!",
		"I'm filing a formal grievance with Mrs. Claus immediately!",
		"Why is Santa's squad bullying the nicest citizen on the street?!",
	},
	Bad_Punishment = {
		"GAH! Okay, okay! I admit it! The marshmallow toothpaste was my fault!",
		"MERCY! I promise I'll return the neighbor's inflatable Santa tomorrow!",
		"Busted by the Santa Squad! My holiday crime spree is over!",
		"ACK! Justice tastes like frozen coal and humiliation!",
	},
	Bad_Gift = {
		"BWAHAHA! I pulled off the crime of the century AND still got a present!",
		"Wait... you're rewarding me?! Crime really DOES pay at Christmas!",
		"Suckers! I hid the cookies and STILL made out like a bandit!",
		"Ooh, free loot! I mean—ahem—yes, I was definitely a very good angel!",
	},
}

-- Personality-linked ambient speech bubbles displayed while NPCs wait inside houses
NPCConfig.AmbientChatterByPersonality = {
	["Over-Caffeinated"] = {
		"IS IT MORNING YET?! ☕⚡",
		"I can hear the sleigh bells in 4K!",
		"Three espressos deep and counting!",
	},
	["Dramatic Opera Singer"] = {
		"♪ FA-LA-LA-LAAAA! ♪",
		"My cocoa deserves a standing ovation!",
		"*dramatic gasp* Is that... TINSEL?!",
	},
	["Suspiciously Polite"] = {
		"Nothing to see here, officer elf...",
		"I am a 100% certified angel. 😇",
		"Would you like a receipt for my good deeds?",
	},
	["Cookie Hoarder"] = {
		"Hands off my snickerdoodles...",
		"One for Santa, twelve for me.",
		"My gingerbread vault is impenetrable! 🍪",
	},
	["Competitive Caroler"] = {
		"My Jingle Bells beat the neighbors'!",
		"Warming up my high C... 🎶",
		"Caroling is a contact sport.",
	},
	["Sleepwalking Philosopher"] = {
		"Zzz... if coal burns, is it a gift...?",
		"Zzz... am I on the list...?",
		"Zzz... who delivers presents to Santa?",
	},
	["Amateur Magician"] = {
		"Watch me make these cookies vanish!",
		"Is THIS your candy cane? 🎩",
		"Wait, where did my rabbit go?!",
	},
	["Extreme Coupon Clipper"] = {
		"50% off tinsel?! Bargain!",
		"Do elves accept expired vouchers?",
		"Buy one fruitcake, get three free?!",
	},
	["Conspiracy Theorist (Believes Elves are Robots)"] = {
		"Reindeer aren't real... wake up!",
		"I hear servo motors on the roof! 🤖",
		"Check the elves for charging ports!",
	},
	["Professional Snowball Sniper"] = {
		"Wind speed 4 knots... perfect.",
		"Nobody survives my icy fastball. ❄️",
		"Packing a regulation-weight slushball...",
	},
} :: { [string]: { string } }

-- Drowsy ambient chatter for sleepy/dozing NPCs
NPCConfig.SleepyChatter = {
	"Zzz... ❄️",
	"*snore*... cookies...",
	"Zzz... is that a reindeer?",
	"*yawn*... five more minutes...",
	"Zzz... sugarplums...",
} :: { string }

-- Fallback ambient chatter for practice dummies or unmatched personalities
NPCConfig.GenericAmbientChatter = {
	"Did I hear boots on the roof?",
	"Smells like peppermint in here! 🍬",
	"Hope the Nice List didn't glitch...",
	"Just minding my festive business. 🎄",
	"Wait, was that a chimney rattle?",
} :: { string }

-- Staged-action anticipation chatter shown while a player is mid-minigame
NPCConfig.AnticipationChatter = {
	Excited = {
		"Ooh! Is that for ME?! 🎁",
		"Yes yes yes!! ✨",
		"I've been SO good!",
	},
	Nervous = {
		"Uh oh... please no coal! 😰",
		"Wait—I can explain!!",
		"Sweating peppermint right now...",
	},
	Disguised = {
		"Ahem... totally normal citizen here. 😇",
		"Nothing suspicious at all!",
		"Just your average holiday saint...",
	},
}

return NPCConfig
