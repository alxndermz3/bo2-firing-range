/*
    Aim Trainer - shared helpers, settings (dvars), assets, sounds.

    Every setting is an "at_*" dvar. GSC, the LUI menu and the in-game HUD
    menu all read and write the same dvars, so there is one source of truth.
*/
#include maps\mp\_utility;
#include common_scripts\utility;

// ------------------------------------------------------------------ math

at_min( a, b )
{
    if ( a < b )
        return a;
    return b;
}

at_max( a, b )
{
    if ( a > b )
        return a;
    return b;
}

at_abs( a )
{
    if ( a < 0 )
        return a * -1;
    return a;
}

at_clamp( v, lo, hi )
{
    if ( v < lo )
        return lo;
    if ( v > hi )
        return hi;
    return v;
}

at_round( v )
{
    if ( v < 0 )
        return int( v - 0.5 );
    return int( v + 0.5 );
}

// rounds to 1 / mult (mult 100 -> two decimals)
at_round_dp( v, mult )
{
    return at_round( v * mult ) / ( mult * 1.0 );
}

at_angle_diff( a, b )
{
    d = a - b;
    while ( d > 180 )
        d -= 360;
    while ( d < -180 )
        d += 360;
    return d;
}

at_flat( v )
{
    return ( v[0], v[1], 0 );
}

at_in_array( arr, item )
{
    for ( i = 0; i < arr.size; i++ )
    {
        if ( arr[i] == item )
            return true;
    }
    return false;
}

at_copy_array( arr )
{
    out = [];
    for ( i = 0; i < arr.size; i++ )
        out[out.size] = arr[i];
    return out;
}

// ground point under pos (in a spawn area: the area's ground search)
at_ground( pos )
{
    return scripts\mp\aimtrainer\_at_arena::ata_ground( pos );
}

// ------------------------------------------------------------------ dvars

at_def( name, value )
{
    level.at_dvar_names[level.at_dvar_names.size] = name;
    level.at_dvar_values[level.at_dvar_values.size] = value;
}

at_register_defaults()
{
    level.at_dvar_names = [];
    level.at_dvar_values = [];

    // run
    at_def( "at_duration", "1" );        // 0 = 30s, 1 = 60s, 2 = freeplay
    at_def( "at_countdown", "1" );

    // bots
    at_def( "at_bot_count", "1" );       // 1..10
    at_def( "at_bot_health", "2" );      // index into level.at_health_values (2 = 100)
    at_def( "at_bot_delay", "1" );       // seconds a killed bot stays gone
    at_def( "at_bot_zone", "1" );        // part of the spawn area: 0 close, 1 middle, 2 far

    // bot movement
    at_def( "at_bot_move", "1" );        // 0 linear, 1 random, 2 reactive, 3 free roam (whole spawn area), 4 static (random spots, standing still)
    at_def( "at_bot_speed", "190" );
    at_def( "at_bot_width", "320" );     // strafe length
    at_def( "at_bot_switch", "1" );      // direction changes: 0 rare, 1 normal, 2 often, 3 very often (ADAD)
    at_def( "at_bot_antimirror", "1" );  // counter-strafe: prefer moving against your strafe
    at_def( "at_bot_jump", "0" );        // off low medium high
    at_def( "at_bot_crouch", "0" );
    at_def( "at_bot_turn", "0" );        // 0 look at you, 1 look where they run

    // game settings
    at_def( "at_ammo", "1" );            // 0 off, 1 bottomless clip, 2 infinite reserve
    at_def( "at_handling", "0" );        // 0 standard, 1 competitive
    at_def( "at_hitmarker", "1" );
    at_def( "at_dmgnums", "1" );
    at_def( "at_sounds", "0" );          // 0 custom (mod sound bank), 1 stock
    at_def( "at_arena_markers", "0" );   // 0 zone markers only while the menu is open, 1 always
    at_def( "at_pause_timer", "1" );     // keep the gametype clock paused

    // feedback
    at_def( "at_killfeed", "1" );
    at_def( "at_stack", "1" );           // 0 off, 1 counter, 2 counter with red outline, 3 stacking score popup, 4 OEM+ (game score popup)
    at_def( "at_pace", "1" );            // PB pace bar during timed runs

    // personal bests per run length (0 30s, 1 60s, 2 freeplay) and bot health, plus
    // the best timed run's score once a second (PB pace)
    for ( h = 0; h < level.at_health_values.size; h++ )
    {
        at_def( "at_pb_bots" + h, "0" );    // older single best, read once below
        for ( d = 0; d < 3; d++ )
            at_def( "at_pb_" + d + "_" + h, "0" );
        for ( d = 0; d < 2; d++ )
            at_def( "at_pace_" + d + "_" + h, "" );
    }

    for ( i = 0; i < level.at_dvar_names.size; i++ )
    {
        if ( getdvar( level.at_dvar_names[i] ) == "" )
            setdvar( level.at_dvar_names[i], level.at_dvar_values[i] );
    }

    at_migrate_config();

    // the older best (one per health, from any length) becomes the 60 s best
    for ( h = 0; h < level.at_health_values.size; h++ )
    {
        old = getdvarint( "at_pb_bots" + h );
        if ( old > 0 && getdvarint( "at_pb_1_" + h ) == 0 )
            setdvar( "at_pb_1_" + h, "" + old );
    }
}

