/*
    Aim Trainer (firing_range) - the strafing bots.

    Test clients join the enemy team holding an AN-94 (assault rifle body, real
    player hitboxes). The engine AI is switched off by dvars; their guns are empty
    and the damage hook drops anything they deal. Health never reaches the engine:
    the damage hook calls atb_on_damage, which keeps trainer health through atb_hit:
    1 to 1000 HP, or unlimited (never dies, every point of damage counts).

    Spawning: bots only spawn inside the spawn area (the Spawn_ empties of the
    collision FBX), in the chosen CLOSE / MIDDLE / FAR third, on the ground found
    under the spot (see _at_arena.gsc), so they never drop in from the air. A
    killed bot is hidden for the respawn delay (at_bot_delay), then comes back
    somewhere else on its lane.

    Movement: every server frame the bot gets
      - movement input (Plutonium's botmovementoverride, forward / right like a
        player's stick or WASD), so the engine plays its real run and strafe
        animations instead of sliding, and
      - the velocity that carries it to its next point on the lane, which keeps
        the path exact.

    STATIC (at_bot_move 4): bots stand still on random spots of the whole spawn area
    (spread apart), and a killed bot comes back on another random spot.

    FREE ROAM (at_bot_move 3): no lanes. Each bot walks from one random point of
    the whole spawn area to the next, picking a new point when it gets there or
    when its direction-change timer runs out (twice the strafe timings). Counter-
    strafe makes it prefer points on the other side from where you are moving. A
    killed bot comes back on a random spot of the area. Switching between lanes and
    free roam during a run walks the bots over instead of teleporting them.
    Jumps press the jump button (real jump animation) and follow
    h(t) = v0 t - g t^2 / 2; the vertical velocity is corrected each frame.
    setorigin is only used on a respawn, or as a last resort if a bot gets stuck
    more than 96 units off its path.
*/
#include maps\mp\_utility;
#include common_scripts\utility;
#include scripts\mp\aimtrainer\_at_util;

// ------------------------------------------------------------------ roster

// spawns / trims to count bots, arms them and resets health. false if the
// server refused a bot (no free slot)
atb_prepare( count )
{
    self endon( "disconnect" );
    if ( !self atb_ensure_bots( count ) )
        return false;

    atb_stop_all();
    for ( i = 0; i < level.at_bots.size; i++ )
    {
        bot = level.at_bots[i];
        bot.at_owner = self;
        bot atb_setup_bot();
        bot atb_reset_health();
    }
    return true;
}

atb_ensure_bots( count )
{
    self endon( "disconnect" );

    alive = [];
    for ( i = 0; i < level.at_bots.size; i++ )
    {
        if ( isdefined( level.at_bots[i] ) )
            alive[alive.size] = level.at_bots[i];
    }
    level.at_bots = alive;

    if ( level.at_bots.size > count )
    {
        keep = [];
        for ( i = 0; i < level.at_bots.size; i++ )
        {
            if ( i < count )
                keep[keep.size] = level.at_bots[i];
            else
                level.at_bots[i] atb_kick();
        }
        level.at_bots = keep;
    }

    team = "autoassign";
    if ( level.teambased && isdefined( self.team ) )
        team = getotherteam( self.team );

    while ( level.at_bots.size < count )
    {
        before = at_copy_array( level.players );
        level.at_spawning_bot = true;
        maps\mp\bots\_bot::spawn_bot( team );
        newbot = undefined;
        for ( tries = 0; tries < 50 && !isdefined( newbot ); tries++ )
        {
            wait 0.1;
            for ( p = 0; p < level.players.size; p++ )
            {
                if ( !at_in_array( before, level.players[p] ) && level.players[p] != self )
                    newbot = level.players[p];
            }
        }
        level.at_spawning_bot = false;
        if ( !isdefined( newbot ) )
            return false;

        newbot.at_is_bot = true;
        newbot.at_owner = self;
        level.at_bots[level.at_bots.size] = newbot;
        newbot thread atb_bot_watch();
    }

    // wait for every bot to be spawned in
    for ( t = 0; t < 150; t++ )
    {
        ready = true;
        for ( i = 0; i < level.at_bots.size; i++ )
        {
            if ( !isdefined( level.at_bots[i] ) || !isalive( level.at_bots[i] ) )
                ready = false;
        }
        if ( ready )
        {
            if ( !isdefined( level.at_input_probed ) )
                atb_probe_input( level.at_bots[0] );
            return true;
        }
        wait 0.1;
    }
    return false;
}

