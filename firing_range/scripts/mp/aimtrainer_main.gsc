/*
    Aim Trainer for Plutonium T6 (Black Ops II multiplayer), built into the firing_range map mod.
    Entry script: Plutonium runs main() and init() of every script in scripts/mp.

    One drill: enemy bots strafing in the map's bot spawn area (Spawn_ empties of the
    collision FBX, written to aimtrainer/_at_areas.gsc by build_and_install.bat).
    Only runs on firing_range. You stay where the map puts you; the prematch countdown and
    the endless match come from firing_range_match.gsc; picking a class in the pause menu
    applies at once (aimtrainer/_at_settings.gsc).

    Controls:
      Pause menu > AIM TRAINER    full menu (LUI)
      Aim + Melee                 quick menu (HUD, mouse not needed)
      Hold Use 0.6 s              start / restart
*/
#include maps\mp\_utility;
#include common_scripts\utility;
#include scripts\mp\aimtrainer\_at_util;

main()
{
}

init()
{
    if ( getdvar( "mapname" ) != "firing_range" )
        return;
    at_init_tables();
    at_register_defaults();
    at_precache();
    precachemenu( "aimtrainer" );
    precachemenu( "aimtrainer_results" );

    level.at_bots = [];
    level.at_spawning_bot = false;
    // bots get real movement input (run animations) unless at_bot_input is 0
    level.at_bot_input = getdvar( "at_bot_input" ) != "0";
    scripts\mp\aimtrainer\_at_arena::ata_init_areas();

    // engine bot AI off: trainer bots are driven by script only (the old values are saved first,
    // the main lobby puts them back)
    scripts\mp\firing_range_match::fr_save_dvars();
    setdvar( "bot_AllowMovement", "0" );
    setdvar( "bot_PressAttackBtn", "0" );
    setdvar( "bot_PressMeleeBtn", "0" );
    setdvar( "bot_IgnoreHumans", "1" );

    level thread at_install_damage_hook();
    level thread at_keep_timer_paused();
    level thread at_on_player_connect();
}

// ------------------------------------------------------------------ hooks

at_install_damage_hook()
{
    while ( !isdefined( level.callbackplayerdamage ) )
        wait 0.05;
    level.at_orig_playerdamage = level.callbackplayerdamage;
    level.callbackplayerdamage = ::at_callback_playerdamage;
}

at_callback_playerdamage( einflictor, eattacker, idamage, idflags, smeansofdeath, sweapon, vpoint, vdir, shitloc, timeoffset, boneindex )
{
    // trainer bots never take engine damage: the trainer keeps its own health
    if ( isdefined( self.at_is_bot ) && self.at_is_bot )
    {
        if ( isdefined( eattacker ) && isplayer( eattacker ) && isdefined( eattacker.at ) && eattacker.at.live )
        {
            if ( !isdefined( self.at_owner ) || self.at_owner == eattacker )
                eattacker scripts\mp\aimtrainer\_at_bots::atb_on_damage( self, idamage, shitloc, vpoint );
        }
        return;
    }

    // trainer bots never hurt players
    if ( isdefined( eattacker ) && isdefined( eattacker.at_is_bot ) && eattacker.at_is_bot )
        return;

    if ( isdefined( level.at_orig_playerdamage ) )
        self [[ level.at_orig_playerdamage ]]( einflictor, eattacker, idamage, idflags, smeansofdeath, sweapon, vpoint, vdir, shitloc, timeoffset, boneindex );
}

at_keep_timer_paused()
{
    level endon( "game_ended" );
    level waittill_any_timeout( 60, "prematch_over" );
    wait 1;
    if ( getdvarint( "at_pause_timer" ) == 1 )
        maps\mp\gametypes\_globallogic_utils::pausetimer();
}

// ------------------------------------------------------------------ players

at_on_player_connect()
{
    for ( ;; )
    {
        level waittill( "connected", player );
        if ( level.at_spawning_bot )
        {
            player.at_is_bot = true;
            continue;
        }
        player thread at_player_init();
    }
}

