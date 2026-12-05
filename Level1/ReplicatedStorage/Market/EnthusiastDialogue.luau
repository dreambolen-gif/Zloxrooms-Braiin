-- Dialogue for the Costco Enthusiast, the roaming shopper in the supermarket level.
-- Used by ServerScriptService.EnthusiastDirector. Each conversation is a tree of nodes:
--   lines   = what he says (typed out in the shared dialog box)
--   options = player choices; each option is itself a node (lines + optional follow-up options)
-- A node without options ends that branch. Conversations are picked at random per interaction.

local Enthusiast = {}

Enthusiast.Name = "Costco Enthusiast"

-- One of these is sometimes prepended to the first line set for extra variety.
Enthusiast.Barks = {
	"Oh! A fellow shopper!",
	"You look like someone who appreciates bulk pricing.",
	"Perfect timing. I was just thinking about aisle six.",
	"Careful, this place will change your life.",
	"Did you smell the bakery section on your way in? EXACTLY.",
}

Enthusiast.Conversations = {
	{
		lines = {
			"Can I help you find anything? I know every shelf in this building. Personally.",
			"Snacks? Drinks? Frozen? Emotional support? I'm your guy.",
		},
		options = {
			{
				text = "What's your favorite product here?",
				lines = {
				"The 3.4 kilogram tub of gummy bears. It's not a snack, it's a LIFESTYLE.",
				"I've eaten exactly one tub per week for six years. My doctor and I don't discuss it anymore.",
			},
				options = {
				{
					text = "That's... a lot of gummy bears.",
					lines = {
					"It's not a problem, it's a BULK PURCHASE. That's the whole point of this place!",
					"Everything here is bigger than it needs to be. That's love.",					},
				},
				{
					text = "What's your second favorite?",
					lines = {
					"The rotating inventory. One day it's patio furniture, the next it's a canoe.",
					"I bought a kayak here once. I don't have a car. Or water within 40 miles.",
					"No regrets. It's currently my bookshelf.",
					},
				},
			},
			},
			{
				text = "Why do you love this place so much?",
				lines = {
					"Free samples, friend. FREE. SAMPLES.",
					"Where else can you eat a full balanced meal, get your winter tires, and a casket, all under one roof?",
					"They had a casket display next to the birthday cakes once. I wept. It was beautiful.",
				},
				options = {
					{
					text = "You know they're just a store, right?",
					lines = {
						"JUST a store? JUST?!",
						"This place has a food court, an optical center, and my heart.",
						"I'm going to pretend I didn't hear that.",
					},
				},
				{
					text = "How much time do you spend here?",
					lines = {
						"I arrive when the doors open. I leave when... hm.",
						"You know, I don't actually remember leaving recently.",
						"The lighting in here is so consistent. Day, night, it's all the same here. It's lovely.",
					},
				},
			},
			},
			{
				text = "I'm good, thanks.",
				lines = {
					"Suit yourself! I'll be around. I'm ALWAYS around.",
				},
			},
		},
	},
	{
		lines = {
			"You HAVE to try the frozen section. HAVE to.",
			"The freezers hum at exactly the right frequency. I've measured it.",
		},
		options = {
			{
				text = "Have you tried the frozen food?",
				lines = {
					"Tried it? I have a mattress in the freezer aisle.",
					"The microwavable mac and cheese is 4 kilograms. FOUR. It comes with a handle.",
					"A HANDLE. On MAC AND CHEESE. This is the peak of human achievement.",
				},
				options = {
				{
					text = "You slept in the freezer aisle?",
					lines = {
						"Napped. There's a difference.",
						"It's the quietest place in the building. Just me, the hum, and 900 fish sticks.",
					},
				},
				{
					text = "A handle on mac and cheese... wow.",
					lines = {
					"I know. I KNOW. I've bought eleven.",
					"Nine are still in my cart. I'm saving them for a special occasion.",
					"Like a Tuesday.",
				},
				},
			},
			},
			{
				text = "The freezers hum? At a frequency?",
				lines = {
					"62 hertz. Soothing. Scientific. Possibly haunted.",
					"The vending machine hums differently though. Lower. Hungrier.",
					"Don't look at it directly. Just... get your snacks from aisle four.",
				},
			},
			{
				text = "Maybe later, it's cold over there.",
				lines = {
					"Cold is just flavor waiting to happen!",
					"...But okay. I respect the journey. I'll be in the freezer aisle if you need me.",
				},
			},
		},
	},
	{
		lines = {
			"The drinks aisle. Ahh. Where hydration meets destiny.",
		},
		options = {
			{
				text = "What do you think about the drinks?",
				lines = {
					"They sell a 48-pack of water. FORTY-EIGHT.",
					"Individually that's barely anything, but together? That's a statement piece.",
					"I keep mine in the shape of a heart. In my living room.",
				},
				options = {
				{
					text = "Do you even drink that much water?",
					lines = {
						"I don't drink it. I admire it.",
						"Consumption is temporary. Bulk is forever.",
					},
				},
				{
					text = "What about the soda?",
					lines = {
					"The soda comes in a drum. A DRUM. Roughly the size of a small dishwasher.",
						"My nephews call it 'The Abyss'. I call it Tuesday juice.",
					},
				},
			},
			},
			{
				text = "Aisle of destiny, huh?",
				lines = {
					"You laugh, but I once found a juice here that was discontinued in 2004.",
					"It was still cold. Still delicious. This place defies time itself.",
					"Best 30 cents I ever spent. It was labeled wrong. I still think about that deal.",
				},
			},
			{
				text = "I should get going.",
				lines = {
					"Of course! Hydrate responsibly! Or don't! The 48-pack is on sale!",
				},
			},
		},
	},
	{
		lines = {
			"Did you know? Shopping fact. Free of charge.",
		},
		options = {
			{
				text = "Hit me with a shopping fact.",
				lines = {
					"Shopping carts are the largest land mammals a store will let you ride. That's a fact I made up, but it FEELS true.",
				},
				options = {
				{
					text = "That's definitely not true.",
					lines = {
						"Facts are just opinions with confidence, and I am VERY confident.",
						"Here's a real one: the average shopper walks 3 kilometers per trip. I do nine. Personal record.",
					},
				},
				{
					text = "Another one!",
					lines = {
						"The hot dog at the food court has cost the same since 1985. It's the only stable thing in my life.",						"When everything else changes... the hot dog remains.",						"Sometimes I just stand near it. For comfort.",					},
				},
			},
			},
			{
				text = "Do you have any shopping tips?",
				lines = {
					"Never shop hungry. Unless you WANT to buy 60 cheese wheels. Then always shop hungry.",
					"Also: the sample lady on Saturdays? She gives double portions if you compliment her hat.",
					"I've worn the same hat for six years so she knows I'm a professional.",
				},
			},
			{
				text = "No thanks, facts aren't my thing.",
				lines = {
					"Everyone says that until they know the hot dog fact. It changes you.",
				},
			},
		},
	},
	{
		lines = {
			"You look like you haven't visited the snack wall yet. Life-changing. Structural. SNACKS.",
		},
		options = {
			{
				text = "What are the snacks like?",
				lines = {
					"There's a chip bag the size of a couch cushion. It has a RESEALABLE strip that actually works.",
					"Most resealable strips are a lie. This one? Engineering. This one is love.",
				},
				options = {
				{
					text = "What's inside the big bag?",
					lines = {
						"Chips. So many chips. 1.1 kilograms.",						"I finished one in a weekend once. I saw colors. I heard the freezers applaud.",					},
				},
				{
					text = "Big fan of the resealable strip, I see.",
					lines = {
						"The strip is the hero we don't deserve.",						"Freshness is a right, not a privilege!",					},
				},
			},
			},
			{
				text = "Any candy recommendations?",
				lines = {
					"The chocolate box has 96 pieces. I counted. Twice. On two different boxes. Consistency!",
					"There's a map inside telling you which one is which, but I like to live dangerously. No map. Chaos candy.",
				},
			},
			{
				text = "I'd better keep shopping.",
				lines = {
					"Godspeed, fellow shopper. May your cart be full and your lines be short.",
				},
			},
		},
	},
	{
		lines = {
			"People always ask me the same thing, you know.",
		},
		options = {
			{
				text = "Do you ever actually leave this store?",
				lines = {
					"Define 'leave'. Legally? Occasionally. Spiritually? Never.",
					"My membership card is laminated, framed, and hanging above my fireplace.",
					"Second fireplace. The first one is entirely canned beans.",
				},
				options = {
				{
					text = "The beans... why?",
					lines = {
						"They were 40% off. That's not a choice, that's destiny.",						"There are 900 cans. It's load-bearing at this point.",						},
				},
				{
					text = "That's a little concerning.",
					lines = {
						"Concern is just envy wearing a trench coat!",
					},
				},
			},
			},
			{
				text = "What do people ask you?",
				lines = {
					"'Are you an employee?' No! I just dress like the vests because I believe in the brand.",
					"'Sir, this is the third sample today.' And yet the samples remain free. Checkmate.",
				},
			},
			{
				text = "I need to go now.",
				lines = {
					"They all say that. Then the hot dog calls them back. It always does.",
				},
			},
		},
	},
}

return Enthusiast