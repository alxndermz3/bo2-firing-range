/*
    Aim Trainer (firing_range) - run lifecycle (start, countdown, timer, stats,
    results) and the live editor. One drill: strafing bots.
    Every start (and restart) puts you back on your spawn, facing the way the
    spawn faces, so runs always begin from the same spot.

    Stack (score popup designs): kills that each come within 1.4 s of the one before.
    Misses do not matter; a slower kill starts the stack over at 1 (+100). The counter
    designs just show the run's kills.

    Personal bests are kept per run length and bot health (at_pb_<length>_<health>). A
    timed run only counts for its best when it runs to the end. The best timed run's
    score, once a second, is kept for the PB pace bar (at_pace_<length>_<health>).

    Stats (self.at.stats):
      shots   weapon_fired notifies during the run
      hits    shots that hit (one per server frame, capped at shots)
      kills   bots eliminated
      damage  damage dealt to bots
      ttk_*   first hit -> kill

    Live editor: every 0.1 s the bot dvars are compared with the last pass. On a
    change the lanes, bot count and markers are updated in place: the run keeps
    going and the menu stays open.
*/
#include maps\mp\_utility;
#include common_scripts\utility;
#include scripts\mp\aimtrainer\_at_util;

atr_start()
{
    self endon( "disconnect" );
    if ( self.at.starting || !isalive( self ) )
        return;

    self atr_stop_internal( false );
    self.at.starting = true;
    self endon( "at_run_end" );

    self atr_goto_spawn();
    self.at.lock_pos = self.origin;
    self.at.layout = undefined;
    self.at.layout = self scripts\mp\aimtrainer\_at_arena::ata_resolve();
    self scripts\mp\aimtrainer\_at_hud::athud_scorecard_destroy();

    if ( !self scripts\mp\aimtrainer\_at_bots::atb_prepare( at_bot_count() ) )
    {
        self.at.starting = false;
        self iprintlnbold( "^1Could not add bots" );
        self iprintln( "Use a private match with free slots on the enemy team" );
        return;
    }

    d = at_clamp( getdvarint( "at_duration" ), 0, 2 );
    duration = 0;
    if ( d == 0 )
        duration = 30;
    else if ( d == 1 )
        duration = 60;
    self.at.dur_index = d;
    self.at.health_index = at_health_index();
    self.at.end_reason = "";
    self.at.pace_pb = undefined;
    if ( duration > 0 )
        self.at.pace_pb = atr_pace_read( self atr_pace_key() );

    self atr_reset_stats();
    self.at.running = true;
    self.at.starting = false;
    self.at.duration = duration;
    self scripts\mp\aimtrainer\_at_hud::athud_run_create( duration );
    self scripts\mp\aimtrainer\_at_hud::athud_stack_update( false );   // kill counter designs show 0

    // bots wait on their lanes (visible) during the countdown; hits only count once live
    self scripts\mp\aimtrainer\_at_bots::atb_read_cfg();
    self scripts\mp\aimtrainer\_at_bots::atb_build_lanes( self.at.layout );
    self atr_park_bots();

    if ( getdvarint( "at_countdown" ) == 1 )
    {
        self freezecontrols( true );
        self scripts\mp\aimtrainer\_at_hud::athud_countdown( 3 );
        self freezecontrols( false );
    }

    self scripts\mp\aimtrainer\_at_hud::athud_run_timer( duration );
    self.at.stats.start = gettime();
    self.at.stats.last_kill = gettime();
    self.at.live = true;
    self notify( "at_run_begin" );
    self at_snd( "start" );

    self scripts\mp\aimtrainer\_at_bots::atb_begin( self.at.layout );

    self thread atr_shot_loop();
    if ( duration > 0 )
    {
        self thread atr_timer( duration );
        self thread atr_pace_loop( duration );
    }
}

// back to where you spawned, on the ground, facing the spawn's way
atr_goto_spawn()
{
    if ( !isdefined( self.at.spawn_pos ) )
        return;
    pos = self.at.spawn_pos;
    tr = bullettrace( pos + ( 0, 0, 32 ), pos - ( 0, 0, 256 ), false, self );
    if ( tr["fraction"] < 1 )
        pos = tr["position"];
    self setorigin( pos );
    self setvelocity( ( 0, 0, 0 ) );
    if ( isdefined( self.at.spawn_ang ) )
        self setplayerangles( ( 0, self.at.spawn_ang[1], 0 ) );
}

