/*
    Aim Trainer - HUD: hitmarker, damage numbers, the run readout (timer,
    accuracy, kills: small text at the top, no panels), countdown, the stack
    counter (4 designs), the game's kill feed, the PB pace bar, and the scorecard used
    when the LUI results menu is not loaded.

    Text that changes every shot uses setvalue (numbers), never settext,
    so the game's localized string table cannot overflow.
*/
#include maps\mp\_utility;
#include common_scripts\utility;
#include maps\mp\gametypes\_hud_util;
#include scripts\mp\aimtrainer\_at_util;

athud_init()
{
    if ( isdefined( self.at.hud_hit ) )
        return;

    self.at.hud_hit = self createicon( "damage_feedback", 24, 48 );
    self.at.hud_hit setpoint( "CENTER", "CENTER", 0, 0 );
    self.at.hud_hit.alpha = 0;
    self.at.hud_hit.hidewheninmenu = true;
    self.at.hud_hit.archived = false;

    self.at.hud_nums = [];
    for ( i = 0; i < 6; i++ )
    {
        e = self createfontstring( "objective", 1.2 );
        e setpoint( "CENTER", "CENTER", 0, 0 );
        e.alpha = 0;
        e.hidewheninmenu = true;
        e.archived = false;
        self.at.hud_nums[i] = e;
    }
    self.at.hud_num_next = 0;
}

athud_hitmarker()
{
    if ( getdvarint( "at_hitmarker" ) == 0 || !isdefined( self.at.hud_hit ) )
        return;
    self.at.hud_hit.alpha = 1;
    self.at.hud_hit fadeovertime( 0.25 );
    self.at.hud_hit.alpha = 0;
}

athud_damage_number( dmg, headshot )
{
    if ( getdvarint( "at_dmgnums" ) == 0 || !isdefined( self.at.hud_nums ) )
        return;
    e = self.at.hud_nums[self.at.hud_num_next];
    self.at.hud_num_next = ( self.at.hud_num_next + 1 ) % self.at.hud_nums.size;

    e setpoint( "CENTER", "CENTER", 34 + randomint( 22 ), -14 - randomint( 18 ) );
    e setvalue( at_round( dmg ) );
    if ( headshot )
        e.color = ( 1, 0.35, 0.3 );
    else
        e.color = ( 1, 0.9, 0.35 );
    e.alpha = 1;
    e moveovertime( 0.6 );
    e.y = e.y - 26;
    e fadeovertime( 0.6 );
    e.alpha = 0;
}

// ------------------------------------------------------------------ run readout

athud_run_create( duration )
{
    self athud_run_destroy();
    h = [];

    labels = [];
    labels[0] = "TIME";
    labels[1] = "ACC %";
    labels[2] = "KILLS";
    keys = [];
    keys[0] = "timer";
    keys[1] = "acc";
    keys[2] = "kills";
    for ( i = 0; i < 3; i++ )
    {
        x = ( i - 1 ) * 90;
        l = self createfontstring( "default", 1.1 );
        l setpoint( "TOP", "TOP", x, 4 );
        l settext( labels[i] );
        l.alpha = 0.65;
        h["l_" + keys[i]] = l;

        v = self createfontstring( "objective", 1.25 );
        v setpoint( "TOP", "TOP", x, 18 );
        v setvalue( 0 );
        h[keys[i]] = v;
    }
    h["timer"] setvalue( duration );
    h["timer"].color = ( 0.35, 0.9, 1 );

    keys = getarraykeys( h );
    for ( i = 0; i < keys.size; i++ )
    {
        h[keys[i]].hidewheninmenu = true;
        h[keys[i]].archived = false;
        h[keys[i]].sort = 2;
    }
    self.at.hud_run = h;
}

// starts the clock when the run goes live: counts down, or up in freeplay
athud_run_timer( duration )
{
    if ( !isdefined( self.at.hud_run ) )
        return;
    if ( duration > 0 )
        self.at.hud_run["timer"] settimer( duration );
    else
        self.at.hud_run["timer"] settenthstimerup( 0 );
}

athud_run_update()
{
    if ( !isdefined( self.at.hud_run ) )
        return;
    st = self.at.stats;
    hits = at_min( st.hits, st.shots );
    acc = 0;
    if ( st.shots > 0 )
        acc = hits * 100.0 / st.shots;
    self.at.hud_run["acc"] setvalue( at_round_dp( acc, 10 ) );
    self.at.hud_run["kills"] setvalue( st.kills );
}