// settings saved by version 1 (orbs, tracking dummy) or 2 (gridshot, 1-tap / 100 health)
at_migrate_config()
{
    ver = getdvar( "at_cfg_ver" );
    if ( ver == "3" )
        return;

    // health was 0 one tap, 1 standard 100 (v1 also had 2 = 5000 HP dummy)
    old = getdvarint( "at_bot_health" );
    pb100 = getdvar( "at_pb_bots1" );
    pbdummy = getdvar( "at_pb_bots2" );
    if ( old == 1 )
        setdvar( "at_bot_health", "2" );
    else if ( old >= 2 )
        setdvar( "at_bot_health", "7" );
    setdvar( "at_pb_bots1", "0" );
    setdvar( "at_pb_bots2", pb100 );
    if ( ver == "2" || pbdummy == "" )
        setdvar( "at_pb_bots7", "0" );
    else
        setdvar( "at_pb_bots7", pbdummy );

    setdvar( "at_cfg_ver", "3" );
}

at_reset_defaults()
{
    for ( i = 0; i < level.at_dvar_names.size; i++ )
    {
        name = level.at_dvar_names[i];
        if ( getsubstr( name, 0, 6 ) == "at_pb_" || getsubstr( name, 0, 6 ) == "at_pac" )
            continue;
        setdvar( name, level.at_dvar_values[i] );
    }
}

at_bot_count()
{
    return at_clamp( getdvarint( "at_bot_count" ), 1, 10 );
}

at_health_index()
{
    return at_clamp( getdvarint( "at_bot_health" ), 0, level.at_health_values.size - 1 );
}

// 0 = unlimited
at_health_value()
{
    return level.at_health_values[at_health_index()];
}

// ------------------------------------------------------------------ tables

at_init_tables()
{
    level.at_bot_weapon = "an94_mp";

    // bot health choices (at_bot_health is the index); 0 means unlimited
    level.at_health_values = [];
    level.at_health_labels = [];
    at_add_health( 1, "1 HP" );
    at_add_health( 50, "50 HP" );
    at_add_health( 100, "100 HP" );
    at_add_health( 250, "250 HP" );
    at_add_health( 500, "500 HP" );
    at_add_health( 750, "750 HP" );
    at_add_health( 1000, "1000 HP" );
    at_add_health( 0, "UNLIMITED" );

}

at_add_health( value, label )
{
    level.at_health_values[level.at_health_values.size] = value;
    level.at_health_labels[level.at_health_labels.size] = label;
}

// ------------------------------------------------------------------ assets

at_precache()
{
    precachemodel( "tag_origin" );
    precacheshader( "white" );
    precacheshader( "damage_feedback" );
    precachestring( &"MP_PLUS" );
    precachestring( &"" );

    level.at_fx = [];
    level.at_fx["glow_red"] = loadfx( "misc/fx_equip_tac_insert_light_red" );
    level.at_fx["glow_green"] = loadfx( "misc/fx_equip_tac_insert_light_grn" );
    level.at_fx["pop"] = loadfx( "misc/fx_equip_tac_insert_exp" );
    level.at_fx["laser"] = loadfx( "weapon/remote_mortar/fx_rmt_mortar_laser_loop" );

    // custom spawn point marker: the tactical insertion, lying where the bot will stand
    precachemodel( "t6_wpn_tac_insert_world" );
}

// ------------------------------------------------------------------ sounds

// key: pop hit kill start end tick
at_snd( key )
{
    if ( getdvarint( "at_sounds" ) == 0 )
    {
        self playlocalsound( "at_" + key );
        return;
    }
    switch ( key )
    {
        case "pop":
        case "hit":
            self playlocalsound( "mpl_hit_alert" );
            break;
        case "kill":
        case "tick":
            self playlocalsound( "mpl_hit_alert_low" );
            break;
        case "start":
            self playlocalsound( "uin_gamble_perk" );
            break;
        case "end":
            self playlocalsound( "mpl_turret_alert" );
            break;
    }
}

// ------------------------------------------------------------------ players

at_is_bot()
{
    if ( isdefined( self.at_is_bot ) && self.at_is_bot )
        return true;
    if ( isdefined( self.pers ) && isdefined( self.pers["isBot"] ) && self.pers["isBot"] )
        return true;
    return false;
}

at_run_name()
{
    return "STRAFING BOTS - " + level.at_health_labels[at_health_index()];
}

at_lui_present()
{
    return getdvar( "at_lui" ) != "";
}