atb_bot_watch()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        self waittill( "spawned_player" );
        self thread atb_on_respawn();
    }
}

atb_on_respawn()
{
    self endon( "disconnect" );
    wait 0.05;
    // the map spawns everyone on the player spot: move the bot to the ground of the spawn
    // area at once (frozen) until a run puts it on its lane
    self atb_park_in_area();
    wait 0.05;
    self atb_setup_bot();
}

atb_park_in_area()
{
    if ( !isalive( self ) || ( isdefined( self.at_linked ) && self.at_linked ) )
        return;
    g = scripts\mp\aimtrainer\_at_arena::ata_random_ground( 20 );
    if ( !isdefined( g ) )
        return;
    self setorigin( g );
    self setvelocity( ( 0, 0, 0 ) );
    self freezecontrols( true );
}

// AN-94, empty, assault rifle body
atb_setup_bot()
{
    w = level.at_bot_weapon;
    self takeallweapons();
    self giveweapon( w );
    self setspawnweapon( w );
    self switchtoweapon( w );
    self setweaponammoclip( w, 0 );
    self setweaponammostock( w, 0 );
    if ( isdefined( self.team ) )
        self maps\mp\teams\_teams::set_player_model( self.team, w );
}

atb_reset_health()
{
    self.at_hp_max = at_health_value();
    self.at_hp = self.at_hp_max;
    self.at_life_start = undefined;
}

// ------------------------------------------------------------------ input (Plutonium bot overrides)

// forward / right movement input, -127..127, like a player's stick. Only sent on a change.
atb_input( fwd, right )
{
    if ( !level.at_bot_input )
        return;
    f = int( at_clamp( fwd, -127, 127 ) );
    r = int( at_clamp( right, -127, 127 ) );
    if ( isdefined( self.at_in_f ) && self.at_in_f == f && self.at_in_r == r )
        return;
    self.at_in_f = f;
    self.at_in_r = r;
    self botmovementoverride( f, r );
}

atb_jump_button( down )
{
    if ( !level.at_bot_input )
        return;
    if ( down )
        self botbuttonoverride( "+gostand" );
    else
        self botbuttonoverride( "-gostand" );
}

// Once per map: does movement input move a bot? If not, the engine skips bot movement
// while bot_AllowMovement is 0, so turn that on (the trainer's input overrides the AI
// movement anyway; the bots have no goals and their AI aim and buttons stay off).
atb_probe_input( bot )
{
    level.at_input_probed = true;
    if ( !level.at_bot_input || !isdefined( bot ) || !isalive( bot ) )
        return;
    bot endon( "disconnect" );
    wait 0.2;
    for ( pass = 0; pass < 2; pass++ )
    {
        start = bot.origin;
        bot atb_unlink();
        bot freezecontrols( false );
        bot setvelocity( ( 0, 0, 0 ) );
        bot atb_input( 127, 0 );
        wait 0.25;
        moved = distance2d( bot.origin, start );
        bot atb_input( 0, 0 );
        bot setorigin( start );
        bot setvelocity( ( 0, 0, 0 ) );
        bot freezecontrols( true );
        if ( moved >= 4 )
        {
            println( "Warm Up: bot movement input works (bot_AllowMovement " + getdvar( "bot_AllowMovement" ) + ")" );
            return;
        }
        if ( pass == 0 )
        {
            println( "Warm Up: bot movement input did nothing, trying bot_AllowMovement 1" );
            setdvar( "bot_AllowMovement", "1" );
            wait 0.1;
        }
    }
    println( "Warm Up: bot movement input has no effect, bots move by velocity only (no run animation)" );
    setdvar( "bot_AllowMovement", "0" );
}

// ------------------------------------------------------------------ links (a dead bot waits hidden under its spot)

atb_link_to( pos, yaw )
{
    if ( !isdefined( self.at_link ) )
        self.at_link = spawn( "script_origin", pos );
    self atb_unlink();
    self setorigin( pos );
    self setvelocity( ( 0, 0, 0 ) );
    self.at_link.origin = pos;
    self.at_link.angles = ( 0, yaw, 0 );
    self playerlinkto( self.at_link );
    self.at_linked = true;
}

