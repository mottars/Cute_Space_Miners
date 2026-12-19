--!strict
-- Moves flying rockets on this client, every frame, along the path the
-- server put on them (Shared/Util/RocketFlight). The server only places the
-- rocket at take-off and at touchdown, so the trip is smooth here even at
-- thousands of studs per second. Runs before the camera, which follows the
-- rocket's seat.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RocketFlight = require(Shared:WaitForChild("Util"):WaitForChild("RocketFlight"))

local RocketFlightController = {}

local TAG = "DevRocket"
local RENDER_STEP_NAME = "RocketFlight"

type Flight = { plan: RocketFlight.Plan, start: number }

local flights: { [Model]: Flight } = {}
local watched: { [Instance]: RBXScriptConnection } = {}

local function refresh(rocket: Model)
	local text = rocket:GetAttribute(RocketFlight.PLAN_ATTRIBUTE)
	local start = rocket:GetAttribute(RocketFlight.START_ATTRIBUTE)
	if typeof(text) ~= "string" or typeof(start) ~= "number" then
		flights[rocket] = nil
		return
	end
	local plan = RocketFlight.decode(text)
	flights[rocket] = if plan then { plan = plan, start = start } else nil
end

local function watch(instance: Instance)
	if not instance:IsA("Model") or watched[instance] then
		return
	end
	local rocket = instance :: Model
	watched[rocket] = rocket.AttributeChanged:Connect(function(name: string)
		if name == RocketFlight.PLAN_ATTRIBUTE or name == RocketFlight.START_ATTRIBUTE then
			refresh(rocket)
		end
	end)
	refresh(rocket)
end

local function unwatch(instance: Instance)
	local connection = watched[instance]
	if connection then
		connection:Disconnect()
	end
	watched[instance] = nil
	if instance:IsA("Model") then
		flights[instance :: Model] = nil
	end
end

local function update()
	if next(flights) == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	for rocket, flight in flights do
		if not rocket.Parent then
			flights[rocket] = nil
			continue
		end
		if not rocket.PrimaryPart then
			continue -- still arriving: its pivot (the Base part) is not here yet
		end
		local time = math.min(now - flight.start, flight.plan.total)
		rocket:PivotTo(RocketFlight.sample(flight.plan, time))
	end
end

function RocketFlightController.start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(watch)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unwatch)
	for _, rocket in CollectionService:GetTagged(TAG) do
		watch(rocket)
	end
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.First.Value, update)
end

return RocketFlightController