athud_run_destroy()
{
    self athud_stack_destroy();
    self athud_pace_destroy();
    if ( !isdefined( self.at.hud_run ) )
        return;
    keys = getarraykeys( self.at.hud_run );
    for ( i = 0; i < keys.size; i++ )
    {
        if ( isdefined( self.at.hud_run[keys[i]] ) )
            self.at.hud_run[keys[i]] destroy();
    }
    self.at.hud_run = undefined;
}

// ------------------------------------------------------------------ countdown

athud_countdown( seconds )
{
    self endon( "disconnect" );
    self endon( "at_run_end" );
    e = self createfontstring( "objective", 2.2 );
    e setpoint( "CENTER", "CENTER", 0, -60 );
    e.color = ( 0.35, 0.9, 1 );
    e.archived = false;
    self.at.hud_count = e;
    for ( i = seconds; i > 0; i-- )
    {
        e setvalue( i );
        e.alpha = 1;
        e fadeovertime( 0.9 );
        e.alpha = 0.15;
        self at_snd( "tick" );
        wait 1;
    }
    e destroy();
    self.at.hud_count = undefined;
}

athud_countdown_clear()
{
    if ( isdefined( self.at.hud_count ) )
    {
        self.at.hud_count destroy();
        self.at.hud_count = undefined;
    }
}

// ------------------------------------------------------------------ scorecard

athud_scorecard( res )
{
    self endon( "disconnect" );
    self athud_scorecard_destroy();
    self endon( "at_scorecard_close" );

    h = [];
    h["bg"] = self createicon( "white", 260, 236 );
    h["bg"] setpoint( "CENTER", "CENTER", 0, 10 );
    h["bg"].color = ( 0.02, 0.04, 0.07 );
    h["bg"].alpha = 0.82;
    h["bg"].sort = 10;

    h["title"] = self createfontstring( "objective", 1.6 );
    h["title"] setpoint( "TOP", "CENTER", 0, -100 );
    h["title"] settext( at_run_name() );
    h["title"].color = ( 0.35, 0.9, 1 );

    labels = [];
    values = [];
    labels[labels.size] = "SCORE";        values[values.size] = res.score;
    labels[labels.size] = "ACCURACY %";   values[values.size] = res.acc;
    labels[labels.size] = "HITS";         values[values.size] = res.hits;
    labels[labels.size] = "MISSES";       values[values.size] = res.misses;
    labels[labels.size] = "KILLS";        values[values.size] = res.kills;
    labels[labels.size] = "AVG TTK (MS)"; values[values.size] = res.ttk;
    labels[labels.size] = "KILLS / SEC";  values[values.size] = res.kps;
    labels[labels.size] = "TIME (S)";     values[values.size] = res.time;
    labels[labels.size] = "PERSONAL BEST"; values[values.size] = res.pb;

    for ( i = 0; i < labels.size; i++ )
    {
        y = -72 + i * 17;
        l = self createfontstring( "default", 1.1 );
        l setpoint( "LEFT", "CENTER", -115, y );
        l settext( labels[i] );
        l.alpha = 0.75;
        h["l" + i] = l;

        v = self createfontstring( "objective", 1.2 );
        v setpoint( "RIGHT", "CENTER", 115, y );
        v setvalue( values[i] );
        h["v" + i] = v;
    }

    if ( res.newpb )
    {
        h["pb"] = self createfontstring( "objective", 1.3 );
        h["pb"] setpoint( "TOP", "CENTER", 0, 90 );
        h["pb"] settext( "NEW PERSONAL BEST" );
        h["pb"].color = ( 1, 0.85, 0.2 );
    }

    keys = getarraykeys( h );
    for ( i = 0; i < keys.size; i++ )
    {
        h[keys[i]].hidewheninmenu = true;
        h[keys[i]].archived = false;
        if ( keys[i] != "bg" )
            h[keys[i]].sort = 11;
    }
    self.at.hud_card = h;

    self waittill_any_timeout( 12, "at_run_begin" );
    self athud_scorecard_destroy();
}

athud_scorecard_destroy()
{
    self notify( "at_scorecard_close" );
    if ( !isdefined( self.at.hud_card ) )
        return;
    keys = getarraykeys( self.at.hud_card );
    for ( i = 0; i < keys.size; i++ )
    {
        if ( isdefined( self.at.hud_card[keys[i]] ) )
            self.at.hud_card[keys[i]] destroy();
    }
    self.at.hud_card = undefined;
}

// ------------------------------------------------------------------ stack counter
//
// at_stack: 0 off, 1 kill counter top right, 2 the same with a red outline, 3 score popup:
// the "+100" text popup, but each kill of the stack adds 100 (+100, +200, +300...),
// 4 OEM+: the game's own score popup ("+100  Kill", like a stock kill), stacking the same
// way. The stack grows while each kill comes within 1.4 s of the last (_at_run counts it);
// misses do not matter. The popups stop growing at +15000.

