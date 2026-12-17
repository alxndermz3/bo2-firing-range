/*
    Aim Trainer (firing_range) - bot spawn areas, the CLOSE / MIDDLE / FAR zone and
    the strafe lanes.

    Spawn areas are the Spawn_ empties of the map's collision FBX (Spawn_01, ...).
    bo2kit\spawn_areas.py writes them into _at_areas.gsc on every build. Bots only
    spawn inside the first area, standing on the ground found under the spot; they
    may strafe out of it afterwards. The box's height only sets where the ground
    search starts (its top) and how deep it may go (256 units under its bottom).

    The area is cut in three along the line from you to its middle: CLOSE is the
    third nearest to you, MIDDLE the second, FAR the last (at_bot_zone 0 / 1 / 2).
    Bot lanes run sideways across that line and are spread over the chosen third.
    FREE ROAM and STATIC (at_bot_move 3 / 4) use the whole area instead of a third.
    The line starts where you stand (a run starts from your spawn point, then it is frozen).
*/
#include maps\mp\_utility;
#include common_scripts\utility;
#include scripts\mp\aimtrainer\_at_util;

// ------------------------------------------------------------------ areas

ata_area( name, center, half, yaw )
{
    a = spawnstruct();
    a.name = name;
    a.center = center;
    a.hx = at_max( 8, half[0] );
    a.hy = at_max( 8, half[1] );
    a.top = center[2] + at_max( 8, half[2] );
    a.bottom = center[2] - at_max( 8, half[2] );
    a.yaw = yaw;
    a.ax = anglestoforward( ( 0, yaw, 0 ) );
    a.ay = anglestoforward( ( 0, yaw + 90, 0 ) );
    return a;
}

ata_init_areas()
{
    level.at_areas = scripts\mp\aimtrainer\_at_areas::ata_area_list();
    if ( level.at_areas.size == 0 )
        println( "Warm Up: no Spawn_ empty in the map, bots use lanes in front of the player" );
    else
        println( "Warm Up: bot spawn area " + level.at_areas[0].name );
}

ata_has_areas()
{
    return isdefined( level.at_areas ) && level.at_areas.size > 0;
}

// box coordinates of pos: x along the box's x axis, y along its y axis
ata_local( area, pos )
{
    d = at_flat( pos - area.center );
    return ( vectordot( d, area.ax ), vectordot( d, area.ay ), 0 );
}

ata_world( area, lx, ly, z )
{
    p = area.center + area.ax * lx + area.ay * ly;
    return ( p[0], p[1], z );
}

// the area pos is in, or undefined
ata_area_at( pos )
{
    if ( !ata_has_areas() )
        return undefined;
    for ( i = 0; i < level.at_areas.size; i++ )
    {
        l = ata_local( level.at_areas[i], pos );
        if ( at_abs( l[0] ) <= level.at_areas[i].hx && at_abs( l[1] ) <= level.at_areas[i].hy )
            return level.at_areas[i];
    }
    return undefined;
}

// pos moved into the area (margin units in from its sides); keeps the height
ata_clamp( area, pos, margin )
{
    l = ata_local( area, pos );
    mx = at_max( 0, area.hx - margin );
    my = at_max( 0, area.hy - margin );
    return ata_world( area, at_clamp( l[0], mx * -1, mx ), at_clamp( l[1], my * -1, my ), pos[2] );
}

// range of t where origin + dir * t is inside the area (2D, margin in from the sides).
// returns undefined if the line misses it
ata_span( area, origin, dir, margin )
{
    lo = -100000;
    hi = 100000;
    l = ata_local( area, origin );
    o = [];
    o[0] = l[0];
    o[1] = l[1];
    d = [];
    d[0] = vectordot( at_flat( dir ), area.ax );
    d[1] = vectordot( at_flat( dir ), area.ay );
    h = [];
    h[0] = at_max( 0, area.hx - margin );
    h[1] = at_max( 0, area.hy - margin );
    for ( k = 0; k < 2; k++ )
    {
        if ( at_abs( d[k] ) < 0.0001 )
        {
            if ( at_abs( o[k] ) > h[k] )
                return undefined;
            continue;
        }
        t1 = ( h[k] * -1 - o[k] ) / d[k];
        t2 = ( h[k] - o[k] ) / d[k];
        if ( t1 > t2 )
        {
            tmp = t1;
            t1 = t2;
            t2 = tmp;
        }
        lo = at_max( lo, t1 );
        hi = at_min( hi, t2 );
    }
    if ( lo > hi )
        return undefined;
    s = spawnstruct();
    s.lo = lo;
    s.hi = hi;
    return s;
}