atb_unlink()
{
    if ( isdefined( self.at_linked ) && self.at_linked )
    {
        self unlink();
        self.at_linked = false;
    }
}

atb_kick()
{
    self notify( "at_bot_stop" );
    self atb_unlink();
    if ( isdefined( self.at_link ) )
        self.at_link delete();
    kick( self getentitynumber() );
}

atb_remove_all()
{
    for ( i = 0; i < level.at_bots.size; i++ )
    {
        if ( isdefined( level.at_bots[i] ) )
            level.at_bots[i] atb_kick();
    }
    level.at_bots = [];
}

// stop driving, bring back hidden bots, freeze in place with no input
atb_stop_all()
{
    for ( i = 0; i < level.at_bots.size; i++ )
    {
        bot = level.at_bots[i];
        if ( !isdefined( bot ) )
            continue;
        bot notify( "at_bot_stop" );
        if ( isdefined( bot.at_dead ) && bot.at_dead && isdefined( bot.at_respawn_pos ) )
        {
            bot atb_unlink();
            bot setorigin( bot.at_respawn_pos );
        }
        bot atb_unlink();
        bot show();
        bot.at_dead = false;
        if ( isalive( bot ) )
        {
            bot atb_input( 0, 0 );
            bot atb_jump_button( false );
            bot setvelocity( ( 0, 0, 0 ) );
            bot freezecontrols( true );
            bot setstance( "stand" );
        }
    }
}

// ------------------------------------------------------------------ lanes

// ground under pos, tracing from above so lanes over ramps follow the floor
// (inside the spawn area: from the top of the area, see _at_arena::ata_ground)
atb_ground( pos )
{
    return scripts\mp\aimtrainer\_at_arena::ata_ground( pos );
}

// lane centres for the current layout, read every frame by the drivers
atb_build_lanes( layout )
{
    lanes = [];
    count = at_bot_count();
    for ( i = 0; i < count; i++ )
        lanes[i] = scripts\mp\aimtrainer\_at_arena::ata_lane_center( layout, i, count );
    self.at.lanes = lanes;
}

// everything the drivers read each frame, refreshed by the live editor
atb_read_cfg()
{
    c = spawnstruct();
    c.half = at_max( 16, getdvarint( "at_bot_width" ) / 2 );
    c.speed = at_clamp( getdvarfloat( "at_bot_speed" ), 20, 600 );
    c.mode = at_clamp( getdvarint( "at_bot_move" ), 0, 4 );

    // DIRECTION CHANGES: seconds between random switches, plus short ADAD taps at the top
    sw = at_clamp( getdvarint( "at_bot_switch" ), 0, 3 );
    c.short_strafe = false;
    if ( sw == 0 )
    {
        c.min_t = 0.8;
        c.max_t = 2.0;
    }
    else if ( sw == 1 )
    {
        c.min_t = 0.3;
        c.max_t = 1.1;
    }
    else if ( sw == 2 )
    {
        c.min_t = 0.15;
        c.max_t = 0.6;
    }
    else
    {
        c.min_t = 0.1;
        c.max_t = 0.4;
        c.short_strafe = true;
    }

    c.anti = getdvarint( "at_bot_antimirror" ) == 1;
    c.jump_level = at_clamp( getdvarint( "at_bot_jump" ), 0, 3 );
    c.crouch = getdvarint( "at_bot_crouch" ) == 1;
    c.turn = getdvarint( "at_bot_turn" ) == 1;
    // stick amount for the speed: full input runs at about 190 (AR run speed)
    c.input = at_clamp( c.speed / 190.0, 0.35, 1 ) * 127;
    self.at.botcfg = c;
}

atb_begin( layout )
{
    self atb_read_cfg();
    self atb_build_lanes( layout );
    for ( i = 0; i < level.at_bots.size; i++ )
    {
        if ( isdefined( level.at_bots[i] ) )
            level.at_bots[i] thread atb_drive( self, i );
    }
}

// random sideways spot on the lane for a (re)spawn, inside the spawn area
atb_spawn_offset( layout, center, half )
{
    span = scripts\mp\aimtrainer\_at_arena::ata_lane_spawn_span( layout, center, half );
    if ( span.hi - span.lo < 1 )
        return span.lo;
    return randomfloatrange( span.lo, span.hi );
}

