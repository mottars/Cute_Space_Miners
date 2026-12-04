--!strict
-- CollectionService tags shared between systems. Each tag has one owner
-- that creates the tagged instances; other systems find them by tag and
-- add behaviour. docs/ARCHITECTURE.md lists the attributes of each tag.

return table.freeze({
	-- A celestial body that pulls with gravity (owner: World). See Gravity.
	GravityBody = "GravityBody",

	-- A deposit you can mine: a Model (owner: World, or Story for felled
	-- trees). Attributes: Resource (resource id), Amount (hits left).
	OreNode = "OreNode",

	-- Something loose you pick up with the interact button: a Model or part
	-- (owner: World). Attributes: Resource (resource id), Count.
	Pickup = "Pickup",

	-- A standing tree (owner: World). Story fells some of them.
	Tree = "Tree",

	-- A book you read to learn a science (owner: World places them inside
	-- the school, library and university). Attributes: ScienceId, Place.
	Book = "Book",

	-- A crafting station (owner: Gameplay). Attributes: StationId
	-- ("bancada" | "fornalha" | "laboratorio" | "estaleiro"), OwnerUserId.
	Station = "Station",

	-- Where an NPC stands (owner: World). Attributes: NpcId.
	NpcSpawn = "NpcSpawn",

	-- A living NPC model (owner: Story). Attributes: NpcId.
	Npc = "Npc",

	-- An animal (owner: World). Attributes: Species, Health, MaxHealth,
	-- Hurt (boolean; Story hurts them, Gameplay heals them).
	Animal = "Animal",

	-- An alien robot you can fight (owner: Story). Attributes: EnemyId,
	-- Health, MaxHealth.
	Enemy = "Enemy",

	-- The spot where the Escavador Colossal lands (owner: World places a
	-- marker part in the valley; Story uses it).
	AlienLandingSite = "AlienLandingSite",

	-- A door that stays shut until a villager gives you the key (owner:
	-- World). Attributes: Room (id), Hint (who opens it). A player may pass
	-- when they have the attribute "Unlocked_<Room>" = true (set by Story).
	LockedDoor = "LockedDoor",

	-- The players' house in the village: an invisible part over its floor
	-- (owner: World). Attributes: Radius (studs). Stations are built here.
	Home = "Home",

	-- Centre of the village (owner: World). A part on the ground.
	VillageCenter = "VillageCenter",
})
