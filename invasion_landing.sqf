/*
    Amphibious Invasion System - Carrier Detection Module
    Author: GitHub Copilot
    Date: 2026-01-24
    
    Description: Scans the map for LPDs (Land_EF_LPD_base) and uses them
    as spawn points for amphibious invasion waves.
*/

if (!isServer) exitWith { systemChat "[INVASION] Run the landing script on the server."; };
if (isNil "INVASION_primaryBeach" || {!(INVASION_primaryBeach in allMapMarkers)}) exitWith {
    systemChat "[INVASION] No selected beach. Run invasion_overlord.sqf first.";
};
if (isNil "INVASION_selectedCarrier" || {isNull INVASION_selectedCarrier} || {!alive INVASION_selectedCarrier}) exitWith {
    systemChat "[INVASION] No active invasion ship. Run invasion_overlord.sqf first.";
};
private _operationId = missionNamespace getVariable ["INVASION_activeOperationId", ""];
if (_operationId == "") exitWith { systemChat "[INVASION] No active invasion."; };

// Global variables for invasion system
INVASION_carriers = [];
if (isNil "INVASION_waveHistory") then { INVASION_waveHistory = []; };
if (isNil "INVASION_debugEnabled") then { INVASION_debugEnabled = true; };
INVASION_debugMarkers = [];
if (isNil "INVASION_spawnedUnits") then { INVASION_spawnedUnits = []; };
if (isNil "INVASION_spawnedVehicles") then { INVASION_spawnedVehicles = []; };

/*
    Function: INVASION_findCarriers
    Description: Scans the entire map for aircraft carriers
    Returns: Array of carrier objects
*/
INVASION_findCarriers = {
    if (isNil "INVASION_selectedCarrier" || {isNull INVASION_selectedCarrier} || {!alive INVASION_selectedCarrier}) exitWith { [] };
    [INVASION_selectedCarrier]
};

/*
    Function: INVASION_getCarrierInfo
    Description: Gets detailed information about a carrier including distance from the beach
    Parameters: _carrier - The carrier object
    Returns: Array [carrier, position, distance, typeOf]
*/
INVASION_getCarrierInfo = {
    params ["_carrier"];
    
    private _pos = getPos _carrier;
    private _distance = (getMarkerPos INVASION_primaryBeach) distance2D _carrier;
    private _type = typeOf _carrier;
    
    [_carrier, _pos, _distance, _type]
};

/*
    Function: INVASION_createDebugMarkers
    Description: Creates map markers for all found carriers
*/
INVASION_createDebugMarkers = {
    // Clear existing markers
    {
        deleteMarker _x;
    } forEach INVASION_debugMarkers;
    INVASION_debugMarkers = [];
    
    // Create new markers for each carrier
    {
        private _markerName = format ["invasion_carrier_%1", _forEachIndex];
        private _marker = createMarker [_markerName, getPos _x];
        _marker setMarkerType "b_naval";
        _marker setMarkerSize [1, 1];
        _marker setMarkerColor "ColorBlue";
        _marker setMarkerText format ["Carrier %1 (%2m from beach)", _forEachIndex + 1, round ((getMarkerPos INVASION_primaryBeach) distance2D _x)];
        
        INVASION_debugMarkers pushBack _markerName;
        
        if (INVASION_debugEnabled) then {
            systemChat format ["[INVASION] Created debug marker for carrier %1", _forEachIndex + 1];
        };
    } forEach INVASION_carriers;
};

/*
    Function: INVASION_showCarrierInfo
    Description: Displays detailed information about all carriers
*/
INVASION_showCarrierInfo = {
    systemChat "=== INVASION CARRIER REPORT ===";
    
    if (count INVASION_carriers == 0) then {
        systemChat "[INVASION] No carriers found on the map!";
        systemChat "[INVASION] Make sure you have placed Land_EF_LPD_base objects in the editor.";
    } else {
        {
            private _info = [_x] call INVASION_getCarrierInfo;
            _info params ["_carrier", "_pos", "_distance", "_type"];
            
            systemChat format ["[INVASION] Carrier %1:", _forEachIndex + 1];
            systemChat format ["  Type: %1", _type];
            systemChat format ["  Position: [%1, %2, %3]", _pos select 0, _pos select 1, _pos select 2];
            systemChat format ["  Distance from beach: %1 meters", round _distance];
            systemChat format ["  Object ID: %1", _carrier];
            systemChat "---";
        } forEach INVASION_carriers;
        
        systemChat format ["[INVASION] Total carriers available for invasion: %1", count INVASION_carriers];
    };
    
    systemChat "=== END REPORT ===";
};