// bots wait on their lane centres during the countdown (STATIC: on their random spots)
atr_park_bots()
{
    static_bots = getdvarint( "at_bot_move" ) == 4;
    for ( i = 0; i < level.at_bots.size; i++ )
    {
        bot = level.at_bots[i];
        if ( isdefined( bot ) )
            bot.at_static_spot = undefined;
    }
    for ( i = 0; i < level.at_bots.size; i++ )
    {
        bot = level.at_bots[i];
        if ( !isdefined( bot ) || !isdefined( self.at.lanes[i] ) )
            continue;
        spot = self.at.lanes[i];
        if ( static_bots )
        {
            p = scripts\mp\aimtrainer\_at_bots::atb_static_spot( bot );
            if ( isdefined( p ) )
                spot = p;
        }
        bot setorigin( spot );
        bot setvelocity( ( 0, 0, 0 ) );
        bot setplayerangles( ( 0, self.at.layout.yaw + 180, 0 ) );
    }
}

atr_reset_stats()
{
    st = spawnstruct();
    st.shots = 0;
    st.hits = 0;
    st.kills = 0;
    st.damage = 0;
    st.ttk_total = 0;
    st.ttk_count = 0;
    st.start = gettime();
    st.last_kill = gettime();
    st.last_hit_time = -1;
    self.at.stats = st;
    self.at.stack = 0;
    self.at.pace_samples = [];
    self.at.last_stack_kill = -100000;
    self.at.oem_last = -100000;
    self.at.oem_shown = 0;
}

atr_timer( duration )
{
    self endon( "disconnect" );
    self endon( "at_run_end" );
    wait duration;
    self thread atr_stop( "time" );
}

atr_shot_loop()
{
    self endon( "disconnect" );
    self endon( "at_run_end" );
    for ( ;; )
    {
        self waittill( "weapon_fired" );
        self.at.stats.shots++;
        self scripts\mp\aimtrainer\_at_hud::athud_run_update();
    }
}

// ------------------------------------------------------------------ stat events

atr_register_hit()
{
    t = gettime();
    if ( self.at.stats.last_hit_time != t )
    {
        self.at.stats.hits++;
        self.at.stats.last_hit_time = t;
    }
}

atr_register_kill( ttk_ms )
{
    self.at.stats.kills++;
    self.at.stats.ttk_total += ttk_ms;
    self.at.stats.ttk_count++;
    self.at.stats.last_kill = gettime();
    self scripts\mp\aimtrainer\_at_hud::athud_run_update();
    // the stack keeps growing while each kill comes within 1.4 s of the last one
    now = gettime();
    if ( now - self.at.last_stack_kill <= 1400 )
        self.at.stack++;
    else
        self.at.stack = 1;
    self.at.last_stack_kill = now;
    self scripts\mp\aimtrainer\_at_hud::athud_stack_update( true );
}

atr_add_damage( dmg )
{
    self.at.stats.damage += dmg;
}

// 100 per kill scaled by accuracy; unlimited health: damage scaled by accuracy
atr_score( acc )
{
    if ( at_health_value() <= 0 )
        return at_round( self.at.stats.damage * acc / 100.0 );
    return at_round( self.at.stats.kills * acc );
}

// score right now, the way the scorecard counts it
atr_live_score()
{
    st = self.at.stats;
    acc = 0;
    if ( st.shots > 0 )
        acc = at_min( st.hits, st.shots ) * 100.0 / st.shots;
    return self atr_score( acc );
}

atr_pb_key()
{
    return "at_pb_" + self.at.dur_index + "_" + self.at.health_index;
}

atr_pace_key()
{
    return "at_pace_" + self.at.dur_index + "_" + self.at.health_index;
}

// the best run's score at 1 s, 2 s, ... as an array, or undefined
atr_pace_read( key )
{
    tok = strtok( getdvar( key ), "," );
    if ( tok.size < 2 )
        return undefined;
    out = [];
    for ( i = 0; i < tok.size; i++ )
        out[i] = int( tok[i] );
    return out;
}

