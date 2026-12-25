# VIMil

A standalone military career mod for VISE on PC. Report to Mile Zero Air Station, complete basic training and build a service record across three careers. You can change specialties without losing qualifications, vehicle unlocks or rank.

![Service terminal preview showing an air cargo assignment](docs/terminal.png)

## Install

Version 0.6.3 targets game build 1.0.2.1 and VISE ABI 1.1. Install [VISE](https://github.com/letilav0/VISE) and its standard Luau libraries first. No other career mod is required.

Close the game, extract the archive and open PowerShell in the extracted folder. Run `.\Install-VIMil.ps1`. The default runner is `%LOCALAPPDATA%\VODKA`. For another location, use `.\Install-VIMil.ps1 -Target 'D:\Games\VODKA'`.

Use `-WhatIf` to preview changes. Run the installer again to update. It backs up changed scripts under `VIMil-backups`. Use `.\Install-VIMil.ps1 -Uninstall` to remove the scripts and keep your record.

## First shift

1. Wait for the ready message about ten seconds after gameplay begins. Press F6, LB + Y on foot or RB + Y in a vehicle and select **Service → Report for duty** anywhere, including inside a vehicle.
2. Select **Mile Zero Air Station** separately to set GPS when you want to visit HQ. Check-in leaves your current waypoint alone.
3. Start **Basic training** in **Academy**. Follow the GPS blip to the generator trailer on the apron. Run through the gold markers in order around the oval. Green dots preview the next marker. This earns Private and unlocks the fleet.
4. Pick a specialty under **Career**. Try **Perimeter watch** in **Orders** for a first assignment without a vehicle. The terminal shows what's missing for locked orders and your next promotion.
5. Return to HQ between orders. End duty to release your issued vehicle and teammate. Your record persists across shifts, while active assignments and issued equipment are temporary.

| Action | Keyboard | Controller |
| --- | --- | --- |
| Toggle terminal | F6 | LB + Y on foot, RB + Y in vehicles |
| Fixed-wing autopilot | F9 | RB + right-stick click (R3) |
| Field action with terminal closed | F5 | LB + X on foot, RB + X in vehicles |
| Change tab | Left / Right | D-pad left/right, also LB / RB on foot |
| Select row | Up / Down | Left stick up / down |
| Confirm / back | Enter / Backspace | A / B |
| Continue to advanced flight after the sixth gate | F5 | RB + X |

## Mile Zero Air Station

HQ is fixed at the station point (-7177.9, -6867.5, 4.1) from the VISE world POI catalog. **Service** shows clearance and GPS destinations for each sector.

| Sector | Access |
| --- | --- |
| General gates, east checkpoint, HQ and north station | Everyone, including off duty |
| Motor pool | On duty from Private |
| Flight operations | On duty with basic flight clearance while serving as Pilot, tier 2 Engineer while serving as Engineer, or any Sergeant or higher |
| Station command | On duty from Lieutenant |

Approach facing the door or gate with the terminal closed. VIMil checks the object ahead within 5 m on foot or 20 m in a vehicle. It requests an unlock and opening for approved access, or closure and locking for restricted access. It attempts to restore the previous state when you move 28 m away, end duty or unload the mod.

Five station points come from the game catalog. The east checkpoint was measured in-game at (-6533.4, -6552.6, 3.5). Guard recognition works beyond the base. The sector names, boundaries and clearance levels are gameplay choices. Only a subset of entrances have been observed in-game. Detection requires a streamed object registered as a door. Scenery, scripted barriers and entrances outside the estimated perimeter may not respond. The mod logs the first encounter with each detected door in `vise.log` under `VIMil | Mile Zero`. Entries in `A.doors` in `vimil_station.luau` can assign a surveyed ID to a specific sector.

## Careers and fleet

Each specialty has five tiers at 0, 120, 400, 900 and 1,600 specialty XP. The Mesa, Bison, Lifta forklift and Mammatus trainer are free after basic training. Spend credits once to unlock each additional vehicle. Stand on foot at HQ facing clear ground to request delivery.

| Career | Field assignments | Additional vehicles |
| --- | --- | --- |
| Soldier | Perimeter watch, convoy training, cargo transport, armed escort and relief detail | Patriot, APC |
| Engineer | Motor pool service, flight line refueling, recovery run | Brigade |
| Pilot | Basic and advanced flight, air cargo, rescue hover, jet maneuvers | Airmule, Cargobob, P-996 LAZER |

**Personnel** lets you muster a teammate at HQ. Request a briefing, have them follow on foot, hold position, patrol or dismiss them. Military recognition runs worldwide, including off duty and in vehicles. On first contact with the military faction, VIMil samples its attitude toward the player and requests Respect across the faction. It also monitors nearby military, Navy and Coast Guard NPCs for scripted combat against you. VIMil requests reduced alertness for military NPCs showing suspicion. Local affiliations are restored as you leave. The faction setting is restored on mod reset or unload. This does not grant access to restricted doors or disable civilian and police reactions. Local orders unlock at Corporal. Commissioned greetings begin at Lieutenant.

### Forklift cargo

Drive a Lifta anywhere, including off duty. You can also issue one from **Fleet** after basic training. Stop with the forks facing a loose object or empty vehicle, then press **RB + X** or **F5**. Use **D-pad up/down** or the keyboard arrow keys to adjust height. Stop on clear ground and press the same action again to place the load. Exiting releases it too.

The lock moves one load with the forklift regardless of mass. It temporarily disables load collision, so leave room around the whole load. The Mile Zero stair frame has a dedicated pickup reach of 7 m. Other mobile stairs need a separate object or vehicle handle. Scenery baked into the airport cannot be picked up.

### Soldier convoys

Select Soldier after basic training. Take the driver's seat of an issued road vehicle at Mile Zero HQ, stop and leave about 35 m clear behind you. Wait for both crews to assemble before moving.

| Menu | Assignment | Role | XP |
| --- | --- | --- | --- |
| Academy | Convoy training | Lead two Mesa crews around the apron | 120 |
| Orders | Convoy / Drive the load | Drive the Bison or Brigade with two armed escorts | 240 |
| Orders | Convoy / Escort cargo | Lead an NPC supply truck and a rear guard | 280 |

Follow the markers in single file. Stop at each marker and let the column close up. A gap above 38 m pauses checkpoint credit. Losing a driver, losing a vehicle or leaving a gap above 160 m for 30 seconds ends the assignment.

Both operational routes attempt a robbery after the first checkpoint. Hostile police and other attackers can trigger a response in any convoy. The crews request a ground team, Buzzard helicopter and LAZER jet. Air support avoids firing the pilot's weapons close to the convoy. The response is local to the assignment and leaves the player's wanted level alone.

### Controller flight maneuvers

Bottcher 015A, Bottcher 020 and Airmule disable stick-triggered rolls and corkscrews. Both Bottchers use a slower boost ramp and a 2x speed limit. Their escorts stage farther out to clear the wings.

In a fixed-wing aircraft, push the left stick hard left or right, let it return to center, then flick it in the same direction within 0.34 seconds. This performs a barrel roll in that direction. Tap **RB** with the second flick for a climbing double corkscrew. Holding the stick out, changing direction without centering or a partial release cannot trigger a roll.

After activation, **hold A** to keep rolling in the same direction. Release A to finish the current turn and recover the entry angle. During a roll, A takes priority over boost. Release A before using boost after a roll.

Fully retract the landing gear before either roll. Lowering the wheels during a held roll ends the sequence after the current rotation. Fly at least 30 m/s and allow 55 m above the ground for a roll or 100 m for the corkscrew. Both maneuvers return to the pitch, bank and heading you had at the start. The camera follows your position while keeping the viewing angle, tilt, offset and field of view captured at the second flick. It blends back to the normal flight camera afterward. The terminal blocks gesture input. Use the autopilot toggle to interrupt a maneuver.

### Jet boost and post-stall control

In normal jet flight above 35 m, hold **full RT + A** for 0.2 seconds to light the afterburner. Thrust builds over several seconds with a blue-white exhaust burst. Release A or ease RT below 98% to coast. Speed drops by 14 m/s each second, about 39 seconds from full boost back to cruise. Hold LT to brake faster, or use full RT + A again to resume boosting. Rolls and RB controls remain available during the coast. Boost increases speed along the current velocity vector. It does not rotate the jet or steer toward its nose. The LAZER requests 676 m/s to allow for drag. A live test measured 656–657 m/s at full boost against a reference of 130 m/s. A running engine, fuel in the game tank and a nonempty VIMil reserve (where applicable) are required. The exhaust glow uses the measured nozzle depth with an aft offset. It is hidden when viewed from in front.

Hold R3 to look behind without interrupting boost or coast. RB + R3 toggles autopilot. Boost and coast use stabilized steering above 185 m/s. The controller remains active down to 150 m/s to avoid abrupt switches. Powered jets also ease into stabilized manual flight at 1,450 m and hand back to normal physics below 1,250 m. Use the left stick to bank and pitch, RT to accelerate and LT to slow down. A gentle climb limit starts above 5,400 m and levels off at 6,250 m. Above 1,325 m a chase camera keeps the incoming camera distance and field of view through turns and supports right-stick look. Below 1,125 m the normal camera returns. A far-west warning beyond X −13,000 is advisory only. The game engine's hard world boundary remains unverified.

With both pilot and jet weapons unselected and at least 90 m of clearance, hold **RB** for a third of a second. The jet keeps its incoming velocity as you rotate the nose. Pull the left stick back to pitch up, push forward to pitch down, or move sideways to yaw. Release RB and use **RT** for normal thrust or **full RT + A** for an afterburner launch along your new heading. Without either input, the jet automatically recovers after two seconds.

| While holding RB | Maneuver |
| --- | --- |
| Left stick | Steer the nose freely |
| D-pad up | Cobra, a 115° pitch-up and recovery |
| D-pad down | Kulbit, a tight 360° backflip |
| D-pad left | J-turn, a 180° reversal |
| D-pad right | Flat spin until RB is released |

The first three moves finish their rotation before redirecting thrust. The flat spin stops on release. All four retain incoming momentum during rotation. RB shortcuts still work with Y, X and R3. Use a quick RB press on the second stick flick for a double corkscrew. Holding RB first enters vector control. Boost and post-stall modes disengage autopilot and release control near the ground.

### Fixed-wing autopilot

After takeoff, close the menu and press **F9** or hold **RB and click the right stick**. Without a map pin, the aircraft levels out and holds its heading and cruise altitude. Place or change a waypoint on the map for GPS guidance. The HUD shows distance and switches to **ORBIT** on arrival. Set a new waypoint to leave the holding pattern.

Autopilot checks altitude and casts forward, downward and wingtip probes to climb or turn away from detected obstacles. It can miss unloaded objects, thin obstacles or fast traffic. Stay ready to take over. Use the toggle again, deflect the left stick or press a directional flight key to resume manual control. Autopilot disengages on touchdown, pilot exit or repeated failed terrain scans. Takeoff and landing remain manual.

### Automatic jet escort

Take the pilot seat of a P-996 LAZER, Nimbus, Shamal, Bottcher 020 or Bottcher 015A. Stay airborne at 30 m/s or more for 1.5 seconds to call two Navy pilots. Below 65 m above terrain, fully retract the landing gear first. Ground speed alone never triggers the escort. This works on or off duty, including in jets acquired outside VIMil.

VIMil verifies both pilot seats. The left and right jets follow turns, climbs and dives with the same 0.32 and 0.44 second delays, shortened at high speeds. With gear up they stay in formation on low passes and pull up individually for terrain. Below 65 m with gear down or moving, or on touchdown, they climb away for eight seconds. Retract the gear or climb above 100 m to rejoin after a breakaway.

**Support fire** follows your attack on a detected entity. The pilots check the target, separation and firing path before issuing a burst. They hold fire if a friendly is too close to the target or between them and it. VIMil requests protection for the three aircraft and their occupants against damage from the player’s relationship group. This can include other NPCs in that group. Aircraft collisions are enabled once each pilot takes position. No blanket aircraft invincibility is applied.

**Service → Jet escort** toggles the escort for this session. Toggle off and back on to retry in the air. The runner log reports **piloted escorts 2/2**, damage filter status, support orders, formation error, altitude, measured travel speeds and breakaway events. The travel values are listed in lead, left and right order.

### Refuel an aircraft

Issue the trainer, select Engineer and start **Flight line refueling**. Park at HQ, shut down the engine, exit and stand near the aircraft. Wait for connection, then press the field action once between 90% and 100%. Stay nearby until disconnection. Overfilling fails the job.

VIMil simulates fuel for its own aircraft. This gauge governs orders and does not modify the game's tank. Aircraft need at least 60% to start a flight order. Below 80% you can also pay 25 credits for a ground crew refill in **Fleet**.

### Running the generator oval

Basic training starts near the trailer generator at (-7060, -6905). As the apron loads, VIMil checks ground height and tests each of 16 segments for obstacles at two heights. It tries different widths around the same equipment. If every path is obstructed, clear nearby vehicles and try again. Complete the lap without stopping at each marker. You can replay the course after qualifying, with no duplicate qualification pay.

### Flight Academy

1. Complete foot training, select **Pilot** and find clear pavement at Mile Zero. Open **Academy → Mammatus flight course**. On foot, face the open runway for a fully fueled loan. You can also sit in the pilot seat of a matching aircraft, or use a qualifying Fleet issue. Return any unrelated Fleet vehicle first.
2. Use the game's aircraft controls. Takeoff starts the timer and sets the course heading. Fly through six gold rings in sequence. Green dots show the next ring. If you miss one, circle back. There is no timeout.
3. At the last ring, **F5 or RB + X** starts eight advanced gates from your current position and heading. Otherwise, return to Mile Zero. You can turn back at any point during either lap.
4. Land within the station and stop below 3 m/s for two seconds. Landing early cancels an unfinished basic lap. After the sixth ring, landing keeps the basic result even if you started advanced. Finish all eight advanced gates before landing for the bonus.
5. The first Mammatus pass gives 400 Pilot XP and unlocks the **LAZER jet course**. A training loan does not transfer ownership. The jet's advanced gates check a 12° climb, 8° dive, 85 m/s pass, pull-up and level exit. The Academy tracks best times separately by aircraft and lap.

## Promotions

Every 200 service XP adds a level. Rank also requires completed field assignments and qualifications. Foot training awards XP once. Completed flights count as field jobs. At Staff Sergeant, pass four of five command questions to qualify for a commission.

| Rank | Service XP | Field jobs | Qualification |
| --- | ---: | ---: | --- |
| Recruit | 0 | 0 | None |
| Private | 100 | 0 | Basic |
| Corporal | 300 | 1 | Basic |
| Sergeant | 650 | 3 | Basic |
| Staff Sergeant | 1,100 | 5 | Basic |
| Lieutenant | 1,650 | 8 | Command |
| Captain | 2,400 | 12 | Command |
| Major | 3,400 | 17 | Command |
| Colonel | 4,600 | 23 | Command |
| General | 6,000 | 30 | Command |

## Testing and limitations

Run `python tests/run.py` with the Luau CLI on PATH, or pass the path to the Luau executable as the first argument. The tests exercise career rules, field routes and the terminal in a simulated VISE host. The terminal preview uses sample data.

Flight routes follow the takeoff heading and cannot detect every obstacle. The oval uses local collision checks, not a full surveyed fence map. In-game course placement and the visibility of military suspicion indicators still need visual confirmation.

Licensed under [GPL-3.0](LICENSE). Game assets and the VISE runtime are separate and are not distributed here.