atb_interval( c )
{
    if ( c.short_strafe && randomint( 100 ) < 35 )
        return randomfloatrange( 0.08, 0.22 );
    return randomfloatrange( c.min_t, c.max_t );
}

atb_jump_interval( level_ )
{
    if ( level_ == 1 )
        return randomfloatrange( 3, 5 );
    if ( level_ == 2 )
        return randomfloatrange( 1.5, 3 );
    return randomfloatrange( 0.6, 1.5 );
}

// direction on a random switch, with optional counter-strafe bias:
// moving the same way as the player is easy to track, so prefer the opposite
atb_pick_dir( owner, dir, right, anti )
{
    if ( anti )
    {
        lat = vectordot( owner getvelocity(), right );
        if ( at_abs( lat ) > 60 && randomint( 100 ) < 70 )
        {
            if ( lat > 0 )
                return -1;
            return 1;
        }
    }
    if ( randomint( 100 ) < 85 )
        return dir * -1;
    return dir;
}

// self = player. Next free-roam point: a few random points of the area, the best
// one is far enough away and (counter-strafe) on the side against your movement
atb_roam_goal( layout, from, anti )
{
    lat = vectordot( self getvelocity(), layout.right );
    best = undefined;
    best_score = -100000;
    for ( i = 0; i < 4; i++ )
    {
        p = atb_roam_point( layout );
        d = at_flat( p - from );
        score = randomfloat( 100 );
        if ( length( d ) < 96 )
            score -= 200;
        if ( anti && at_abs( lat ) > 60 && vectordot( d, layout.right ) * lat < 0 )
            score += 150;
        if ( score > best_score )
        {
            best_score = score;
            best = p;
        }
    }
    return best;
}

atb_roam_point( layout )
{
    if ( isdefined( layout.area ) )
    {
        a = layout.area;
        mx = at_max( 0, a.hx - 32 );
        my = at_max( 0, a.hy - 32 );
        return atb_world_pt( a, randomfloatrange( mx * -1, mx ), randomfloatrange( my * -1, my ) );
    }
    p = layout.line + layout.fwd * randomfloatrange( layout.zone_near, layout.zone_far );
    return p + layout.right * randomfloatrange( -400, 400 );
}

atb_world_pt( area, lx, ly )
{
    return scripts\mp\aimtrainer\_at_arena::ata_world( area, lx, ly, area.center[2] );
}

// STATIC: a random spot of the area on the ground, as far from the other bots as a few
// tries allow (bot = the one being placed, so it does not count itself)
atb_static_spot( bot )
{
    best = undefined;
    best_d = -1;
    for ( i = 0; i < 10; i++ )
    {
        p = scripts\mp\aimtrainer\_at_arena::ata_random_ground( 3 );
        if ( !isdefined( p ) )
            continue;
        d = 100000;
        for ( k = 0; k < level.at_bots.size; k++ )
        {
            other = level.at_bots[k];
            if ( !isdefined( other ) || other == bot )
                continue;
            o = other.origin;
            if ( isdefined( other.at_static_spot ) )
                o = other.at_static_spot;
            d = at_min( d, distance2d( p, o ) );
        }
        if ( d > best_d )
        {
            best = p;
            best_d = d;
        }
        if ( best_d >= 128 )
            break;
    }
    if ( isdefined( bot ) && isdefined( best ) )
        bot.at_static_spot = best;
    return best;
}

// moves from toward to by at most step (flat)
atb_step( from, to, step )
{
    d = at_flat( to - from );
    len = length( d );
    if ( len <= step )
        return ( to[0], to[1], from[2] );
    return from + d * ( step / len );
}

atb_is_aimed_at( owner )
{
    eye = owner geteye();
    view = anglestoforward( owner getplayerangles() );
    to = vectornormalize( self.origin + ( 0, 0, 40 ) - eye );
    return vectordot( view, to ) > 0.9985;
}

// ------------------------------------------------------------------ driver