athud_stack_style()
{
    return at_clamp( getdvarint( "at_stack" ), 0, 4 );
}

// killed: true when a kill just added to the stack (the popup only shows then)
athud_stack_update( killed )
{
    style = athud_stack_style();
    if ( style == 1 || style == 2 )
    {
        if ( !self.at.running )
            return;
        if ( !isdefined( self.at.hud_stack ) || self.at.hud_stack_style != style )
            self athud_stack_create( style );
        self.at.hud_stack["value"] setvalue( self.at.stats.kills );
        if ( killed )
            self.at.hud_stack["value"] thread maps\mp\gametypes\_hud::fontpulse( self );
        return;
    }
    self athud_stack_destroy();
    if ( !killed )
        return;
    points = at_min( self.at.stack * 100, 15000 );
    if ( style == 3 )
        self thread athud_stack_popup( points );
    else if ( style == 4 )
        self thread athud_stack_oem( points );
}

// The game's score popup (_globallogic_score::giveplayermomentumnotification), with the
// label of a normal kill. That popup (ui_mp/t6/hud/scorepopup.lua) adds every score event
// to the number it shows until 1 s (its DisplayTime) passes without one. So while it is
// still adding, only the difference is sent; once it has reset, the whole stack. A kill
// right around that 1 s waits until 1.15 s after the last event (it has surely reset)
// and then sends the whole stack, so the number shown is always the stack.
athud_stack_oem( points )
{
    self notify( "at_oem" );
    self endon( "at_oem" );
    self endon( "disconnect" );
    if ( !isdefined( self.at.oem_last ) )
    {
        self.at.oem_last = -100000;
        self.at.oem_shown = 0;
    }
    gap = gettime() - self.at.oem_last;
    if ( gap >= 900 && gap < 1150 )
    {
        wait ( 1150 - gap ) / 1000.0;
        gap = 1150;
    }
    send = points;
    if ( gap < 900 )
        send = points - self.at.oem_shown;
    if ( send <= 0 )
        return;     // at the +15000 cap: nothing to add
    label = undefined;
    if ( isdefined( level.scoreinfo ) && isdefined( level.scoreinfo["kill"] ) )
        label = level.scoreinfo["kill"]["label"];
    if ( !isdefined( label ) )
        label = &"";
    self luinotifyevent( &"score_event", 3, label, send, 0 );
    self.at.oem_shown = points;
    self.at.oem_last = gettime();
}

athud_stack_create( style )
{
    self athud_stack_destroy();
    x = -60;
    h = [];
    l = self createfontstring( "default", 1.1 );
    l setpoint( "TOP", "TOPRIGHT", x, 4 );
    l settext( "KILLS" );
    l.alpha = 0.65;
    h["label"] = l;

    v = self createfontstring( "objective", 1.25 );
    v setpoint( "TOP", "TOPRIGHT", x, 18 );
    v setvalue( 0 );
    v maps\mp\gametypes\_hud::fontpulseinit();
    h["value"] = v;

    if ( style == 2 )
    {
        // white text with a red outline
        l.glowcolor = ( 0.9, 0.1, 0.1 );
        l.glowalpha = 1;
        v.glowcolor = ( 0.9, 0.1, 0.1 );
        v.glowalpha = 1;
    }

    keys = getarraykeys( h );
    for ( i = 0; i < keys.size; i++ )
    {
        h[keys[i]].hidewheninmenu = true;
        h[keys[i]].archived = false;
        h[keys[i]].sort = 2;
    }
    self.at.hud_stack = h;
    self.at.hud_stack_style = style;
}

athud_stack_destroy()
{
    if ( !isdefined( self.at.hud_stack ) )
        return;
    keys = getarraykeys( self.at.hud_stack );
    for ( i = 0; i < keys.size; i++ )
    {
        if ( isdefined( self.at.hud_stack[keys[i]] ) )
            self.at.hud_stack[keys[i]] destroy();
    }
    self.at.hud_stack = undefined;
}

