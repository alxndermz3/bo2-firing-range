/*
    firing_range mod: match settings
    Plutonium runs main() and init() of every script in scripts/mp while the mod is loaded.
    - no prematch countdown (the "match begins in" timer), also after map_restart
    - sv_cheats 1 and the map's dvars
    - fog, tunable live from the console with the fr_fog dvar (see fr_fog_default below)
    - infinite game: no time limit, no score limit
    - class changes mid-game apply at once (no respawn): done by the Aim Trainer
      (scripts/mp/aimtrainer/_at_settings.gsc), which also puts its handling perks back
    - exposure 1..9 (fr_exposure, 5 = the map's own), set from the pause menu or the Aim Trainer
    - pause menu HUD ON/OFF (ui_mp/t6/hud/class.lua sends menu response "toggle_hud" to menu "firing_range")
    Only on firing_range, so other maps played with the mod loaded are left alone.
*/
#include maps\mp\_utility;
#include common_scripts\utility;

main()
{
    if ( getdvar( "mapname" ) != "firing_range" )
        return;
    // Swap the stock countdown for one without the wait. replaceFunc is Plutonium's own GSC function
    // replacement (its scripts\mp\ranked.gsc uses it too). main() runs before the gametype starts, so
    // this is in place on the first load and on every map_restart. Changing level.prematchperiod from
    // init() was too late after a map_restart: the player is still connected, so the stock countdown
    // starts its wait before init() runs.
    replacefunc( getfunction( "maps/mp/gametypes/_globallogic", "prematchperiod" ), ::fr_prematchperiod, -1 );
}

init()
{
    if ( getdvar( "mapname" ) != "firing_range" )
        return;
    fr_save_dvars();
    setdvar( "sv_cheats", "1" );
    if ( getdvar( "fr_exposure" ) == "" )
        setdvar( "fr_exposure", "5" );   // DEFAULT, so the pause menu's selector starts there
    fr_map_dvars();

    // Infinite game. _globallogic::updategametypedvars() re-reads both limits every second: the time limit
    // through level.gettimelimit, the score limit clamped to level.scorelimitmin..max. 0 = no limit.
    level.gettimelimit = ::fr_no_timelimit;
    level.scorelimitmin = 0;
    level.scorelimitmax = 0;

    precachemenu( "firing_range" );     // menu responses need the menu name known to the server
    level thread fr_on_connect();
    level thread fr_fog_watch();
}

// Engine dvars this map and the Warm Up change. Their values from before the map loaded are kept in
// fr_orig_<name> (once per session: fr_orig_saved 1), and the mod's main lobby / private lobby
// (ui/t6/mainlobby.lua FiringRange_RestoreDvars) put them back and clear the flag, so nothing carries
// over into other maps or after unloading the mod. Keep this list the same as the one in mainlobby.lua.
fr_changed_dvars()
{
    names = [];
    names[names.size] = "r_exposureTweak";
    names[names.size] = "r_exposureValue";
    names[names.size] = "sm_sunQuality";
    names[names.size] = "player_sustainAmmo";
    names[names.size] = "r_lightTweakSunLight";
    names[names.size] = "r_sky_intensity_factor0";
    names[names.size] = "bot_AllowMovement";
    names[names.size] = "bot_PressAttackBtn";
    names[names.size] = "bot_PressMeleeBtn";
    names[names.size] = "bot_IgnoreHumans";
    names[names.size] = "sv_cheats";
    return names;
}

fr_save_dvars()
{
    if ( getdvar( "fr_orig_saved" ) == "1" )
        return;     // already saved (map_restart, or a second load before the lobby restored them)
    names = fr_changed_dvars();
    for ( i = 0; i < names.size; i++ )
        setdvar( "fr_orig_" + names[i], getdvar( names[i] ) );
    setdvar( "fr_orig_saved", "1" );
}

// the map's own settings (cheats first: several of these are cheat-protected)
fr_map_dvars()
{
    setdvar( "sv_cheats", "1" );
    setdvar( "r_exposureTweak", "1" );
    setdvar( "r_exposureValue", "" + fr_exposure() );
    setdvar( "sm_sunQuality", "2" );
    setdvar( "player_sustainAmmo", "0" );   // off on every load (set it in the console to turn it on)
    setdvar( "r_lightTweakSunLight", "0.5" );
    setdvar( "r_sky_intensity_factor0", "0.1" );
}

// The stock client script clientscripts/mp/_load.csc sets r_exposureTweak 0 on every map load, and it
// runs on the player's side after init(). So the settings go in again once the player has spawned (and
// a second later in case the client was still loading). Only on the first spawn of each load, so changes
// made in the console during the match stay.
fr_dvars_on_spawn()
{
    self endon( "disconnect" );
    self waittill( "spawned_player" );
    fr_map_dvars();
    fr_apply_fog();
    wait 1;
    fr_map_dvars();
    fr_apply_fog();
}