// ------------------------------------------------------------------ ground

// Ground a standing bot can be put on at (x, y) inside the area, or undefined.
// Traces down from the top of the box to 256 units under its bottom and keeps the
// first floor (not a wall or steep slope) with room for a standing player above it.
// A spot under a low surface (a table) is looked for below it.
ata_area_ground( area, pos )
{
    floor_z = area.bottom - 256;
    start = ( pos[0], pos[1], area.top );
    for ( tries = 0; tries < 4; tries++ )
    {
        tr = bullettrace( start, ( pos[0], pos[1], floor_z - 64 ), false, undefined );
        if ( tr["fraction"] >= 1 )
            return undefined;
        g = tr["position"];
        if ( g[2] < floor_z )
            return undefined;
        if ( tr["fraction"] > 0 && tr["normal"][2] >= 0.7 && bullettracepassed( g + ( 0, 0, 4 ), g + ( 0, 0, 72 ), false, undefined ) )
            return g;
        start = g - ( 0, 0, 2 );
    }
    return undefined;
}

// ground under pos for anything the trainer moves: inside a spawn area it uses the
// area's search, elsewhere 128 up / 1024 down. Falls back to pos.
ata_ground( pos )
{
    area = ata_area_at( pos );
    if ( isdefined( area ) )
    {
        g = ata_area_ground( area, pos );
        if ( isdefined( g ) )
            return g;
    }
    trace = bullettrace( pos + ( 0, 0, 128 ), pos - ( 0, 0, 1024 ), false, undefined );
    if ( trace["fraction"] >= 1 )
        return pos;
    return trace["position"];
}

// random ground spot inside the first spawn area, or undefined after tries misses
ata_random_ground( tries )
{
    if ( !ata_has_areas() )
        return undefined;
    area = level.at_areas[0];
    for ( i = 0; i < tries; i++ )
    {
        lx = randomfloatrange( ( area.hx - 24 ) * -1, area.hx - 24 );
        ly = randomfloatrange( ( area.hy - 24 ) * -1, area.hy - 24 );
        g = ata_area_ground( area, ata_world( area, lx, ly, 0 ) );
        if ( isdefined( g ) )
            return g;
    }
    return undefined;
}

// ------------------------------------------------------------------ layout and zone

// lanes run across the line from your spot (frozen during a run) to the area's middle
ata_resolve()
{
    line = self.origin;
    if ( isdefined( self.at.running ) && self.at.running && isdefined( self.at.lock_pos ) )
        line = self.at.lock_pos;
    yaw = self getplayerangles()[1];
    if ( isdefined( self.at.running ) && self.at.running && isdefined( self.at.layout ) )
        yaw = self.at.layout.yaw;
    area = undefined;
    if ( ata_has_areas() )
    {
        area = level.at_areas[0];
        to = at_flat( area.center - line );
        if ( length( to ) > 32 )
            yaw = vectortoangles( to )[1];
    }

    l = spawnstruct();
    l.ok = true;
    l.line = line;
    l.yaw = yaw;
    l.fwd = anglestoforward( ( 0, yaw, 0 ) );
    l.right = anglestoright( ( 0, yaw, 0 ) );
    l.area = area;

    // depth range of the chosen third (distance from you along fwd)
    zone = at_clamp( getdvarint( "at_bot_zone" ), 0, 2 );
    near = 300;
    far = 1500;
    if ( isdefined( area ) )
    {
        span = ata_span( area, line, l.fwd, 48 );
        if ( isdefined( span ) )
        {
            near = at_max( 64, span.lo );
            far = at_max( near + 48, span.hi );
        }
    }
    third = ( far - near ) / 3.0;
    l.zone_near = near + third * zone;
    l.zone_far = l.zone_near + third;
    l.roam = getdvarint( "at_bot_move" ) >= 3;
    if ( l.roam )
    {
        l.zone_near = near;
        l.zone_far = far;
    }
    return l;
}