/*
    Function: INVASION_updateDistances
    Description: Updates carrier distances and marker texts (useful for continuous monitoring)
*/
INVASION_updateDistances = {
    {
        private _distance = (getMarkerPos INVASION_primaryBeach) distance2D _x;
        private _markerName = format ["invasion_carrier_%1", _forEachIndex];
        _markerName setMarkerText format ["Carrier %1 (%2m from beach)", _forEachIndex + 1, round _distance];
    } forEach INVASION_carriers;
};

/*
    Function: INVASION_getPlayerSideSpawnPos
    Description: Calculates spawn positions on the side of the carrier facing the selected beach
    Parameters: _carrier - The carrier object, _distance - Distance from carrier to spawn
    Returns: Array of spawn positions
*/
INVASION_getPlayerSideSpawnPos = {
    params ["_carrier", "_distance"];
    
    private _carrierPos = getPos _carrier;
    private _playerPos = getMarkerPos INVASION_primaryBeach;
    
    // Calculate direction from carrier to player
    private _dirToPlayer = _carrierPos getDir _playerPos;
    
    // Create spawn positions spread in an arc on player's side
    private _spawnPositions = [];
    private _baseAngles = [-30, -10, 10, 30]; // Spread positions in 60-degree arc
    
    {
        private _spawnAngle = _dirToPlayer + _x;
        private _spawnPos = _carrierPos getPos [_distance, _spawnAngle];
        
        // Ensure spawn position is over water (set Z to 0)
        _spawnPos set [2, 0];
        _spawnPositions pushBack _spawnPos;
        
        if (INVASION_debugEnabled) then {
            systemChat format ["[INVASION] Calculated spawn position %1: %2 (angle: %3°)", _forEachIndex + 1, _spawnPos, _spawnAngle];
        };
    } forEach _baseAngles;
    
    _spawnPositions
};

/*
    Function: INVASION_createNATOSquad
    Description: Creates a NATO infantry squad
    Parameters: _spawnPos - Position to spawn the squad
    Returns: Group object
*/
INVASION_createNATOSquad = {
    params ["_spawnPos", ["_squadSize", 8, [0]]];

    private _group = createGroup [west, true];
    private _unitTypes = [
        "EF_B_Marine_SL_Wdl",
        "EF_B_Marine_Medic_Wdl",
        "EF_B_Marine_AR_Wdl",
        "EF_B_Marine_AT_Wdl",
        "EF_B_Marine_Mark_Wdl",
        "EF_B_Marine_LAT_Wdl",
        "EF_B_Marine_AR_Wdl",
        "EF_B_Marine_AT_Wdl"
    ];

    private _countToSpawn = (_squadSize min count _unitTypes) max 1;
    for "_i" from 0 to (_countToSpawn - 1) do {
        private _unit = _group createUnit [_unitTypes select _i, _spawnPos, [], 0, "NONE"];
        _unit setSkill ["aimingAccuracy", 0.3 + random 0.4];
        _unit setSkill ["spotDistance", 0.4 + random 0.3];
        _unit setSkill ["spotTime", 0.3 + random 0.3];
        _unit setSkill ["courage", 0.6 + random 0.4];
        INVASION_spawnedUnits pushBack _unit;
    };

    if (INVASION_debugEnabled) then {
        systemChat format ["[INVASION] Created Marine squad with %1 units at %2", count units _group, _spawnPos];
    };

    _group
};

