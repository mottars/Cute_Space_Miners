--!strict
-- Riding inside a rocket. The server puts an ObjectValue named
-- "RocketSeat" in the character, pointing at an invisible part inside the
-- rocket's cabin. The player's own client (which simulates the character)
-- keeps the body on that part and hides it, and the camera stays outside.

local RocketRide = {}

RocketRide.VALUE_NAME = "RocketSeat"

-- The seat part the character rides on, or nil when not in a rocket.
function RocketRide.seatOf(character: Instance?): BasePart?
	local value = character and character:FindFirstChild(RocketRide.VALUE_NAME)
	if value and value:IsA("ObjectValue") then
		local seat = value.Value
		if seat and seat:IsA("BasePart") and seat.Parent then
			return seat
		end
	end
	return nil
end

return RocketRide