// ---------------------------------------------------------------- fog
// The map's fog, set the way stock maps do it (setvolfog, as in their createart scripts).
// Change it live from the console:   set fr_fog "200 2500 1000 0 0.72 0.8 0.93 1 0.7"
// The 9 numbers:
//   start        distance (units) where the fog begins
//   half dist    distance past the start where the fog is half as thick as its maximum
//   half height  height above the base height where the fog thins to half (low = ground fog)
//   base height  height the fog is thickest at and below (the floor is about 0)
//   r g b        fog colour, 0..1
//   brightness   multiplies the colour (stock maps use 1 to 3)
//   opacity      the most the fog can cover, 0..1 (the sky gets this much fog too)
// set fr_fog "off" removes it. The value stays for the session, also across map_restart; put the
// numbers you like in fr_fog_default() to keep them for the next launch.
fr_fog_default()
{
    return "200 2500 1000 0 0.72 0.8 0.93 1 0.7";
}

// exposure picked in the menus: 1..9, 5 = the map's normal look (unset = 5)
fr_exposure()
{
    if ( getdvar( "fr_exposure" ) == "" )
        return 5;
    v = getdvarint( "fr_exposure" );
    if ( v < 1 )
        v = 1;
    if ( v > 9 )
        v = 9;
    return v;
}

fr_fog_watch()
{
    if ( getdvar( "fr_fog" ) == "" )
        setdvar( "fr_fog", fr_fog_default() );
    last = "";
    last_exposure = fr_exposure();
    for ( ;; )
    {
        value = getdvar( "fr_fog" );
        if ( value != last )
        {
            last = value;
            fr_apply_fog();
        }
        exposure = fr_exposure();
        if ( exposure != last_exposure )
        {
            last_exposure = exposure;
            setdvar( "r_exposureTweak", "1" );
            setdvar( "r_exposureValue", "" + exposure );
        }
        wait 0.25;
    }
}

fr_apply_fog()
{
    value = getdvar( "fr_fog" );
    if ( value == "" )
        value = fr_fog_default();
    if ( value == "off" || value == "0" )
    {
        setvolfog( 0, 1, 1, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0 );
        return;
    }
    v = strtok( value, " " );
    if ( v.size < 9 )
    {
        iprintln( "fr_fog needs 9 numbers: start halfdist halfheight baseheight r g b brightness opacity" );
        return;
    }
    f = [];
    for ( i = 0; i < 9; i++ )
        f[i] = float( v[i] );
    if ( f[1] < 1 )
        f[1] = 1;
    if ( f[2] < 1 )
        f[2] = 1;
    // sun colour = fog colour, so there is no extra glow toward the sun
    setvolfog( f[0], f[1], f[2], f[3], f[4], f[5], f[6], f[7], f[4], f[5], f[6], 1, 0, 0, 0, 0, 0, f[8] );
}

fr_no_timelimit()
{
    return 0;
}

fr_on_connect()
{
    // after a map_restart the player can already be in the game when this starts
    foreach ( player in level.players )
        player fr_start_player();
    for ( ;; )
    {
        level waittill( "connected", player );
        player fr_start_player();
    }
}

fr_start_player()
{
    if ( self istestclient() || isdefined( self.fr_started ) )
        return;
    self.fr_started = true;
    // the HUD choice survives map_restart through the dvar (which the pause menu label also reads)
    self.fr_hud_hidden = getdvarint( "fr_hud_hidden" ) == 1;
    self thread fr_menu_listener();
    self thread fr_hud_keeper();
    self thread fr_dvars_on_spawn();
}

fr_menu_listener()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        self waittill( "menuresponse", menu, response );
        if ( menu != "firing_range" )
            continue;
        if ( response == "toggle_hud" )
        {
            self.fr_hud_hidden = !self.fr_hud_hidden;
            setdvar( "fr_hud_hidden", self.fr_hud_hidden );
            if ( !self.fr_hud_hidden )
                self setclientuivisibilityflag( "hud_visible", 1 );
        }
    }
}

// HUD off: the stock scripts turn hud_visible back on (spawn, killcam end...), so keep it off. The pause
// menu, scoreboard and other menus are separate and still open; the crosshair is drawn by the engine.
fr_hud_keeper()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        if ( self.fr_hud_hidden )
            self setclientuivisibilityflag( "hud_visible", 0 );
        wait 0.2;
    }
}

// stock _globallogic::prematchperiod() with level.prematchperiod 0: no timer, controls unfrozen at once
fr_prematchperiod()
{
    setmatchflag( "hud_hardcore", level.hardcoremode );
    level endon( "game_ended" );
    level.prematchperiod = 0;
    maps\mp\gametypes\_globallogic::matchstarttimerskip();
    wait 0.05;
    level.inprematchperiod = 0;

    for ( index = 0; index < level.players.size; index++ )
    {
        level.players[index] freeze_player_controls( 0 );
        level.players[index] enableweapons();
    }

    maps\mp\gametypes\_wager::prematchperiod();
    println( "firing_range: prematch countdown skipped" );
}