// the best run's score t seconds in (0 at the start, in between seconds blended)
atr_pace_at( pace, t )
{
    i = int( t );
    if ( i >= pace.size )
        return pace[pace.size - 1];
    a = 0;
    if ( i > 0 )
        a = pace[i - 1];
    b = pace[i];
    return a + ( b - a ) * ( t - i );
}

// records your score every second, and keeps the pace bar up to date
atr_pace_loop( duration )
{
    self endon( "disconnect" );
    self endon( "at_run_end" );
    next_sample = 1;
    for ( ;; )
    {
        wait 0.1;
        t = ( gettime() - self.at.stats.start ) / 1000.0;
        score = self atr_live_score();
        while ( t >= next_sample && next_sample <= duration )
        {
            self.at.pace_samples[self.at.pace_samples.size] = score;
            next_sample++;
        }

        show = getdvarint( "at_pace" ) == 1 && isdefined( self.at.pace_pb );
        if ( !show )
        {
            if ( isdefined( self.at.hud_pace ) )
                self scripts\mp\aimtrainer\_at_hud::athud_pace_destroy();
            continue;
        }
        if ( !isdefined( self.at.hud_pace ) )
            self scripts\mp\aimtrainer\_at_hud::athud_pace_create();
        pace = self.at.pace_pb;
        diff = at_round( score - atr_pace_at( pace, t ) );
        scale = at_max( 100, pace[pace.size - 1] * 0.2 );
        self scripts\mp\aimtrainer\_at_hud::athud_pace_set( diff, scale );
    }
}

atr_pace_string( samples )
{
    text = "";
    for ( i = 0; i < samples.size; i++ )
    {
        if ( i > 0 )
            text = text + ",";
        text = text + samples[i];
    }
    return text;
}

// ------------------------------------------------------------------ stop

atr_stop( reason )
{
    if ( !isdefined( self.at ) || !self.at.running )
        return;
    self.at.end_reason = reason;
    self atr_stop_internal( true );
}

atr_stop_internal( show_results )
{
    was_running = self.at.running;
    self notify( "at_run_end" );
    self.at.running = false;
    self.at.live = false;
    self.at.starting = false;
    self.at.resyncing = false;

    scripts\mp\aimtrainer\_at_bots::atb_stop_all();
    self scripts\mp\aimtrainer\_at_hud::athud_countdown_clear();
    self scripts\mp\aimtrainer\_at_hud::athud_run_destroy();
    self freezecontrols( false );

    if ( !was_running || !show_results )
        return;

    self at_snd( "end" );
    if ( self.at.stats.shots <= 0 )
        return;

    res = self atr_results();
    self atr_publish( res );
}

atr_results()
{
    st = self.at.stats;
    res = spawnstruct();

    elapsed = ( gettime() - st.start ) / 1000.0;
    if ( elapsed < 0.05 )
        elapsed = 0.05;
    hits = at_min( st.hits, st.shots );
    acc = 0;
    if ( st.shots > 0 )
        acc = hits * 100.0 / st.shots;

    res.hits = hits;
    res.misses = st.shots - hits;
    res.acc = at_round_dp( acc, 10 );
    res.kills = st.kills;
    res.ttk = 0;
    if ( st.ttk_count > 0 )
        res.ttk = at_round( st.ttk_total / ( st.ttk_count * 1.0 ) );
    res.kps = at_round_dp( st.kills / elapsed, 100 );
    res.dps = at_round( st.damage / elapsed );
    res.time = at_round_dp( elapsed, 10 );
    res.score = self atr_score( acc );

    // a timed run counts for its best only when it ran to the end
    key = self atr_pb_key();
    res.pb = getdvarint( key );
    res.newpb = false;
    counts = self.at.duration <= 0 || self.at.end_reason == "time";
    if ( counts && res.score > res.pb )
    {
        res.newpb = true;
        res.pb = res.score;
        setdvar( key, "" + res.score );
        if ( self.at.duration > 0 )
        {
            samples = self.at.pace_samples;
            while ( samples.size < self.at.duration )
                samples[samples.size] = res.score;
            samples[samples.size - 1] = res.score;
            setdvar( self atr_pace_key(), atr_pace_string( samples ) );
        }
    }
    return res;
}

