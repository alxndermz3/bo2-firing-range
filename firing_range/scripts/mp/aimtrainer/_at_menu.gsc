/*
    Aim Trainer - HUD quick menu (works without the LUI menu).
    Changes apply live: the zone markers, lanes and bots move as you edit.

    Open/close: Aim + Melee      Close: Lethal
    Aim / Fire: up / down        Use / Melee: change value (+ / -), Use runs actions
    Jump: next page

    Edits the same at_* dvars as the LUI menu.
*/
#include maps\mp\_utility;
#include common_scripts\utility;
#include maps\mp\gametypes\_hud_util;
#include scripts\mp\aimtrainer\_at_util;

atm_items()
{
    if ( isdefined( level.at_menu_pages ) )
        return;
    level.at_menu_pages = [];
    level.at_menu_items = [];

    p = atm_page( "RUN" );
    atm_action( p, "Start / Restart", "start" );
    atm_action( p, "Stop run", "stop" );
    atm_enum( p, "Duration", "at_duration", "30 s|60 s|Freeplay" );
    atm_enum( p, "Countdown (3 s)", "at_countdown", "Off|On" );

    p = atm_page( "BOTS" );
    atm_num( p, "Bots", "at_bot_count", 1, 10, 1, false );
    atm_enum( p, "Health", "at_bot_health", "1|50|100|250|500|750|1000|Unlimited" );
    atm_num( p, "Respawn delay (s)", "at_bot_delay", 0, 5, 0.25, true );
    atm_enum( p, "Spawn distance", "at_bot_zone", "Close|Middle|Far" );

    p = atm_page( "MOVEMENT" );
    atm_enum( p, "Style", "at_bot_move", "Linear|Random|Reactive|Free roam|Static" );
    atm_num( p, "Speed", "at_bot_speed", 60, 320, 10, false );
    atm_num( p, "Strafe length", "at_bot_width", 64, 800, 16, false );
    atm_enum( p, "Direction changes", "at_bot_switch", "Rare|Normal|Often|Very often" );
    atm_enum( p, "Counter-strafe", "at_bot_antimirror", "Off|On" );
    atm_enum( p, "Jumping", "at_bot_jump", "Off|Low|Medium|High" );
    atm_enum( p, "Crouching", "at_bot_crouch", "Off|On" );
    atm_enum( p, "Bots look at", "at_bot_turn", "You|Where they run" );

    p = atm_page( "SETTINGS" );
    atm_enum( p, "Ammo", "at_ammo", "Normal|Bottomless clip|Infinite reserve" );
    atm_enum( p, "Handling", "at_handling", "Standard|Competitive" );
    atm_enum( p, "Hitmarker", "at_hitmarker", "Off|On" );
    atm_enum( p, "Damage numbers", "at_dmgnums", "Off|On" );
    atm_enum( p, "Sounds", "at_sounds", "Custom|Stock" );
    atm_enum( p, "Kill feed", "at_killfeed", "Off|On" );
    atm_enum( p, "Stack counter", "at_stack", "Off|Counter|Counter + red outline|Score popup|OEM+" );
    atm_enum( p, "PB pace bar", "at_pace", "Off|On" );
    atm_enum( p, "Zone markers", "at_arena_markers", "Menu only|Always" );
    atm_action( p, "Reset all settings", "defaults" );
}

atm_page( name )
{
    i = level.at_menu_pages.size;
    level.at_menu_pages[i] = name;
    level.at_menu_items[i] = [];
    return i;
}

atm_add( page, item )
{
    level.at_menu_items[page][level.at_menu_items[page].size] = item;
}

atm_enum( page, label, dvar, choices )
{
    it = spawnstruct();
    it.kind = "enum";
    it.label = label;
    it.dvar = dvar;
    it.choices = strtok( choices, "|" );
    atm_add( page, it );
}

atm_num( page, label, dvar, lo, hi, step, isfloat )
{
    it = spawnstruct();
    it.kind = "num";
    it.label = label;
    it.dvar = dvar;
    it.lo = lo;
    it.hi = hi;
    it.step = step;
    it.isfloat = isfloat;
    atm_add( page, it );
}

atm_action( page, label, cmd )
{
    it = spawnstruct();
    it.kind = "action";
    it.label = label;
    it.cmd = cmd;
    atm_add( page, it );
}

// ------------------------------------------------------------------ open / loop