/*
    Function: INVASION_spawnBoatWithSquad
    Description: Spawns a boat with a NATO squad and gives them waypoints to the selected beach
    Parameters: _spawnPos - Position to spawn the boat
    Returns: Array [vehicle, group]
*/
INVASION_spawnBoatWithSquad = {
    params ["_spawnPos", ["_squadSize", 8, [0]]];

    private _boat = createVehicle ["B_Boat_Armed_01_minigun_F", _spawnPos, [], 0, "CAN_COLLIDE"];
    _boat setDir (getPos _boat getDir (getMarkerPos INVASION_primaryBeach));
    INVASION_spawnedVehicles pushBack _boat;

    private _group = [_spawnPos, _squadSize] call INVASION_createNATOSquad;
    private _infantry = +units _group;

    private _driver = _group createUnit ["B_crew_F", _spawnPos, [], 0, "NONE"];
    private _gunner = _group createUnit ["B_crew_F", _spawnPos, [], 0, "NONE"];

    _driver assignAsDriver _boat;
    _driver moveInDriver _boat;
    _gunner assignAsGunner _boat;
    _gunner moveInGunner _boat;

    private _crew = [_driver, _gunner];
    INVASION_spawnedUnits append _crew;

    {
        if (alive _x) then {
            _x assignAsCargo _boat;
            _x moveInCargo _boat;
        };
    } forEach _infantry;
    
    private _beachPos = getMarkerPos INVASION_primaryBeach;
    
    // Create waypoint to nearest beach (for boat to reach shore)
    private _shoreDistance = 50; // Distance from beach marker where boat should stop
    private _randomDistance = 20 + random 30; // 20-50 meters from beach center
    private _randomAngle = random 360;
    private _randomBeachPos = _beachPos getPos [_randomDistance, _randomAngle];
    private _unloadPos = _randomBeachPos getPos [_shoreDistance, _randomBeachPos getDir _spawnPos];
    
    // First waypoint: approach the beach without automatically disembarking
    private _wp1 = _group addWaypoint [_unloadPos, 0];
    _wp1 setWaypointType "MOVE";
    _wp1 setWaypointSpeed "FULL";
    _wp1 setWaypointBehaviour "COMBAT";
    _wp1 setWaypointFormation "WEDGE";
    _wp1 setWaypointCompletionRadius 10;
    
    // Second waypoint: Infantry move to beach marker center after getting out
    private _wp2 = _group addWaypoint [_beachPos, 0];
    _wp2 setWaypointType "MOVE";
    _wp2 setWaypointSpeed "FULL";
    _wp2 setWaypointBehaviour "COMBAT";
    _wp2 setWaypointFormation "WEDGE";
    _wp2 setWaypointCompletionRadius 5;
    
    [_boat, _group, _wp2] spawn {
        params ["_boat", "_group", "_beachWaypoint"];

        private _bounds = boundingBoxReal _boat;
        private _min = _bounds select 0;
        private _max = _bounds select 1;
        private _landPos = [];
        waitUntil {
            sleep 1;
            if (!isNull _boat && {alive _boat} && {!isNull _group}) then {
                {
                    private _point = _boat modelToWorld _x;
                    if (!surfaceIsWater _point) exitWith { _landPos = _point; };
                } forEach [
                    [0, 0, 0],
                    [0, _max select 1, 0],
                    [0, _min select 1, 0],
                    [_min select 0, 0, 0],
                    [_max select 0, 0, 0],
                    [_min select 0, _max select 1, 0],
                    [_max select 0, _max select 1, 0],
                    [_min select 0, _min select 1, 0],
                    [_max select 0, _min select 1, 0]
                ];
            };
            isNull _boat || {!alive _boat} || {isNull _group} || {count _landPos > 0}
        };
        if (isNull _boat || {!alive _boat} || {isNull _group}) exitWith {};

        {
            if (alive _x && vehicle _x == _boat) then {
                unassignVehicle _x;
                [_x] orderGetIn false;
                moveOut _x;
                _x setPosATL [_landPos select 0, _landPos select 1, 0.1];
            };
        } forEach (units _group);

        _group setCurrentWaypoint _beachWaypoint;
        systemChat "[INVASION] Boat reached land; squad disembarked.";
    };
    
    if (INVASION_debugEnabled) then {
        systemChat format ["[INVASION] Spawned boat %1 with squad at %2", typeOf _boat, _spawnPos];
    };
    
    [_boat, _infantry, _crew]
};