atr_publish( res )
{
    setdvar( "at_res_scenario", at_run_name() );
    setdvar( "at_res_score", "" + res.score );
    setdvar( "at_res_acc", "" + res.acc );
    setdvar( "at_res_hits", "" + res.hits );
    setdvar( "at_res_misses", "" + res.misses );
    setdvar( "at_res_kills", "" + res.kills );
    setdvar( "at_res_ttk", "" + res.ttk );
    setdvar( "at_res_kps", "" + res.kps );
    setdvar( "at_res_dps", "" + res.dps );
    setdvar( "at_res_time", "" + res.time );
    setdvar( "at_res_pb", "" + res.pb );
    if ( res.newpb )
        setdvar( "at_res_newpb", "1" );
    else
        setdvar( "at_res_newpb", "0" );

    self iprintln( "^5" + at_run_name() + "^7  score ^5" + res.score + "^7  acc ^5" + res.acc + "%^7  kills ^5" + res.kills + "^7  TTK ^5" + res.ttk + "ms" );

    if ( at_lui_present() && isalive( self ) )
        self openmenu( "aimtrainer_results" );
    else
        self thread scripts\mp\aimtrainer\_at_hud::athud_scorecard( res );
}

// ------------------------------------------------------------------ live editor

atr_live_signature()
{
    names = [];
    names[names.size] = "at_bot_health";
    names[names.size] = "at_bot_count";
    names[names.size] = "at_bot_zone";
    names[names.size] = "at_bot_width";
    names[names.size] = "at_bot_speed";
    names[names.size] = "at_bot_move";
    names[names.size] = "at_bot_switch";
    names[names.size] = "at_bot_antimirror";
    names[names.size] = "at_bot_jump";
    names[names.size] = "at_bot_crouch";
    names[names.size] = "at_bot_turn";
    names[names.size] = "at_arena_markers";
    names[names.size] = "at_stack";
    sig = "";
    for ( i = 0; i < names.size; i++ )
        sig = sig + getdvar( names[i] ) + "|";
    if ( isdefined( self.at.editor ) && self.at.editor )
        sig = sig + "E";
    if ( self.at.running )
        sig = sig + "R";
    return sig;
}

atr_live_editor()
{
    self endon( "disconnect" );
    last = "";
    for ( ;; )
    {
        wait 0.1;
        if ( !isalive( self ) || self.at.starting )
            continue;
        sig = self atr_live_signature();
        if ( sig == last )
            continue;
        last = sig;
        self atr_apply_live();
    }
}

atr_apply_live()
{
    editor = isdefined( self.at.editor ) && self.at.editor;
    always = getdvarint( "at_arena_markers" ) == 1;

    layout = self scripts\mp\aimtrainer\_at_arena::ata_resolve();
    if ( self.at.running )
    {
        self.at.layout = layout;
        self scripts\mp\aimtrainer\_at_bots::atb_read_cfg();
        self scripts\mp\aimtrainer\_at_bots::atb_build_lanes( layout );
    }

    // green on you, red on the corners of the CLOSE / MIDDLE / FAR zone
    markers = always || ( editor && !self.at.running );
    self scripts\mp\aimtrainer\_at_arena::ata_markers_refresh( layout, markers );

    if ( self.at.running )
        self scripts\mp\aimtrainer\_at_hud::athud_stack_update( false );

    if ( self.at.running && at_bot_count() != level.at_bots.size && !self.at.resyncing )
        self thread atr_resync_bots();
}

// bot count changed mid-run: add or kick bots and carry on (stats are kept)
atr_resync_bots()
{
    self endon( "disconnect" );
    self endon( "at_run_end" );
    self.at.resyncing = true;
    ok = self scripts\mp\aimtrainer\_at_bots::atb_prepare( at_bot_count() );
    if ( ok )
    {
        self scripts\mp\aimtrainer\_at_bots::atb_build_lanes( self.at.layout );
        if ( self.at.live )
            self scripts\mp\aimtrainer\_at_bots::atb_begin( self.at.layout );
        else
            self atr_park_bots();
    }
    else
        self iprintln( "^3Could not add more bots (no free slot)" );
    self.at.resyncing = false;
}