atm_open()
{
    self endon( "disconnect" );
    if ( self.at.menu_open )
        return;
    atm_items();
    self.at.menu_open = true;
    self.at.editor = true;
    self.at.menu_cmd = "";
    self.at.menu_changed = false;
    self freezecontrols( true );
    self disableweapons();

    page = self.at.menu_page;
    cursor = 0;
    self atm_build( page );
    self atm_cursor( cursor );

    // wait for the open combo to be released
    while ( self adsbuttonpressed() || self meleebuttonpressed() )
        wait 0.05;

    for ( ;; )
    {
        wait 0.05;
        if ( !isalive( self ) )
            break;
        if ( self fragbuttonpressed() || ( self adsbuttonpressed() && self meleebuttonpressed() ) )
            break;

        items = level.at_menu_items[page];
        if ( self jumpbuttonpressed() )
        {
            page = ( page + 1 ) % level.at_menu_pages.size;
            self.at.menu_page = page;
            cursor = 0;
            self atm_build( page );
            self atm_cursor( cursor );
            wait 0.25;
            continue;
        }
        if ( self adsbuttonpressed() )
        {
            cursor--;
            if ( cursor < 0 )
                cursor = items.size - 1;
            self atm_cursor( cursor );
            wait 0.13;
            continue;
        }
        if ( self attackbuttonpressed() )
        {
            cursor = ( cursor + 1 ) % items.size;
            self atm_cursor( cursor );
            wait 0.13;
            continue;
        }
        if ( self usebuttonpressed() )
        {
            if ( items[cursor].kind == "action" )
            {
                self.at.menu_cmd = items[cursor].cmd;
                break;
            }
            self atm_change( items[cursor], 1 );
            self atm_draw_value( cursor );
            wait 0.16;
            continue;
        }
        if ( self meleebuttonpressed() )
        {
            self atm_change( items[cursor], -1 );
            self atm_draw_value( cursor );
            wait 0.16;
            continue;
        }
    }

    self atm_destroy();
    self enableweapons();
    self freezecontrols( false );
    self.at.menu_open = false;
    self.at.editor = false;

    // let the closing button be released before acting
    wait 0.2;
    cmd = self.at.menu_cmd;
    self.at.menu_cmd = "";
    changed = self.at.menu_changed;
    self.at.menu_changed = false;

    // arena, grid and bots followed every change live while the menu was open
    if ( changed )
        self scripts\mp\aimtrainer_main::at_apply_settings();
    if ( cmd != "" )
        self thread scripts\mp\aimtrainer_main::at_handle_command( cmd );
}

atm_change( it, delta )
{
    self.at.menu_changed = true;
    if ( it.kind == "enum" )
    {
        v = getdvarint( it.dvar ) + delta;
        if ( v < 0 )
            v = it.choices.size - 1;
        if ( v >= it.choices.size )
            v = 0;
        setdvar( it.dvar, "" + v );
        return;
    }
    if ( it.kind == "num" )
    {
        if ( it.isfloat )
            v = getdvarfloat( it.dvar ) + delta * it.step;
        else
            v = getdvarint( it.dvar ) + delta * it.step;
        v = at_clamp( v, it.lo, it.hi );
        if ( it.isfloat )
            v = at_round_dp( v, 100 );
        setdvar( it.dvar, "" + v );
    }
}

// ------------------------------------------------------------------ drawing

atm_build( page )
{
    self atm_destroy();
    items = level.at_menu_items[page];
    m = spawnstruct();
    top = -165;

    m.bg = self createicon( "white", 330, 400 );
    m.bg setpoint( "LEFT", "LEFT", 16, 0 );
    m.bg.color = ( 0.02, 0.04, 0.07 );
    m.bg.alpha = 0.85;
    m.bg.sort = 20;

    m.title = self createfontstring( "objective", 1.4 );
    m.title setpoint( "LEFT", "LEFT", 28, top - 22 );
    m.title settext( "WARM UP  /  " + level.at_menu_pages[page] );
    m.title.color = ( 0.35, 0.9, 1 );
    m.title.sort = 22;

    m.cursor = self createicon( "white", 322, 19 );
    m.cursor setpoint( "LEFT", "LEFT", 20, top );
    m.cursor.color = ( 0.35, 0.9, 1 );
    m.cursor.alpha = 0.22;
    m.cursor.sort = 21;

    m.labels = [];
    m.values = [];
    for ( i = 0; i < items.size; i++ )
    {
        y = top + i * 22;
        l = self createfontstring( "default", 1.15 );
        l setpoint( "LEFT", "LEFT", 28, y );
        l settext( items[i].label );
        l.sort = 22;
        m.labels[i] = l;

        v = self createfontstring( "default", 1.15 );
        v setpoint( "RIGHT", "LEFT", 334, y );
        v.color = ( 0.35, 0.9, 1 );
        v.sort = 22;
        m.values[i] = v;
    }

    m.help = self createfontstring( "default", 1 );
    m.help setpoint( "LEFT", "LEFT", 28, 188 );
    m.help settext( "Aim/Fire: move   Use/Melee: change   Jump: page   Lethal: close" );
    m.help.alpha = 0.7;
    m.help.sort = 22;

    m.top = top;
    m.page = page;
    self.at.menu_hud = m;
    for ( i = 0; i < items.size; i++ )
        self atm_draw_value( i );
}

atm_draw_value( i )
{
    m = self.at.menu_hud;
    it = level.at_menu_items[m.page][i];
    v = m.values[i];
    if ( it.kind == "enum" )
        v settext( it.choices[at_clamp( getdvarint( it.dvar ), 0, it.choices.size - 1 )] );
    else if ( it.kind == "num" )
    {
        if ( it.isfloat )
            v setvalue( at_round_dp( getdvarfloat( it.dvar ), 100 ) );
        else
            v setvalue( getdvarint( it.dvar ) );
    }
    else
        v settext( ">" );
}

atm_cursor( i )
{
    m = self.at.menu_hud;
    m.cursor setpoint( "LEFT", "LEFT", 20, m.top + i * 22 );
}

atm_destroy()
{
    if ( !isdefined( self.at.menu_hud ) )
        return;
    m = self.at.menu_hud;
    m.bg destroy();
    m.title destroy();
    m.cursor destroy();
    m.help destroy();
    for ( i = 0; i < m.labels.size; i++ )
    {
        m.labels[i] destroy();
        m.values[i] destroy();
    }
    self.at.menu_hud = undefined;
}