at_player_init()
{
    self endon( "disconnect" );
    wait 0.1;
    if ( self at_is_bot() )
        return;

    self.at = spawnstruct();
    self.at.running = false;
    self.at.live = false;
    self.at.starting = false;
    self.at.resyncing = false;
    self.at.editor = false;
    self.at.menu_cmd = "";
    self.at.menu_changed = false;
    self.at.menu_open = false;
    self.at.menu_page = 0;
    self.at.welcomed = false;
    self.at.perks_set = false;
    self.at.markers = [];
    self.at.lanes = [];
    self.at.stats = spawnstruct();

    self thread at_menu_listener();
    self thread at_input_loop();
    self thread at_spawn_loop();
    self thread scripts\mp\aimtrainer\_at_settings::ats_fire_loop();
    self thread scripts\mp\aimtrainer\_at_settings::ats_class_watch();
    self thread scripts\mp\aimtrainer\_at_run::atr_live_editor();
}

at_spawn_loop()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        self waittill( "spawned_player" );
        // runs start from here (restart teleports back)
        self.at.spawn_pos = self.origin;
        self.at.spawn_ang = self getplayerangles();
        self thread at_on_spawn();
    }
}

at_on_spawn()
{
    self endon( "disconnect" );
    self endon( "spawned_player" );
    wait 0.1;
    self.at.perks_set = false;
    self scripts\mp\aimtrainer\_at_settings::ats_apply_handling();
    self scripts\mp\aimtrainer\_at_hud::athud_init();

    if ( !self.at.welcomed )
    {
        self.at.welcomed = true;
        wait 1;
        self iprintlnbold( "^5WARM UP ^7loaded" );
        if ( at_lui_present() )
            self iprintln( "Pause menu > ^5WARM UP^7 for the full menu" );
        else
            self iprintln( "^3LUI menu not loaded^7: using the HUD menu (see README)" );
        self iprintln( "^5Aim + Melee^7: quick menu   ^5Hold Use^7: start / restart" );
    }
}

// ------------------------------------------------------------------ commands

at_menu_listener()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        self waittill( "menuresponse", menu, response );
        if ( menu != "aimtrainer" )
            continue;
        self thread at_handle_command( response );
    }
}

at_handle_command( cmd )
{
    self endon( "disconnect" );
    switch ( cmd )
    {
        case "start":
        case "restart":
            self.at.editor = false;
            self thread scripts\mp\aimtrainer\_at_run::atr_start();
            break;
        case "stop":
            self scripts\mp\aimtrainer\_at_run::atr_stop( "stopped" );
            break;
        case "apply":
            self at_apply_settings();
            break;
        case "defaults":
            at_reset_defaults();
            self at_apply_settings();
            self iprintln( "Warm Up settings reset to defaults" );
            break;
        case "editor_on":
            self.at.editor = true;
            break;
        case "editor_off":
            self.at.editor = false;
            break;
    }
}

// after a menu closes: lanes and bots already followed the live editor
at_apply_settings()
{
    self scripts\mp\aimtrainer\_at_settings::ats_apply_handling();
}

// ------------------------------------------------------------------ keys

at_input_loop()
{
    self endon( "disconnect" );
    use_held = 0;
    for ( ;; )
    {
        wait 0.05;
        if ( !isalive( self ) || self.at.menu_open )
        {
            use_held = 0;
            continue;
        }

        if ( self adsbuttonpressed() && self meleebuttonpressed() )
        {
            self thread scripts\mp\aimtrainer\_at_menu::atm_open();
            wait 0.3;
            continue;
        }

        if ( self usebuttonpressed() )
        {
            use_held += 0.05;
            if ( use_held >= 0.6 )
            {
                use_held = -1000;
                self thread scripts\mp\aimtrainer\_at_run::atr_start();
            }
        }
        else
            use_held = 0;
    }
}
