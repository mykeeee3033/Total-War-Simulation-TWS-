/*
    Invasion Air Support System - Integrated MIL_CAS
    Author: GitHub Copilot
    Date: 2026-01-25
    
    Description: Self-contained air support system with integrated MIL_CAS functionality
    for realistic A-10 airstrikes on player position.
*/

if (!isServer) exitWith { systemChat "[AIR] Run air support on the server."; };
if (isNil "CSAT_INVASION_primaryBeach" || {!(CSAT_INVASION_primaryBeach in allMapMarkers)}) exitWith {
    systemChat "[AIR] No selected beach. Run csat_invasion_overlord.sqf first.";
};
private _operationId = missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""];
if (_operationId == "") exitWith { systemChat "[AIR] No active invasion."; };

// Global variables for air support system
CSAT_INVASION_airDebugEnabled = true;

/*
    Function: CSAT_INVASION_milCAS
    Description: Integrated MIL_CAS functionality - creates logic and executes CAS
    Parameters: _position, _direction, _vehicle, _type
*/
CSAT_INVASION_milCAS = {
    params [
        "_position",
        "_direction", 
        ["_vehicle","O_Plane_CAS_02_dynamicLoadout_F"],
        ["_type",2]
    ];

    if (!isClass (configFile >> "CfgVehicles" >> _vehicle)) exitWith {
        diag_log format ["[CSAT AIR] Aircraft class unavailable: %1", _vehicle];
        false
    };

    private _spawnPos = _position getPos [2500, _direction + 180];
    _spawnPos set [2, 600];
    private _spawn = [_spawnPos, _direction, _vehicle, east] call BIS_fnc_spawnVehicle;
    _spawn params ["_aircraft", "_crew", "_group"];
    if (isNull _aircraft || {isNull _group} || {isNull driver _aircraft}) exitWith {
        diag_log "[CSAT AIR] CAS aircraft or pilot could not be created.";
        false
    };

    private _pilot = driver _aircraft;
    _aircraft setPosATL _spawnPos;
    _aircraft setVelocityModelSpace [0, 180, 0];
    _aircraft engineOn true;
    _aircraft flyInHeight 500;
    _group setBehaviour "COMBAT";
    _group setCombatMode "RED";
    private _attackWaypoint = _group addWaypoint [_position, 0];
    _attackWaypoint setWaypointType "SAD";
    _attackWaypoint setWaypointSpeed "FULL";
    _attackWaypoint setWaypointCombatMode "RED";
    _attackWaypoint setWaypointCompletionRadius 100;
    _group setCurrentWaypoint _attackWaypoint;

    private _targets = (nearestObjects [_position, ["Man", "Car", "Tank", "StaticWeapon", "Ship"], 100]) select {
        alive _x && {side _x == west}
    };
    if (count _targets > 0) then {
        private _target = _targets select 0;
        _pilot reveal [_target, 4];
        _pilot doTarget _target;
        _pilot doFire _target;
    };
    diag_log format ["[CSAT AIR] %1 attacking %2; nearby targets: %3; magazines: %4", _vehicle, _position, count _targets, magazines _aircraft];
    [_aircraft, _crew, _pilot, _position, missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]] spawn {
        params ["_aircraft", "_crew", "_pilot", "_position", "_operationId"];
        private _deadline = time + 120;
        private _closestDistance = 1e10;
        private _completed = false;
        while {alive _aircraft && {alive _pilot} && {time < _deadline} && {!_completed}} do {
            private _distance = _aircraft distance2D _position;
            _closestDistance = _closestDistance min _distance;
            _completed = _closestDistance < 800 && {_distance > 1400} && {_distance > _closestDistance + 500};
            if (!_completed && {_distance < 2200} && {(missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) == _operationId}) then {
                private _targets = (nearestObjects [_position, ["Man", "Car", "Tank", "StaticWeapon", "Ship"], 200]) select {
                    alive _x && {side _x == west}
                };
                if (count _targets > 0) then {
                    private _target = _targets select 0;
                    _pilot reveal [_target, 4];
                    _pilot doTarget _target;
                    _pilot doFire _target;
                };
            };
            if (!_completed) then { sleep 3; };
        };
        private _playerAboard = !isNull _aircraft && {(crew _aircraft findIf {isPlayer _x}) >= 0};
        if (!_playerAboard) then {
            { if (!isNull _x && {!isPlayer _x}) then { deleteVehicle _x; }; } forEach _crew;
            if (!isNull _aircraft) then { deleteVehicle _aircraft; };
        };
    };
    true
};