// the stock score popup (_rank.gsc: same place, font, colour, pulse and fade), showing the stack's points
athud_stack_popup( points )
{
    self notify( "at_stack_popup" );
    self endon( "at_stack_popup" );
    self endon( "disconnect" );
    if ( !isdefined( self.at.hud_popup ) )
    {
        e = newclienthudelem( self );
        e.horzalign = "center";
        e.vertalign = "middle";
        e.alignx = "center";
        e.aligny = "middle";
        e.x = 0;
        e.y = -60;
        e.font = "default";
        e.fontscale = 2.0;
        e.archived = 0;
        e.color = ( 1, 1, 0.5 );
        e.alpha = 0;
        e.sort = 50;
        e.hidewheninmenu = true;
        e maps\mp\gametypes\_hud::fontpulseinit();
        self.at.hud_popup = e;
    }
    e = self.at.hud_popup;
    e.label = &"MP_PLUS";
    e setvalue( points );
    e.alpha = 0.85;
    e thread maps\mp\gametypes\_hud::fontpulse( self );
    wait 1;
    e fadeovertime( 0.75 );
    e.alpha = 0;
}

// ------------------------------------------------------------------ kill feed
//
// The game's own kill feed: obituary() is what the stock scripts call when a player dies
// (_globallogic_player::playerkilled_obituary). Trainer bots never die in the engine, so
// the trainer sends the line itself: your name, your weapon's icon, the bot's name (from
// Plutonium's bots.txt) and the headshot icon for headshots.

athud_killfeed( bot, headshot )
{
    if ( getdvarint( "at_killfeed" ) == 0 || !isdefined( bot ) )
        return;
    mod = "MOD_RIFLE_BULLET";
    if ( headshot )
        mod = "MOD_HEAD_SHOT";
    obituary( bot, self, self getcurrentweapon(), mod );
}

// ------------------------------------------------------------------ PB pace
//
// KovaaK's-style: while a timed run goes, your score is compared with your personal best
// run (same length and bot health) at the same moment. Green bar and +points: ahead of
// your best. Red and -points: behind it. The PB run's score is stored once a second
// (at_pace_<length>_<health>), so this shows from the second timed PB on that setting.

athud_pace_create()
{
    self athud_pace_destroy();
    h = [];
    h["bg"] = self createicon( "white", 180, 6 );
    h["bg"] setpoint( "TOP", "TOP", 0, 42 );
    h["bg"].color = ( 0, 0, 0 );
    h["bg"].alpha = 0.45;
    h["bg"].sort = 1;

    h["fill"] = self createicon( "white", 1, 6 );
    h["fill"] setpoint( "TOPLEFT", "TOP", 0, 42 );
    h["fill"].alpha = 0.9;
    h["fill"].sort = 2;

    h["mid"] = self createicon( "white", 2, 10 );
    h["mid"] setpoint( "TOP", "TOP", 0, 40 );
    h["mid"].alpha = 0.9;
    h["mid"].sort = 3;

    h["label"] = self createfontstring( "default", 1.0 );
    h["label"] setpoint( "RIGHT", "TOP", -96, 45 );
    h["label"] settext( "PB PACE" );
    h["label"].alpha = 0.65;

    h["value"] = self createfontstring( "objective", 1.1 );
    h["value"] setpoint( "LEFT", "TOP", 96, 45 );
    h["value"] setvalue( 0 );

    keys = getarraykeys( h );
    for ( i = 0; i < keys.size; i++ )
    {
        h[keys[i]].hidewheninmenu = true;
        h[keys[i]].archived = false;
    }
    self.at.hud_pace = h;
}

athud_pace_destroy()
{
    self notify( "at_pace_stop" );
    if ( !isdefined( self.at.hud_pace ) )
        return;
    keys = getarraykeys( self.at.hud_pace );
    for ( i = 0; i < keys.size; i++ )
    {
        if ( isdefined( self.at.hud_pace[keys[i]] ) )
            self.at.hud_pace[keys[i]] destroy();
    }
    self.at.hud_pace = undefined;
}

// diff = your score now minus the PB run's at the same moment; scale = points for a full bar
athud_pace_set( diff, scale )
{
    if ( !isdefined( self.at.hud_pace ) )
        return;
    h = self.at.hud_pace;
    w = at_clamp( at_abs( diff ) / scale * 90, 1, 90 );
    if ( diff >= 0 )
    {
        h["fill"] setpoint( "TOPLEFT", "TOP", 0, 42 );
        h["fill"].color = ( 0.3, 0.95, 0.4 );
        h["value"].label = &"MP_PLUS";
        h["value"].color = ( 0.3, 0.95, 0.4 );
    }
    else
    {
        h["fill"] setpoint( "TOPRIGHT", "TOP", 0, 42 );
        h["fill"].color = ( 1, 0.3, 0.25 );
        h["value"].label = &"";
        h["value"].color = ( 1, 0.3, 0.25 );
    }
    h["fill"] setshader( "white", int( w ), 6 );
    h["value"] setvalue( diff );
}
