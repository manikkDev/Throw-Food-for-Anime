--!strict
-- Owner - who may open the owner's admin panel (plan 22). ONE account: the game's owner, RealSwertz.
--
-- By user id, never by name (a username can be changed and then taken by someone else). Not read from the
-- config's AdminUserIds either: the panel is the owner's alone, so another developer, a Studio tester, or an
-- edit to that list does not unlock it. The server (OwnerService) checks this on every action; the client only
-- uses it to decide whether to build the button.

local Owner = {}

Owner.USER_ID = 3540923881 -- RealSwertz

function Owner.is(userId: number): boolean
	return userId == Owner.USER_ID
end

return Owner