/*
    Function: CSAT_INVASION_getRandomBeachPosition
    Description: Gets a random position within the beach_0 marker area
    Returns: Random position array or player position as fallback
*/
CSAT_INVASION_getRandomBeachPosition = {
    private _beachMarker = CSAT_INVASION_primaryBeach;
    private _markerPos = getMarkerPos _beachMarker;
    
    // Check if beach_0 marker exists
    if !(_beachMarker in allMapMarkers) exitWith { [] };
    
    // Get marker size and shape
    private _markerSize = getMarkerSize _beachMarker;
    private _markerShape = markerShape _beachMarker;
    
    private _randomPos = [];
    
    if (_markerShape == "RECTANGLE") then {
        // Generate random position within 400m radius of marker center (ignore marker size)
        private _angle = random 360;
        private _distance = random 400;
        _randomPos = _markerPos getPos [_distance, _angle];
    } else {
        // Generate random position within 400m radius of marker center (ignore marker size)
        private _angle = random 360;
        private _distance = random 400;
        _randomPos = _markerPos getPos [_distance, _angle];
    };
    
    if (CSAT_INVASION_airDebugEnabled) then {
        systemChat format ["[AIR] Random beach position generated: %1", _randomPos];
    };
    
    _randomPos
};

/*
    Function: CSAT_INVASION_detectOpforTargets
    Description: Scans the selected beach for BLUFOR targets.
    Returns: Array of BLUFOR target positions or empty array if none found
*/
CSAT_INVASION_detectOpforTargets = {
    private _beachMarker = CSAT_INVASION_primaryBeach;
    private _markerPos = getMarkerPos _beachMarker;
    private _opforTargets = [];
    
    // Check if beach_0 marker exists
    if !(_beachMarker in allMapMarkers) exitWith {
        systemChat "[AIR] Selected beach marker not found for target detection";
        []
    };
    
    // Get marker size for search radius
    private _markerSize = getMarkerSize _beachMarker;
    private _searchRadius = (_markerSize select 0) max (_markerSize select 1);
    
    // Find all units and vehicles in the area
    private _allUnits = _markerPos nearEntities [["Man", "Car", "Tank", "StaticWeapon", "Ship"], _searchRadius];
    
    // Filter for BLUFOR targets
    private _opforUnits = _allUnits select {
        side _x == west && 
        alive _x && 
        damage _x < 0.8
    };
    
    // Get positions of OPFOR targets
    {
        _opforTargets pushBack (getPos _x);
    } forEach _opforUnits;
    
    if (CSAT_INVASION_airDebugEnabled) then {
        systemChat format ["[AIR] BLUFOR targets detected in %1: %2", _beachMarker, count _opforTargets];
        if (count _opforTargets > 0) then {
            systemChat "[AIR] Priority targeting: BLUFOR forces";
        } else {
            systemChat "[AIR] No BLUFOR targets found, will use random targeting";
        };
    };
    
    _opforTargets
};

