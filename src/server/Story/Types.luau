--!strict
-- Types shared by the story systems (NpcSystem, QuestSystem and the dialog
-- content in Story/Dialogs).

-- A choice at the end of a dialog node. `run` happens on the server when
-- the player picks it and returns the next node to show (nil ends the talk).
export type DialogChoice = {
	text: string,
	run: ((player: Player) -> DialogNode?)?,
}

-- Some lines the NPC says one after another, then optional choices (at most
-- three). Without choices, the last page has a "Tchau!" button.
export type DialogNode = {
	lines: { string },
	choices: { DialogChoice }?,
}

-- What a dialog knows about the player who is talking (built by QuestSystem).
export type DialogContext = {
	player: Player,
	stage: string, -- story stage: "calma" | "chegada" | "perfurando" | "derrotado"
	step: string, -- id of the player's current quest step (see Story/Quests)
	progress: number, -- progress of the current step
	goal: number,
	hint: string, -- what the current step asks for
	-- True when this build has no KnowledgeSystem, so NPCs teach sciences
	-- themselves (otherwise players learn them the normal way).
	canTeachAll: boolean,
	count: (itemId: string) -> number,
	knows: (scienceId: string) -> boolean,
	-- Teaches a science (reading a book with an NPC). True when known after.
	learn: (scienceId: string) -> boolean,
	-- Completes the step when it is the player's current one.
	complete: (stepId: string) -> boolean,
	-- Gives an item once per player; `key` names the reward.
	giveOnce: (key: string, itemId: string, amount: number) -> boolean,
	-- True when the player's current step is this one or a later one.
	reached: (stepId: string) -> boolean,
	-- The player's current step title and hint, as they are right now.
	status: () -> (string, string),
}

return {}
