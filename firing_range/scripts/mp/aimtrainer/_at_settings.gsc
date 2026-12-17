/*
    Aim Trainer - Game Settings: handling perks, bottomless clip / infinite
    reserve, and class changes applied in place.

    Weapons are never given or taken here: you always play your own
    Create-a-Class loadout. Picking a class in the pause menu (CHOOSE CLASS)
    gives it to you at once, without a respawn: the trainer arms the stock in-place path
    _globallogic_ui::menuclass uses for supply-station swaps
    (self.usingsupplystation), which runs _class::setclass + giveloadout.
    If that path did not run, the trainer runs the same two calls itself.
*/
#include maps\mp\_utility;
#include common_scripts\utility;
#include scripts\mp\aimtrainer\_at_util;

ats_apply_handling()
{
    if ( !isalive( self ) )
        return;
    if ( getdvarint( "at_handling" ) == 1 )
    {
        // Toughness (no flinch), fast swaps, unlimited sprint
        self setperk( "specialty_bulletflinch" );
        self setperk( "specialty_fastweaponswitch" );
        self setperk( "specialty_unlimitedsprint" );
        self.at.perks_set = true;
    }
    else if ( self.at.perks_set )
    {
        self unsetperk( "specialty_bulletflinch" );
        self unsetperk( "specialty_fastweaponswitch" );
        self unsetperk( "specialty_unlimitedsprint" );
        self.at.perks_set = false;
    }
}

// runs for the whole session
ats_class_watch()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        // menuclass reads and clears this flag on every class pick
        self.usingsupplystation = 1;
        self waittill( "changed_class" );
        waittillframeend;
        wait 0.05;
        if ( !isalive( self ) || !isdefined( self.pers["class"] ) || !isdefined( self.pers["team"] ) )
            continue;

        if ( !isdefined( self.curclass ) || self.curclass != self.pers["class"] )
        {
            self maps\mp\gametypes\_class::setclass( self.pers["class"] );
            self.tag_stowed_back = undefined;
            self.tag_stowed_hip = undefined;
            self maps\mp\gametypes\_class::giveloadout( self.pers["team"], self.pers["class"] );
        }

        // giveloadout clears perks: put the trainer's handling perks back
        self.at.perks_set = false;
        self ats_apply_handling();
        self iprintln( "Class applied" );
    }
}

// ammo modes, runs for the whole session
ats_fire_loop()
{
    self endon( "disconnect" );
    for ( ;; )
    {
        self waittill( "weapon_fired", weapon );
        if ( !isdefined( weapon ) )
            weapon = self getcurrentweapon();

        ammo = getdvarint( "at_ammo" );
        if ( ammo == 1 )
            self setweaponammoclip( weapon, weaponclipsize( weapon ) );
        else if ( ammo == 2 )
            self givemaxammo( weapon );
    }
}

// Snipers hold 99 rounds per magazine on this mod: that is in the weapon files the mod
// zone carries (zone_raw\mod\weapons, clipSize 99), so they show 99 and reload normally.