atb_drive( owner, index )
{
    self endon( "disconnect" );
    self endon( "at_bot_stop" );
    owner endon( "disconnect" );
    owner endon( "at_run_end" );

    gravity = getdvarfloat( "bg_gravity" );
    if ( gravity <= 0 )
        gravity = 800;
    v0 = 250;            // stock jump: about 39 units high
    dt = 0.05;

    c = owner.at.botcfg;
    s = 0;
    if ( isdefined( owner.at.lanes[index] ) )
        s = atb_spawn_offset( owner.at.layout, owner.at.lanes[index], c.half * 0.5 );
    dir = 1;
    if ( randomint( 2 ) == 0 )
        dir = -1;

    now = gettime();
    next_switch = now + atb_interval( c ) * 1000;
    last_switch = now;
    react_delay = randomfloatrange( 0.16, 0.3 ) * 1000;
    aimed_since = -1;
    next_jump = now + atb_jump_interval( at_max( 1, c.jump_level ) ) * 1000;
    jump_t = -1;
    jump_base = 0;
    jump_checked = false;
    next_crouch = now + randomintrange( 150, 400 );
    crouched = false;
    yaw = self getplayerangles()[1];
    was_roam = false;
    returning = false;
    rpos = self.origin;
    goal = self.origin;

    self atb_unlink();
    self show();
    self.at_dead = false;
    self setstance( "stand" );
    self freezecontrols( false );
    if ( isdefined( owner.at.lanes[index] ) )
        self setorigin( atb_ground( owner.at.lanes[index] + owner.at.layout.right * s ) );
    if ( c.mode == 4 )
    {
        // STATIC: on the spot picked while parking (or a new one), not on the lane
        spot = self.at_static_spot;
        if ( !isdefined( spot ) )
            spot = atb_static_spot( self );
        if ( isdefined( spot ) )
            self setorigin( spot );
        was_roam = true;
        rpos = self.origin;
        goal = rpos;
    }
    else if ( c.mode == 3 )
    {
        was_roam = true;
        rpos = self.origin;
        goal = owner atb_roam_goal( owner.at.layout, rpos, c.anti );
        next_switch = now + atb_interval( c ) * 2000;
    }

    for ( ;; )
    {
        wait dt;
        if ( !isalive( self ) )
            continue;
        c = owner.at.botcfg;
        layout = owner.at.layout;
        if ( !isdefined( owner.at.lanes[index] ) )
            continue;
        center = owner.at.lanes[index];
        fwd = layout.fwd;
        right = layout.right;
        now = gettime();

        if ( isdefined( self.at_relocate ) && self.at_relocate )
        {
            // killed: hidden under the new spot for the respawn delay, then back on the lane
            self.at_relocate = false;
            s = atb_spawn_offset( layout, center, c.half );
            dir = dir * -1;
            jump_t = -1;
            if ( crouched )
            {
                crouched = false;
                self setstance( "stand" );
            }
            roam_spot = undefined;
            if ( c.mode == 4 )
                roam_spot = atb_static_spot( self );
            else if ( c.mode == 3 )
                roam_spot = scripts\mp\aimtrainer\_at_arena::ata_random_ground( 6 );
            if ( isdefined( roam_spot ) )
                spot = roam_spot;
            else
                spot = atb_ground( center + right * s );
            self.at_respawn_pos = spot;
            self atb_input( 0, 0 );
            self atb_jump_button( false );
            delay = at_clamp( getdvarfloat( "at_bot_delay" ), 0, 5 );
            if ( delay >= 0.05 )
            {
                self hide();
                self atb_link_to( spot - ( 0, 0, 128 ), yaw );
                wait delay;
                self atb_unlink();
                // the lane may have moved while it waited (settings changed)
                if ( !isdefined( roam_spot ) && isdefined( owner.at.lanes[index] ) )
                {
                    center = owner.at.lanes[index];
                    spot = atb_ground( center + owner.at.layout.right * s );
                }
            }
            self setorigin( spot );
            self setvelocity( ( 0, 0, 0 ) );
            self show();
            self.at_dead = false;
            next_switch = gettime() + atb_interval( c ) * 1000;
            rpos = spot;
            returning = false;
            if ( was_roam )
            {
                goal = rpos;
                if ( c.mode == 3 )
                    goal = owner atb_roam_goal( owner.at.layout, rpos, c.anti );
                next_switch = gettime() + atb_interval( c ) * 2000;
            }
            continue;
        }

        // ---- lanes <-> free roam / static (live editor): walk over, no teleport
        roam = c.mode >= 3;
        if ( roam != was_roam )
        {
            was_roam = roam;
            rpos = self.origin;
            if ( roam )
            {
                returning = false;
                goal = rpos;
                if ( c.mode == 3 )
                    goal = owner atb_roam_goal( layout, rpos, c.anti );
                else
                {
                    // switched to STATIC: walk to a random spot, then stand there
                    p = atb_static_spot( self );
                    if ( isdefined( p ) )
                        goal = p;
                }
                next_switch = now + atb_interval( c ) * 2000;
            }
            else
            {
                s = at_clamp( vectordot( at_flat( self.origin - center ), right ), c.half * -1, c.half );
                returning = true;
            }
        }

        // ---- direction
        if ( roam && c.mode == 4 )
        {
            // STATIC: goal stays put (the bot stands once it is there)
        }
        else if ( roam )
        {
            if ( now >= next_switch || distance2d( rpos, goal ) < 8 )
            {
                goal = owner atb_roam_goal( layout, rpos, c.anti );
                next_switch = now + atb_interval( c ) * 2000;
            }
        }
        else if ( c.mode != 0 && now >= next_switch )
        {
            dir = atb_pick_dir( owner, dir, right, c.anti );
            last_switch = now;
            next_switch = now + atb_interval( c ) * 1000;
        }
        if ( c.mode == 2 && !roam )
        {
            if ( self atb_is_aimed_at( owner ) )
            {
                if ( aimed_since < 0 )
                    aimed_since = now;
                if ( now - aimed_since >= react_delay && now - last_switch > 150 )
                {
                    dir = dir * -1;
                    last_switch = now;
                    aimed_since = -1;
                    react_delay = randomfloatrange( 0.16, 0.3 ) * 1000;
                    next_switch = now + atb_interval( c ) * 1000;
                }
            }
            else
                aimed_since = -1;
        }

        move_dir = right * dir;
        if ( roam )
        {
            to_goal = at_flat( goal - rpos );
            if ( length( to_goal ) > 1 )
                move_dir = vectornormalize( to_goal );
            rpos = atb_step( rpos, goal, c.speed * dt );
            target = atb_ground( rpos );
        }
        else
        {
            s += dir * c.speed * dt;
            if ( s > c.half )
            {
                s = c.half;
                dir = -1;
            }
            else if ( s < c.half * -1 )
            {
                s = c.half * -1;
                dir = 1;
            }
            lane_pt = center + right * s;
            if ( returning )
            {
                to_lane = at_flat( lane_pt - rpos );
                if ( length( to_lane ) > 1 )
                    move_dir = vectornormalize( to_lane );
                rpos = atb_step( rpos, lane_pt, c.speed * 1.5 * dt );
                if ( distance2d( rpos, lane_pt ) < 4 )
                    returning = false;
                target = atb_ground( rpos );
            }
            else
                target = atb_ground( lane_pt );
        }

        // ---- verticality
        if ( c.jump_level > 0 && jump_t < 0 && now >= next_jump )
        {
            jump_t = 0;
            jump_base = self.origin[2];
            jump_checked = false;
            next_jump = now + atb_jump_interval( c.jump_level ) * 1000;
            if ( crouched )
            {
                crouched = false;
                self setstance( "stand" );
            }
            self atb_jump_button( true );
        }
        if ( c.crouch && jump_t < 0 && now >= next_crouch )
        {
            crouched = !crouched;
            if ( crouched )
                self setstance( "crouch" );
            else
                self setstance( "stand" );
            next_crouch = now + randomintrange( 150, 400 );
        }

        want_z = target[2];
        jumping = false;
        if ( jump_t >= 0 )
        {
            // second frame of the jump: let go of the button; if the engine kept the
            // bot glued to the ground, lift it 2 units so it leaves the floor this time
            if ( jump_t > 0 && !jump_checked )
            {
                jump_checked = true;
                self atb_jump_button( false );
                if ( self.origin[2] - jump_base < 1 && self isonground() )
                    self setorigin( self.origin + ( 0, 0, 2 ) );
            }
            jump_t += dt;
            h = v0 * jump_t - 0.5 * gravity * jump_t * jump_t;
            if ( h <= 0 && jump_t > 0.1 )
                jump_t = -1;
            else
            {
                jumping = true;
                want_z = at_max( jump_base, target[2] ) + h;
            }
        }

        // ---- facing (a STATIC bot that stands on its spot always faces you)
        standing = roam && c.mode == 4 && distance2d( rpos, goal ) <= 1;
        if ( c.turn && !standing )
        {
            move_yaw = vectortoangles( move_dir )[1];
            step = at_clamp( at_angle_diff( move_yaw, yaw ), -45, 45 );
            yaw = yaw + step;
            self setplayerangles( ( 0, yaw, 0 ) );
        }
        else
        {
            ang = vectortoangles( owner geteye() - self geteye() );
            yaw = ang[1];
            self setplayerangles( ( ang[0], ang[1], 0 ) );
        }

        // ---- move: velocity that lands on the target at the end of this frame
        flat = at_flat( target - self.origin );
        if ( ( roam || returning ) && length( flat ) > 48 && !jumping )
        {
            // walked into something: carry on from where the bot is
            rpos = self.origin;
            if ( roam )
            {
                goal = rpos;
                if ( c.mode == 3 )
                    goal = owner atb_roam_goal( layout, rpos, c.anti );
                next_switch = now + atb_interval( c ) * 2000;
            }
            target = atb_ground( rpos );
            flat = at_flat( target - self.origin );
        }
        if ( length( flat ) > 96 && !jumping )
        {
            self atb_input( 0, 0 );
            self setorigin( target );
            self setvelocity( ( 0, 0, 0 ) );
            continue;
        }
        vel = flat * ( 1.0 / dt );
        cap = c.speed * 2 + 200;
        if ( length( vel ) > cap )
            vel = vectornormalize( vel ) * cap;

        // ---- stick input the same way, relative to where the bot looks (run animations)
        spd = length( vel );
        if ( spd < 8 )
            self atb_input( 0, 0 );
        else
        {
            n = vel * ( 1.0 / spd );
            self atb_input( vectordot( n, anglestoforward( ( 0, yaw, 0 ) ) ) * c.input, vectordot( n, anglestoright( ( 0, yaw, 0 ) ) ) * c.input );
        }

        vz = self getvelocity()[2];
        if ( jumping )
            vz = at_clamp( ( want_z - self.origin[2] ) / dt + gravity * dt * 0.5, -1000, 700 );
        self setvelocity( ( vel[0], vel[1], vz ) );
    }
}

