-- Treaty lengths (base turns, the game scales them by game speed). These are the game's default values, so as shipped
-- this file changes nothing. Alliances are not stored in the database: the game works out "turns left" from the turn the
-- alliance started plus this limit, so lowering a value and reloading a save also shortens treaties that already exist.
-- Applies to every civ, AI included. Edit a number, save, and reload your game to apply it.
UPDATE GlobalParameters SET Value = 30 WHERE Name = 'DIPLOMACY_ALLIANCE_TIME_LIMIT';
UPDATE GlobalParameters SET Value = 30 WHERE Name = 'DIPLOMACY_DECLARED_FRIENDSHIP_TIME_LIMIT';
UPDATE GlobalParameters SET Value = 30 WHERE Name = 'DIPLOMACY_DENOUNCE_TIME_LIMIT';
UPDATE GlobalParameters SET Value = 30 WHERE Name = 'DIPLOMACY_DEFENSIVE_PACT_TIME_LIMIT';
