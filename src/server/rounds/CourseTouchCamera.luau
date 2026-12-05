--!strict
-- Course rounds (Slip-and-Slide today) give touch players the Classic camera while Playing.
-- Roblox's default touch camera is Follow, which turns with the character and swings the view
-- sideways after a bumper hit, fighting the course camera (CourseCameraController, #113).
-- Only the server can set Player.DevTouchCameraMode (a client gets "lacking capability RobloxScript").
-- Classic still turns when the player drags; it just doesn't swing on its own.
-- One saved map for the whole module: restore() puts back every locked player, whichever round locked them.
-- That's safe while only one round runs at a time (RoundService today). A second course round shares this state.
-- Spec: tests/unit/server/rounds/CourseTouchCamera.spec.luau

local CourseTouchCamera = {}

-- Each locked player's mode from before the round, put back on restore.
local saved: { [Player]: Enum.DevTouchCameraMovementMode } = {}

-- Sets each player's touch camera to Classic. A player already locked keeps the mode saved first.
function CourseTouchCamera.lock(players: { Player })
	for _, player in players do
		if saved[player] == nil then
			saved[player] = player.DevTouchCameraMode
		end
		player.DevTouchCameraMode = Enum.DevTouchCameraMovementMode.Classic
	end
end

-- Drops a player without touching them again (they left the round or the server).
function CourseTouchCamera.forget(player: Player)
	saved[player] = nil
end

-- Puts back every locked player's own mode.
function CourseTouchCamera.restore()
	for player, mode in saved do
		player.DevTouchCameraMode = mode
	end
	table.clear(saved)
end

return CourseTouchCamera