/*
    Function: CSAT_INVASION_getTargetPosition
    Description: Gets optimal target position - prioritizes BLUFOR, falls back to random
    Returns: Target position array
*/
CSAT_INVASION_getTargetPosition = {
    private _opforTargets = call CSAT_INVASION_detectOpforTargets;
    
    // If BLUFOR targets found, select one randomly
    if (count _opforTargets > 0) exitWith {
        private _targetPos = selectRandom _opforTargets;
        systemChat "[AIR] Targeting BLUFOR forces in beach area";
        _targetPos
    };
    
    // Fallback to random position in beach area
    systemChat "[AIR] No BLUFOR targets, using random beach targeting";
    call CSAT_INVASION_getRandomBeachPosition
};

/*
    Function: CSAT_INVASION_executeMilCAS
    Description: Executes Close Air Support using integrated MIL_CAS function
    Parameters: _targetPos - Position to attack, _direction - Approach direction
*/
CSAT_INVASION_executeMilCAS = {
    params ["_targetPos", ["_direction", 240]];
    
    // Create visual marker for the strike
    private _markerName = format ["csat_mil_cas_strike_%1", round(time)];
    private _marker = createMarkerLocal [_markerName, _targetPos];
    _marker setMarkerAlphaLocal 1;
    _marker setMarkerColorLocal "ColorRed";
    _marker setMarkerShapeLocal "ELLIPSE";
    _marker setMarkerBrushLocal "Solid";
    _marker setMarkerSizeLocal [100, 100];
    _marker setMarkerText "CSAT CAS INBOUND";
    
    if (CSAT_INVASION_airDebugEnabled) then {
        systemChat format ["[AIR] CSAT strike incoming at %1, approach: %2°", _targetPos, _direction];
    };
    
    // Execute integrated CAS function with the CSAT aircraft and mixed weapons
    private _launched = [_targetPos, _direction, "O_Plane_CAS_02_dynamicLoadout_F", 2] call CSAT_INVASION_milCAS;
    
    // Clean up marker after strike
    [_markerName] spawn {
        params ["_markerName"];
        sleep 25;
        deleteMarkerLocal _markerName;
    };
    
    if (_launched) then {
        systemChat "[AIR] CSAT aircraft ordered to attack.";
    } else {
        systemChat "[AIR] CSAT aircraft could not be launched; check the server RPT.";
    };
};

/*
    Main Air Support Execution - AUTO EXECUTE WITH INTELLIGENT TARGETING
*/
systemChat "[AIR] Initializing Integrated Air Support system...";
systemChat format ["[AIR] Target: BLUFOR priority near %1", CSAT_INVASION_primaryBeach];
systemChat "[AIR] Aircraft: CSAT CAS";
systemChat "[AIR] Ordnance: Guns & Missiles";

// Execute CSAT CAS on the selected target position automatically
systemChat format ["[AIR] Close Air Support inbound at %1...", CSAT_INVASION_primaryBeach];
CSAT_INVASION_airStrikeHandle = [_operationId] spawn {
    params ["_operationId"];
    for "_i" from 1 to 10 do {
        if ((missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) != _operationId) exitWith {};
        systemChat format ["[AIR] Strike %1/10 launching in 3 seconds...", _i];
        sleep 3;
        if ((missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) != _operationId) exitWith {};
        
        private _targetPos = call CSAT_INVASION_getTargetPosition;
        if (count _targetPos < 2) exitWith {
            systemChat "[AIR] Selected beach is unavailable; remaining strikes cancelled.";
        };
        private _randomHeading = random 360;  // Randomize approach direction
        [_targetPos, _randomHeading] call CSAT_INVASION_executeMilCAS;
        systemChat format ["[AIR] Strike %1/10 launched! Approach: %2°", _i, _randomHeading];
        
        if (_i < 10) then {
            sleep 30;
        };
    };
    
    if ((missionNamespace getVariable ["CSAT_INVASION_activeOperationId", ""]) == _operationId) then {
        systemChat "[AIR] Air support sequence finished.";
    };
};

systemChat format ["[AIR] Integrated Air Support system ACTIVE at %1!", CSAT_INVASION_primaryBeach];