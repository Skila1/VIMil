# VIMil

A standalone military career mod for VISE on PC. Report to Mile Zero Air Station, complete basic training and build a service record across three careers. You can change specialties without losing qualifications, vehicle unlocks or rank.

![Service terminal preview showing an air cargo assignment](docs/terminal.png)

## Install

Version 0.2.4 targets game build 1.0.2.1 and VISE ABI 1.1. Install [VISE](https://github.com/letilav0/VISE) and its standard Luau libraries first. No other career mod is required.

Close the game, extract the archive and open PowerShell in the extracted folder. Run `.\Install-VIMil.ps1`. The default runner is `%LOCALAPPDATA%\VODKA`. For another location, use `.\Install-VIMil.ps1 -Target 'D:\Games\VODKA'`.

Use `-WhatIf` to preview changes. Run the installer again to update. It backs up changed scripts under `VIMil-backups`. Use `.\Install-VIMil.ps1 -Uninstall` to remove the scripts and keep your record.

## First shift

1. Wait for the ready message about ten seconds after gameplay begins. Open **Service** with F6 or LB + Y and select **Mile Zero Air Station** for GPS.
2. Travel to the marker and select **Report for duty** within 150 m on dry ground. Selecting it farther away also routes you to the station. Old saves automatically switch HQ and retain service progress.
3. Start **Basic training** in **Academy**. Visit the three checkpoints on foot and return to HQ. This earns Private and unlocks the fleet.
4. Pick a specialty under **Career**. Try **Perimeter watch** in **Orders** for a first assignment without a vehicle. The terminal shows what's missing for locked orders and your next promotion.
5. Return to HQ between orders. End duty to release your issued vehicle and teammate. Your record persists across shifts, while active assignments and issued equipment are temporary.

| Action | Keyboard | Controller |
| --- | --- | --- |
| Toggle terminal | F6 | LB + Y |
| Field action with terminal closed | F5 | LB + X |
| Change tab | Left / Right | LB / RB |
| Select row | Up / Down | Left stick up / down |
| Confirm / back | Enter / Backspace | A / B |
| Simulator steering and climb | Arrow keys | Left stick |
| Decrease / increase throttle | Q / E | LB / RB |

## Mile Zero Air Station

HQ is fixed at the station point (-7177.9, -6867.5, 4.1) from the VISE world POI catalog. **Service** shows clearance and GPS destinations for each sector.

| Sector | Access |
| --- | --- |
| General gates, east checkpoint, HQ and north station | Everyone, including off duty |
| Motor pool | On duty from Private |
| Flight operations | On duty with a Pilot simulator pass while serving as Pilot, tier 2 Engineer while serving as Engineer, or any Sergeant or higher |
| Station command | On duty from Lieutenant |

Approach facing the door or gate with the terminal closed. VIMil checks the object ahead within 5 m on foot or 20 m in a vehicle. It requests an unlock and opening for approved access, or closure and locking for restricted access. It attempts to restore the previous state when you move 28 m away, end duty or unload the mod.

Five station points come from the game catalog. The east checkpoint was measured in-game at (-6533.4, -6552.6, 3.5). Guard recognition works beyond the base. The sector names, boundaries and clearance levels are gameplay choices. Physical doors have not been surveyed in-game. Detection requires a streamed object registered as a door. Scenery, scripted barriers and entrances outside the estimated perimeter may not respond. The mod logs the first encounter with each detected door in `vise.log` under `VIMil | Mile Zero`. Entries in `A.doors` in `vimil_station.luau` can assign a surveyed ID to a specific sector.

## Careers and fleet

Each specialty has five tiers at 0, 120, 400, 900 and 1,600 specialty XP. The Mesa, Bison and Mammatus trainer are free after basic training. Spend credits once to unlock each additional vehicle. Stand on foot at HQ facing clear ground to request delivery.

| Career | Field assignments | Additional vehicles |
| --- | --- | --- |
| Soldier | Perimeter watch, supply run, relief detail with a teammate | Patriot, APC |
| Engineer | Motor pool service, flight line refueling, recovery run | Brigade |
| Pilot | Flight check, practice flight, air cargo, rescue hover, jet navigation | Airmule, Cargobob, P-996 LAZER |

**Personnel** lets you muster a teammate at HQ. Request a briefing, have them follow on foot, hold position, patrol or dismiss them. Military recognition runs worldwide, including off duty and in vehicles. On first contact with the military faction, VIMil samples its attitude toward the player and requests Respect across the faction. It also monitors nearby military, Navy and Coast Guard NPCs for scripted combat against you. Local affiliations are restored as you leave. The faction setting is restored on mod reset or unload. This does not grant access to restricted doors or disable civilian and police reactions. Local orders unlock at Corporal. Commissioned greetings begin at Lieutenant.

### Refuel an aircraft

Issue the trainer, select Engineer and start **Flight line refueling**. Park at HQ, shut down the engine, exit and stand near the aircraft. Wait for connection, then press the field action once between 90% and 100%. Stay nearby until disconnection. Overfilling fails the job.

VIMil simulates fuel for its own aircraft. This gauge governs orders and does not modify the game's tank. Aircraft need at least 60% to start a flight order. Below 80% you can also pay 25 credits for a ground crew refill in **Fleet**.

### Earn flight clearance

![Flight simulator preview with alignment and speed targets](docs/simulator.png)

Select Pilot and complete simulator practice before taking the timed test. Keep the target centered and adjust throttle until the speed is in range. You can miss one gate, but you must pass the final approach. Level the wings as you approach the last gate.

Request the Mammatus, refuel and start **Flight check**. Fly through the gates and land back at HQ. This in-world check and the two simulator qualifications together earn enough Pilot XP for tier three.

## Promotions

Every 200 service XP adds a level. Rank also requires completed field assignments and qualifications. Basic training and simulator sessions earn XP but do not count as field jobs. At Staff Sergeant, pass four of five command questions to qualify for a commission.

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

Run `python tests/run.py` with the Luau CLI on PATH, or pass the path to the Luau executable as the first argument. The tests exercise career rules, field routes and the terminal in a simulated VISE host. Both images above are previews rendered from the display code with sample data.

Routes are relative to HQ and cannot detect every obstacle. Checkpoint placement and runway alignment still need an in-game survey. Recognition depends on supported NPC models. Live vehicle streaming, NPC behavior, controller bindings and flight handling still need an in-game test.

Licensed under [GPL-3.0](LICENSE). Game assets and the VISE runtime are separate and are not distributed here.