// ------------------------------------------------------------------ damage

// self = attacking player. Hit handling: stats, hitmarker, damage number, sound
// and trainer health. Returns true when the bot is killed.
// Runs inside the damage callback: no waits.
atb_hit( bot, idamage, shitloc )
{
    if ( !isdefined( bot.at_hp ) )
        bot atb_reset_health();

    now = gettime();
    headshot = isdefined( shitloc ) && ( shitloc == "head" || shitloc == "helmet" );

    self scripts\mp\aimtrainer\_at_run::atr_register_hit();
    self scripts\mp\aimtrainer\_at_hud::athud_hitmarker();
    self scripts\mp\aimtrainer\_at_hud::athud_damage_number( idamage, headshot );
    self at_snd( "hit" );

    if ( !isdefined( bot.at_life_start ) )
        bot.at_life_start = now;

    // unlimited: every point counts, the bot never dies
    if ( bot.at_hp_max <= 0 )
    {
        self scripts\mp\aimtrainer\_at_run::atr_add_damage( idamage );
        self scripts\mp\aimtrainer\_at_hud::athud_run_update();
        return false;
    }

    dealt = at_min( idamage, bot.at_hp );
    self scripts\mp\aimtrainer\_at_run::atr_add_damage( dealt );
    bot.at_hp -= dealt;
    if ( bot.at_hp > 0 )
    {
        self scripts\mp\aimtrainer\_at_hud::athud_run_update();
        return false;
    }

    self scripts\mp\aimtrainer\_at_run::atr_register_kill( now - bot.at_life_start );
    self scripts\mp\aimtrainer\_at_hud::athud_killfeed( bot, headshot );
    self at_snd( "kill" );
    playfx( level.at_fx["pop"], bot.origin + ( 0, 0, 40 ) );
    bot atb_reset_health();
    return true;
}

// a killed bot disappears and respawns somewhere else on its lane after the delay
atb_on_damage( bot, idamage, shitloc, vpoint )
{
    if ( isdefined( bot.at_dead ) && bot.at_dead )
        return;
    if ( isdefined( bot.at_relocate ) && bot.at_relocate )
        return;
    if ( self atb_hit( bot, idamage, shitloc ) )
    {
        bot.at_dead = true;
        bot.at_relocate = true;
    }
}