/*
    Function: INVASION_spawnAPC
    Description: Spawns an APC and gives it a waypoint to the selected beach
    Parameters: _spawnPos - Position to spawn the APC
    Returns: Array [vehicle, crew]
*/
INVASION_spawnAPC = {
    params ["_spawnPos"];
    private _landPos = _spawnPos findEmptyPosition [100, 500, "B_APC_Wheeled_01_cannon_F"];
    if (count _landPos == 0) then {
        for "_i" from 0 to 5 do {
            private _testPos = _spawnPos getPos [200 + (random 200), random 360];
            private _testLandPos = _testPos findEmptyPosition [50, 150, "B_APC_Wheeled_01_cannon_F"];
            if (count _testLandPos > 0) exitWith { _landPos = _testLandPos; };
        };
        if (count _landPos == 0) then { _landPos = _spawnPos getPos [300, random 360]; };
    };

    private _apc = createVehicle ["B_APC_Wheeled_01_cannon_F", _landPos, [], 0, "NONE"];
    _apc setDir (getPos _apc getDir (getMarkerPos INVASION_primaryBeach));
    INVASION_spawnedVehicles pushBack _apc;

    private _group = createGroup [west, true];
    private _driver = _group createUnit ["B_crew_F", _landPos, [], 0, "NONE"];
    private _gunner = _group createUnit ["B_crew_F", _landPos, [], 0, "NONE"];
    private _commander = _group createUnit ["B_crew_F", _landPos, [], 0, "NONE"];
    private _crew = [_driver, _gunner, _commander];

    _driver assignAsDriver _apc; _driver moveInDriver _apc;
    _gunner assignAsGunner _apc; _gunner moveInGunner _apc;
    _commander assignAsCommander _apc; _commander moveInCommander _apc;
    INVASION_spawnedUnits append _crew;

    private _beachPos = getMarkerPos INVASION_primaryBeach;

    private _wp = _group addWaypoint [_beachPos, 0];
    _wp setWaypointType "MOVE";
    _wp setWaypointSpeed "FULL";
    _wp setWaypointBehaviour "CARELESS";
    _wp setWaypointCombatMode "RED";
    _wp setWaypointCompletionRadius 100;

    [_apc, _crew]
};

/*
    Function: INVASION_spawnAAV
    Description: Spawns an AAV and gives it a waypoint to the beach
    Parameters: _spawnPos - Position to spawn the AAV
    Returns: Array [vehicle, crew]
*/
INVASION_spawnAAV = {
    params ["_spawnPos"];

    private _landPos = _spawnPos findEmptyPosition [75, 300, "EF_B_AAV9_50mm_MJTF_Wdl"];
    if (count _landPos == 0) then { _landPos = _spawnPos getPos [150, random 360]; };

    private _aav = createVehicle ["EF_B_AAV9_50mm_MJTF_Wdl", _landPos, [], 0, "CAN_COLLIDE"];
    _aav setDir (getPos _aav getDir (getMarkerPos INVASION_primaryBeach));
    INVASION_spawnedVehicles pushBack _aav;

    private _group = createGroup [west, true];
    private _driver = _group createUnit ["B_crew_F", _landPos, [], 0, "NONE"];
    private _gunner = _group createUnit ["B_crew_F", _landPos, [], 0, "NONE"];
    private _commander = _group createUnit ["B_crew_F", _landPos, [], 0, "NONE"];
    private _crew = [_driver, _gunner, _commander];

    _driver assignAsDriver _aav; _driver moveInDriver _aav;
    _gunner assignAsGunner _aav; _gunner moveInGunner _aav;
    _commander assignAsCommander _aav; _commander moveInCommander _aav;
    INVASION_spawnedUnits append _crew;

    private _beachPos = getMarkerPos INVASION_primaryBeach;

    private _wp = _group addWaypoint [_beachPos, 0];
    _wp setWaypointType "MOVE";
    _wp setWaypointSpeed "FULL";
    _wp setWaypointBehaviour "CARELESS";
    _wp setWaypointCombatMode "RED";
    _wp setWaypointCompletionRadius 100;

    [_aav, _crew]
};