// lane index of count: its centre on the ground, spread evenly over the zone's depth
ata_lane_center( layout, index, count )
{
    depth = layout.zone_near + ( index + 0.5 ) * ( layout.zone_far - layout.zone_near ) / count;
    p = layout.line + layout.fwd * depth;
    if ( isdefined( layout.area ) )
        p = ata_clamp( layout.area, p, 32 );
    return ata_ground( p );
}

// sideways offsets on a lane where a bot may (re)spawn: inside the area, within the lane
ata_lane_spawn_span( layout, center, half )
{
    s = spawnstruct();
    s.lo = half * -1;
    s.hi = half;
    if ( !isdefined( layout.area ) )
        return s;
    span = ata_span( layout.area, center, layout.right, 24 );
    if ( !isdefined( span ) )
    {
        s.lo = 0;
        s.hi = 0;
        return s;
    }
    s.lo = at_clamp( span.lo, half * -1, half );
    s.hi = at_clamp( span.hi, half * -1, half );
    if ( s.lo > s.hi )
    {
        s.lo = 0;
        s.hi = 0;
    }
    return s;
}

// ------------------------------------------------------------------ markers
//
// Green on your spot, red on the four corners of the chosen zone (CLOSE / MIDDLE /
// FAR, or the whole area in free roam), so you can see where the bots will spawn. Markers are moved, not respawned,
// so changing a setting is smooth. _at_run::atr_apply_live decides when they show.

ata_markers_clear()
{
    if ( !isdefined( self.at.markers ) )
    {
        self.at.markers = [];
        return;
    }
    keys = getarraykeys( self.at.markers );
    for ( i = 0; i < keys.size; i++ )
    {
        if ( isdefined( self.at.markers[keys[i]] ) )
            self.at.markers[keys[i]] delete();
    }
    self.at.markers = [];
}

ata_markers_refresh( layout, wanted )
{
    if ( !wanted || !isdefined( layout ) )
    {
        self ata_markers_clear();
        return;
    }
    if ( !isdefined( self.at.markers ) )
        self.at.markers = [];

    self ata_marker( "you", layout.line, "glow_green" );

    depths = [];
    depths[0] = layout.zone_near;
    depths[1] = layout.zone_far;
    for ( k = 0; k < 2; k++ )
    {
        p = layout.line + layout.fwd * depths[k];
        lo = -200;
        hi = 200;
        if ( isdefined( layout.area ) )
        {
            span = ata_span( layout.area, p, layout.right, 8 );
            if ( isdefined( span ) )
            {
                lo = span.lo;
                hi = span.hi;
            }
        }
        self ata_marker( "zone_" + k + "_l", ata_ground( p + layout.right * lo ), "glow_red" );
        self ata_marker( "zone_" + k + "_r", ata_ground( p + layout.right * hi ), "glow_red" );
    }
}

ata_marker( key, pos, fx )
{
    pos = pos + ( 0, 0, 4 );
    if ( isdefined( self.at.markers[key] ) )
    {
        if ( distancesquared( self.at.markers[key].origin, pos ) > 1 )
            self.at.markers[key].origin = pos;
        return;
    }
    m = spawn( "script_model", pos );
    m setmodel( "tag_origin" );
    m thread ata_marker_fx( fx );
    self.at.markers[key] = m;
}

ata_marker_fx( fx )
{
    self endon( "death" );
    wait 0.05;
    playfxontag( level.at_fx[fx], self, "tag_origin" );
}