/*
    Function: INVASION_launchInvasion
    Description: Launches the amphibious invasion from all carriers
*/
INVASION_launchInvasion = {
    if ((missionNamespace getVariable ["INVASION_activeOperationId", ""]) == "") exitWith { false };
    if (count INVASION_carriers == 0) exitWith {
        systemChat "[INVASION] ERROR: No carriers found! Cannot launch invasion.";
        false
    };

    private _boatRecords = [];
    private _apcRecords = [];
    private _aavRecords = [];

    systemChat "[INVASION] Launching amphibious invasion wave!";

    {
        private _carrier = _x;
        private _spawnDistance = 300;
        private _spawnPositions = [_carrier, _spawnDistance] call INVASION_getPlayerSideSpawnPos;

        private _boatSizes = [8, 8, 8];

        {
            private _index = _forEachIndex;
            if (_index < count _spawnPositions) then {
                private _record = [_spawnPositions select _index, _x] call INVASION_spawnBoatWithSquad;
                _boatRecords pushBack _record;
                systemChat format ["[INVASION] Landing boat %1 deployed with %2 marines", _index + 1, _x];
            };
        } forEach _boatSizes;

        if (count _spawnPositions > 0) then {
            private _carrierPos = getPos _carrier;
            private _apcAngle = (_carrierPos getDir (getMarkerPos INVASION_primaryBeach)) + 90;
            private _apcPos = _carrierPos getPos [150, _apcAngle];

            private _apcRecord = [_apcPos getPos [25, random 360]] call INVASION_spawnAPC;
            _apcRecords pushBack _apcRecord;
        };

        for "_i" from 1 to 2 do {
            private _carrierPos = getPos _carrier;
            private _angle = (_carrierPos getDir (getMarkerPos INVASION_primaryBeach)) + (-60 + ((_i - 1) * 180));
            private _aavPos = _carrierPos getPos [180, _angle];
            private _aavRecord = [_aavPos] call INVASION_spawnAAV;
            _aavRecords pushBack _aavRecord;
        };

    } forEach INVASION_carriers;

    INVASION_waveHistory pushBack [_boatRecords, _apcRecords, _aavRecords];
    systemChat format ["[INVASION] Wave complete: %1 boats, %2 APCs, %3 AAVs deployed.", count _boatRecords, count _apcRecords, count _aavRecords];
    true
};

/*
    Function: INVASION_clearInvasion
    Description: Cleans up all spawned invasion units and vehicles
*/
INVASION_clearInvasion = {
    systemChat "[INVASION] Clearing invasion forces...";
    
    // Delete all spawned vehicles
    {
        if (!isNull _x) then {
            deleteVehicle _x;
        };
    } forEach INVASION_spawnedVehicles;
    
    // Delete all spawned units
    {
        if (!isNull _x) then {
            deleteVehicle _x;
        };
    } forEach INVASION_spawnedUnits;
    
    INVASION_spawnedVehicles = [];
    INVASION_spawnedUnits = [];
    
    systemChat format "[INVASION] Invasion forces cleared!";
};

/*
    Main Execution
*/
systemChat "[INVASION] Initializing amphibious invasion system...";

// Find all carriers on the map
INVASION_carriers = call INVASION_findCarriers;

// Create debug markers if debug is enabled
if (INVASION_debugEnabled) then {
    call INVASION_createDebugMarkers;
};

// Show initial carrier information
call INVASION_showCarrierInfo;

// Set up periodic distance updates (every 5 seconds)
if (INVASION_debugEnabled) then {
    [_operationId] spawn {
        params ["_operationId"];
        while {(missionNamespace getVariable ["INVASION_activeOperationId", ""]) == _operationId} do {
            sleep 5;
            call INVASION_updateDistances;
        };
    };
    
    systemChat "[INVASION] Debug mode active - carrier distances will update every 5 seconds.";
    systemChat "[INVASION] Use 'call INVASION_showCarrierInfo' to display detailed carrier information.";
    systemChat "[INVASION] Use 'call INVASION_createDebugMarkers' to refresh debug markers.";
    systemChat "[INVASION] Use 'call INVASION_launchInvasion' to start the amphibious assault!";
    systemChat "[INVASION] Use 'call INVASION_clearInvasion' to clear all invasion forces.";
};

systemChat "[INVASION] Carrier detection system initialized successfully!";

// Auto-launch invasion after initialization
if (count INVASION_carriers > 0) then {
    systemChat "[INVASION] Auto-launching invasion in 3 seconds...";
    [_operationId] spawn {
        params ["_operationId"];
        sleep 3;
        if ((missionNamespace getVariable ["INVASION_activeOperationId", ""]) == _operationId) then {
            call INVASION_launchInvasion;
        };
    };
} else {
    systemChat "[INVASION] No carriers found - invasion cannot be launched automatically.";
    systemChat "[INVASION] Place Land_EF_LPD_base objects in the editor and restart the mission.";
};

