# Cops & Robbers (working title) — Phase 1 offline prototype

A single-player, offline slice of the cops & robbers game planned in the
"Rob Run teardown and our cops & robbers game plan" doc. It covers one district,
three quick jobs, a home stash, AI police with heat, and the arrest and death rules,
plus the first pass at housing: a motel and apartments out on the highway that you can
rent and walk through room by room, and Pine County's land plots past them. Like Rob Run, the district
you rob is all targets: no house in Elm Hollow can be bought. There's no multiplayer yet.

## Run it
- Godot **4.7.2**, Compatibility renderer. Import `project.godot`, then press F5.
- Your progress saves to `user://save.json` (money, stash, gear, the bag you're carrying).
- Click once to capture the mouse. Esc frees it. F1 shows the controls in game.

## Controls
| | |
|---|---|
| WASD, Shift, C, Space | move, sprint, crouch, jump |
| E (hold) | use: pick locks, search, crack safes, cut alarm wires |
| F (hold) | the loud option: force a door or smash a car window with a crowbar |
| M | mask on or off |
| 1, right mouse, left mouse, R | draw the pistol, aim, shoot, reload |
| 2–5 | quick slots (a medkit heals) |
| H | hands up: surrender, so you're cuffed instead of shot |
| Tab | bag and gear (the inventory screen) |
| P | phone: jobs, who the buyers are, the shop |
| E at a car | get in your car, or hotwire a parked car you've broken into (F if you haven't searched it yet) |
| In a car | W gas, S brake then reverse, A/D steer, Space handbrake, E get out |

## The loop
1. **Gear up** at your garage (Unit 4, south side of the main street). The stash
   locker is at the back and the phone works from the workbench.
2. **Case the job.** Each house shows what you're walking into. A blue **SAFEHOME**
   yard sign means an alarm. Lit windows mean someone's home. On a parked car, a
   blinking red light on the dash means a car alarm.
3. **Hit it.**
   - A picked lock is quiet and doesn't trip the alarm.
   - A crowbar is fast and loud, and a forced door starts a 12-second alarm
     countdown. Get to the panel and cut the wires before it runs out.
   - Witnesses reach for their phone. Aim your gun at one to stop the call.
4. **Shake the heat.** Heat runs from 0 to 5, and each level brings more officers.
   - Break line of sight and stay hidden for about 16 seconds. After that, heat
     drops one level at a time.
   - If witnesses only ever saw your mask, take it off out of sight: masked-suspect
     heat drops by 2. That doesn't work once your face is known.
   - Cops cuff you up close. They only shoot at 3+ heat if you're holding a gun or
     have fired at them, and they always shoot at 5.
5. **Sell it on Route 9, face to face.** Nobody buys over the phone, and there's no van
   in town. Elm Hollow is where you rob; Route 9 is where you sell. Each buyer is a person
   in a real building, takes certain goods, and has only so much cash on hand (it builds
   back up over a few minutes):

   | Buyer | Where | Buys | Heat |
   |---|---|---|---|
   | Marty, Route 9 Pawn & Loan | first building out of town | electronics 70%, bags/shades/drills 60%, jewelry and your own gear 50% | none: there's a camera |
   | Nico | Sunset Motel, room 206 (WE BUY GOLD in the window) | jewelry and watches 85% | none |
   | Dale | Elm Court, 2nd floor storage room | anything stolen 55%, and the only one for store goods | up to 1 |

   They pay in a **cash envelope** that goes in your bag. It only becomes money in a stash,
   so you still have to get it home, and getting busted on the way loses it. The HUD shows
   cash you're carrying that isn't banked yet.
**Driving.** Your own car is parked on the street outside the garage. Driving it never
gets you heat on its own. Any parked car you've picked or smashed open can be hotwired
(hold for 2.5 s) and driven:
- **Reporting:** a stolen car is reported 90 seconds after you take it, or straight away
  if you set off its alarm. After that, any cop or cruiser that sees you in it runs the
  plate, and you get heat.
- **Cruisers:** with heat on you in a car, police come as cruisers instead of on foot.
  They drive the road grid (Elm Hollow's streets, Route 9, Ridge Rd) to where you were
  last seen and chase your car when they can see it.
- **Getting out:** once you're on foot, the nearest cruiser stops and an officer gets out.
- **Getting pulled out:** stop next to a cop with heat on you and he pulls you out of the
  car. Keep moving and nobody can.
- **Damage:** cars take damage in hard crashes, and gunfire mostly hits the car. At 0%
  the engine's dead.
- **After a bust:** your car is towed back to the garage, repaired.

6. **Get home and stash it.** You can't open a stash with any heat. Cash and envelopes
   become money when they go into a stash.

**Rules:** arrested = they take the bag's contents and fine you, and you keep your
gear. Killed = everything you carry is gone (bag, gear, quick slots). The stash is
always safe.

## Homes (first pass)
Both buildings are fully walk-in: no loading screens and no fades. You walk through the
door into the real room.
- **Sunset Motel**, in the Outskirts on Route 9 east of town. Two floors with 12 real,
  furnished rooms, each with a bed, a TV, a table, a closet and a bathroom. Walk in
  through the office (front desk, key board) or take the outside stairs to the upper
  walkway. Rent room 104 at the desk for $150. Your key opens that one door, and your
  4×4 stash is in the closet. The other eleven rooms are other renters'. Their doors
  stay locked to you, and a lockpick won't open them.
- **Elm Court**, the brick walk-up across Route 9 from the motel. It has three floors:
  - **Ground floor:** the lobby with the leasing desk, and units 1A and 1B off the
    lobby.
  - **Upper floors:** a stairwell climbs to the 2nd and 3rd floors. Each has a carpeted
    hallway, units A, B and C, a storage room and a laundry room. The shared doors
    (front, stairs, storage, laundry) open for anyone.
  - **Your unit:** lease 3B at the desk for $400, or buy it for $30,000. It has a
    bedroom with your 8×8 stash in the wardrobe, a bathroom, a living room, a kitchen
    and a workbench.
  - The other seven units are other tenants' and stay locked.
- **One rule for every home:** only your door opens for you, police don't come
  through it, and it won't open while you have heat. Close it behind you. Cash you
  put in a home's stash is banked, like at the garage. Sleep in the bed once and that's
  where you wake up after a bust or a death.
- **Elm Hollow is for robbing.** Every house there is a job and none is for sale;
  homes are out on Route 9 and in Pine County.
- **Pine County**, past the welcome sign: the land office with its plot map, gravel
  Ridge Rd, and five fenced plots. Lots 1 to 3 are owned and show the upgrade tiers
  (trailer, cabin and farmhouse; shed and barn; carport and garage). Lot 4 (a lot)
  and Lot 5 (a ranch) are for sale, with their build pads staked out.
- **Not in yet:** the weekly rent cycle, homes and barns on land pads, the county
  sheriff, and Harbor Lofts (it's modeled in the kit and waits for Downtown).

## Home add-ons
Add-ons are things you install in a home to earn while you're out. They're bought from
the **home panel**, a screen on the wall by the door inside your place (the laptop on
3B's workbench opens the same menu). The panel shows three columns: add-ons to buy,
upgrades for what you have, and how it's all running. So far there are crypto racks and
grow tables in Elm Court 3B. Room 104 at the motel has a panel too, but nothing fits
there. Racks and tables share one power meter (below).

### The crypto rack
- **Buying:** lease Elm Court 3B, then use the home panel by the door. A crypto rack
  costs $2,500, and 3B's bedroom has room for two.
- **Mining:** each rack holds four graphics cards and mines about one coin every
  4 minutes. Stand at the rack and press E to take the coins: they go into your bag on
  a cold wallet.
- **Cashing out:** a wallet is worth the coin count × today's coin price, which moves
  every few minutes (between $40 and $160). Cash it out at the Coin ATM in Route 9 Pawn
  & Loan for paper cash, less a 5% fee. It won't pay out while you have heat, and the
  cash has to be banked at a stash like any other loot.
- **Upkeep:** cards wear out in about 100 minutes of mining, and a dead card mines
  nothing. Buy spare graphics cards in the phone shop ($300). With one in your bag or in
  3B's wardrobe, hold F at the rack to swap it in.

### Grow tables
- **Buying:** $2,500 each from the panel. They're flood tables on steel frames with a light
  frame overhead, side by side under 3B's living room windows. There's room for two
  (3B's lounge is pushed back to make space).
- **Planting:** stand at a table with a seed pack and hold E. Packs are $150 in the phone
  shop, and one in your bag or in 3B's wardrobe is close enough. A pack plants six.
- **Growing:** under full light the plants are ready in about 16 minutes. You can watch
  them go from seedlings to full plants, then buds, then orange hairs when they're
  nearly done.
- **Water:** a watered table lasts about 8 minutes. Dry plants stop growing and start
  dying, and they're dead after 10 minutes without water. A plant that went dry yields
  less: three bags from a healthy one, fewer from one that suffered. Six healthy plants
  make 18 bags.
- **Harvest:** hold E when they're ready. The bags go in your bag, then the 3B stash if
  your bag is full; anything left over waits on the table.
- **Selling:** Nico (motel room 206) pays 70%, $42 a bag. Dale (Elm Court's 2nd-floor
  storage room, right downstairs) pays 45%, $27 a bag. Marty won't touch it.
- **The light:** press F to turn it down, which halves the growth, the water use and the
  power. The light goes off when nothing's alive on the table.

### Upgrades
Each upgrade is bought once per home and covers every table or rack in it. A raid takes
them along with the add-ons.

| Upgrade | Price | Does |
|---|---|---|
| Full-spectrum lights | $1,500 | Grow tables grow 30% faster (about 12 minutes) |
| Drip irrigation | $900 | A table's water lasts 3 times as long (about 24 minutes) |
| Bigger pots | $1,200 | One more bag from every healthy plant (24 from a table) |
| Rack cooling | $800 | Graphics cards wear out half as fast |
| Overclocking | $1,500 | Racks mine 25% more coins, and draw 25% more power |
| Meter bypass | $3,000 | A whole add-on more runs before the power company notices |

Table and rack upgrades show once you have one of those; the meter bypass shows once you
have any add-on.

### The power flag
Racks and grow lights draw power, and the first half-rack's worth is free (one and a
half with the meter bypass). Past
that, the power company starts to notice. You get warnings at 75% and 90%, and at 100%
the place is raided: every add-on and whatever is on it (coins, plants) is taken, but
your stash isn't touched. Press F at a rack for quiet mode (half the coins, half the
power) or at a table to turn its light down. The flag drains slowly when you're under
the limit. One quiet rack or one turned-down table never gets flagged; everything at full
speed (two racks and two tables) gets raided in about 29 minutes.

## Your character
- **First launch:** before anything else you make your criminal. A live 3D preview stands
  against a police lineup wall with height lines, and your street name goes up on the
  booking board. Drag (or Q / E) to turn them.
- **Options:** body (broad or slim, 8 skin tones), 6 faces, 13 hairstyles and 12 hair
  colours, 7 kinds of facial hair (stubble to full beard, using your hair colour), 6 tops,
  4 bottoms and 3 kinds of shoes in 14 colours, 6 kinds of headwear and 4 pairs of glasses.
  Hovering a tile or swatch tries it on; clicking picks it. Face, hair, facial hair, hat and
  glasses tabs zoom in on your face. Randomize rolls a whole new look and keeps the name.
- **Your street name** is 2 to 16 letters or numbers, and you can't start without one.
- **Changing it later:** the wardrobe in any home you rent or own (hold F at the stash)
  opens the same screen; Cancel leaves your look alone. Changes are free.
- **Kept:** the look is saved, and a new game keeps your character.
- **The ski mask** you wear on jobs covers your face, hair and beard.
- **Everyone else** is built the same way, so townspeople, buyers and cops each get their
  own face and hair instead of looking like clones.
- These are placeholder shapes built in code. The Meshy models replace them later.

## Land and the chop garage
- **Buying land:** the desk at the Pine County Land Office sells Lot 4 ($40,000, a lot
  with a home pad and a garage pad) and Lot 5 ($150,000, the ranch). Once you own one,
  the sign at its gate turns to PRIVATE PROPERTY.
- **Building:** with a lot of your own, the same desk sells a chop garage permit for its
  garage pad ($12,000). It goes up straight away: a steel garage with a 4 m roll-up
  door facing the gate, a two-post lift over the bay, tool chests, a workbench, shelves
  of tires and rims, a parts bin and a contracts board. It shows on your minimap.
- **The door:** drive up with no heat and it rolls up for you. With heat it stays shut,
  on foot or in a car: you'd be leading them to your land.
- **Contracts:** the board wants three parked cars, each with where it's parked and what
  it pays ($1,800 to $3,000). Mark one and it shows on your minimap. Hotwire it, lose
  any heat, drive it into the bay and get out, then hold E to hand it over. The buyer's
  driver leaves the pay in a cash envelope (bank it like any other), and a new contract
  goes up.
- **Stripping:** any other stolen car in the bay can be stripped (hold E for 6 s). The
  rims and the catalytic converter go in the parts bin, and sometimes the stereo too.
  You can also strip a contract car instead of handing it over. Marty pays 60% for parts
  ($288 for rims, $252 for a converter) and Dale pays 50%.
- **The car:** whether it's handed over or stripped, it's gone. A different car turns up
  in its old parking spot, locked, with nobody looking for it.
- **The parts bin** is the stash for your land: cash put in it is banked too.

## What's in this build
- **Elm Hollow:** 21 houses to rob (three layouts with full interiors), Elm Hollow Mart
  (register, shelves, back room, safe, clerk), the jeweler (locked: a mid-tier job for
  later), the police station, your garage, and parked cars.
- **Route 9 and Pine County:** the highway east past Route 9 Pawn & Loan, the Sunset Motel and Elm Court to
  the county line, the land office, Ridge Rd, five plots, pine woods, and a closed bridge at the
  far end.
- **Loot spots:** TV stand, kitchen, dresser, wardrobe and a safe in every house.
  Containers restock 6 minutes after you've emptied them.
- **Police:** cars arrive on the roads away from you and head to the last place you
  were seen. Officers search when they lose you and leave once the heat is gone.
  They open doors, except other renters' locked rooms and your own home.
- **Witnesses:** residents and the clerk notice trespassing, break-ins, masks in the
  store and drawn guns. Neighbors may call in loud noises.

## Look
The UI follows Rob Run's style: dark panels, condensed italic headings (Barlow
Condensed, open font license, in `art/fonts`), a lime accent, and rendered item icons on
rarity-colored tiles (common grey, uncommon green, rare blue, epic purple, cash green).
`tools/icons.py` renders every icon in Blender from simple models, sized to the item's
grid footprint, into `art/icons`.

The HUD has:
- a minimap with the police and the area they're searching
- a compass
- wanted stars
- an event feed with times
- a quick bar with icons
- a bag weight widget

The phone is drawn as a phone.

## The inventory screen (vs Rob Run)
Kept from Rob Run's equipment screen:
- Slots for the mask, armor and bag.
- Quick slots.
- Bags that come in sizes.

Added:
- A **grid bag** where items have real sizes. A TV is 4×3; a gold chain is 1×1.
  Press R to rotate an item while dragging it.
- **Weight per bag** (14 or 28 kg), with a slowdown past half full.
- **Value on every item**, plus totals for loot, cash and gear.
- A tooltip showing what each buyer pays for the item.
- A **HOT** corner on stolen goods.
- **Locking:** right-click an item and you'll never sell it by accident. This answers
  Rob Run's accidental-sale complaint.
- Shift+click quick-moves an item, and **Take all** (or E) empties a container into your bag.
- A drop preview while dragging: green if it fits, red if it doesn't.
- The bag always shows the full 8×6 grid, with the cells your bag lacks crossed out, so
  you can see what a bigger bag gets you.
- Armor keeps its damage between wears.
- The bag can only be swapped when it's empty.

## Buildings
All buildings, cars and props come from one Blender script, `tools/blender_kit.py`.
It's built in Higgsfield's hosted Blender (3D Jutsu):
https://higgsfield.ai/3d-jutsu/a92ab382-c395-486a-8271-cb7c883e8f55

The buyers update adds Route 9 Pawn & Loan (`KIT_pawn_shop`: false front, barred
windows, a wall-to-wall counter with a camera over it), a table and a standing spot by
the table in every motel room (`table_r###`, `host_r###`), and Dale's folding table in
Elm Court's 2nd-floor storage room.

The homes kit adds the motel (with all 12 rooms and the office built inside the
building), Elm Court (with its stairwell, hallways, laundry, storage and 8 units), Harbor Lofts, a FOR SALE sign (unused for now; for businesses on the market
later), the land office, the plot buildings (trailer,
cabin, farmhouse, shed, barn, carport, pole garage), plot stakes, ranch fence, pines,
the county sign and a road barricade.

Two marker conventions in the kit:
- A mesh role named `Ramp` is an invisible walkable slope under steps (the motel
  stairs, the trailer deck). Godot hides it and keeps its collision.
- `Steps` and `Wire` are drawn but get no collision. Indoor stairs (Elm Court) walk on a
  solid `StairCore` wedge under the treads.

Interiors get a lot of small lights (a ceiling light per room, plus hallway, stairwell
and laundry lights). `project.godot` raises the Compatibility renderer's light-per-object
limit from 8 to 16 (`rendering/limits/opengl/max_lights_per_object`) so long hallways
stay lit end to end.

The same script exports `art/district_kit.glb` locally (see `tools/export_kit.py`).

Each `KIT_*` node is one building. Empties named `M_*` mark the gameplay spots:
doors, loot, safes, alarm panels, the stash, residents and the clerk.
`scripts/world.gd` places the buildings and turns those markers into
interactive objects.

## Checks
```sh
godot --headless --editor --path . --import --quit
godot --headless --path . --fixed-fps 60 -s res://tests/smoke.gd -- --no-save
```
`--no-save` keeps the tests away from your real save. (The save/load check for homes
writes a throwaway file in the user folder and deletes it, and so does the one for buyers.) Expect 241 passing checks:
- the world, navigation, the inventory grid and weights
- real key input picking a lock
- looting, arrest vs death, banking, the shop and the mask trick
- alarm countdown → police response → cuffing → waking up at the garage
- a resident calling it in
- the stash refusing you with heat
- the motel's 12 room doors (the other 11 stay locked, even to a lockpick), renting
  room 104, heat keeping your door shut, police not opening it, physically walking
  into the room, the closet stash banking cash, the bed, and waking up in 104 after
  a bust
- Elm Court's 8 unit doors and 6 shared doors, leasing 3B, physically climbing the
  stairwell, a walkable path from the lobby to the 3rd-floor hallway, the 3B stash,
  and homes surviving a save
- no house in Elm Hollow for sale and every home outside it, the plot listings, the land
  office, and police paths from town to the motel, Elm Court and Pine County
- buyers: all three out on Route 9, no van and no phone selling, who buys what, walking
  into the pawn shop, Marty refusing you with heat, the deal screen, the envelope,
  cash on hand running out and building back, locked items never selling, envelopes
  banking, a bust losing one, Nico's door opening, walking routes from the garage to all
  three, and their cash surviving a save
- driving: your car outside the garage, real W/A/S keys driving, steering and braking,
  driving out of town up Route 9 to the pawn shop's lot, climbing a curb, crash damage,
  E to get out, hotwiring, the stolen-car report (after 90 s, or at once after an
  alarm), a cop running the plate, cruisers routing along the roads and catching up
  to you, an officer getting out when you're on foot, being pulled out when stopped
  (but not when moving), and your car towed home after a bust
- crypto: the 3B laptop doing nothing until you lease, buying a rack and where it
  stands, the two-rack limit, mining and card wear, taking coins onto a wallet, the
  wallet's value, dead cards mining nothing, swapping in a spare card, the Coin ATM
  (refusing with heat, the 5% fee, its cash banking), the price moving, racks surviving
  a save, the power flag rising, a raid taking the racks and leaving the stash alone
- grow tables and the home panel: seeds in the shop, 3B's panel by the door, room 104's
  panel (not yours yet), the panel opening add-ons and upgrades, nothing to upgrade
  until you own something, buying a table and the table upgrades appearing, where it
  stands, two tables side by side, walking up to one, planting six from the wardrobe,
  seedlings under a lit light frame, its power draw, growth and water use, a dry table
  hurting the plants, watering, ready in 16 minutes, buds showing, a smaller yield after
  a dry spell, harvesting into the bag, Nico's and Dale's prices (and Marty saying no),
  selling the harvest, 18 bags when kept watered, the light turned down, the three table
  upgrades and what they do, an upgrade only installing once, the meter bypass slowing
  the flag, plants dying of thirst and being pulled, tables and upgrades surviving a
  save, a raid taking the upgrades, and the motel panel saying nothing fits
- the character: every option building, the mask hiding the face, random looks staying
  valid, a broken saved look being cleaned up, the creator locking you in on first launch,
  the hair tab's styles and colours, hovering to try on and moving off to put it back,
  picking a hair, beard and jacket, the camera zooming on head tabs, refusing an empty
  name, the name on the booking board, confirming, the look kept and worn in the world,
  the wardrobe reopening it, cancel changing nothing, the parts bin not being a wardrobe,
  the dice keeping your name, the look surviving a save and a new game, and townspeople
  with different hair
- land and the chop garage: Lot 4 for sale with nothing on it, the land office screen,
  buying the lot and its sign changing, the garage permit, the garage standing on the
  garage pad, three contracts on the board, marking one, hotwiring it, the door staying
  shut with heat and rolling up without it, really driving the car through the gate and
  into the bay, getting out, the bay refusing with heat, handing it over for an envelope
  with the pay, the car coming back somewhere else with a new contract up, stripping a
  non-contract car into the parts bin, the parts prices at Marty's and Dale's, the bin
  opening, the door refusing you on foot with heat, everything surviving a save, and a
  new game putting the lot back on the market

Screenshots: `xvfb-run godot --path . -s res://tools/shots.gd --write-movie out/s.png --fixed-fps 10 -- --no-save`.
Homes screenshots (and a real walk up the motel stairs):
`xvfb-run -a godot --path . -s res://tools/homes_shots.gd -- out/homes --no-save`.
Driving screenshots: `xvfb-run -a godot --path . -s res://tools/drive_shots.gd -- out/drive --no-save`.
Buyer screenshots: `xvfb-run -a godot --path . -s res://tools/buyer_shots.gd -- out/buyers --no-save`.
Add-on screenshots (racks, the Coin ATM, the grow tables at each stage, the home panel and its menu, a weed deal):
`xvfb-run -a godot --path . -s res://tools/addon_shots.gd -- out/addons --no-save`.
Character creator screenshots: `xvfb-run -a godot --path . -s res://tools/creator_shots.gd -- out/creator --no-save`.
A sheet of every hairstyle, beard, hat, face and outfit: `xvfb-run -a godot --path . -s res://tools/look_preview.gd -- out/looks`.
Land and chop garage screenshots:
`xvfb-run -a godot --path . -s res://tools/chop_shots.gd -- out/chop --no-save`.
Single kit pieces: `xvfb-run -a godot --path . -s res://tools/kit_preview.gd -- out/kit KIT_motel KIT_barn`.

## Next (from the plan)
- Playtest and tune heat, police speed, loot values and add-on income.
- Chop garage upgrades: a tracker scrambler for contract cars, then a paint booth.
- Building on the other pads: a home, and a grow barn full of grow tables.
- Phase 2: mid-tier jobs (the jeweler with a drill, a warehouse, an armored truck) and
  more districts.
- Later: playable cops and multiplayer.

## Files
- `scripts/game.gd` — autoload run state: money, stash, gear, heat, the arrest and
  death rules, the buyers, homes and land, home add-ons (crypto racks and the coin
  price, grow tables, upgrades, the chop garage, the power flag and raids), the shop and saving.
- `scripts/items.gd`, `scripts/inv_grid.gd` — the item catalog and the grid inventory.
- `scripts/body.gd` — the character, built from a look (also used for townspeople and cops).
- `ui/creator_ui.gd` — the character creator.
- `scripts/world.gd` — builds the district from the kit, bakes navigation, and handles
  noise and busts. It also builds what's on your land and runs the contracts board,
  handing cars over and stripping them.
- `scripts/player.gd`, `cop.gd`, `police.gd`, `npc.gd` — the robber, officers, the
  dispatcher and witnesses.
- `scripts/vehicle.gd` — drivable cars (arcade handling, damage, the stolen-car clock)
  and the police cruiser AI; `world.gd` holds the road grid cruisers drive on.
- `scripts/interactable.gd`, `building.gd` — doors, loot, safes, alarms, cars, the
  stash and the buyers.
- `ui/hud.gd`, `ui/minimap.gd`, `ui/inventory_ui.gd`, `ui/phone_ui.gd` — the HUD and
  minimap, the bag and gear screen, and the phone.
- `ui/style.gd` — shared fonts, colors, panels, tabs, key hints and item tiles.
- `tools/icons.py`, `tools/blender_kit.py`, `tools/export_kit.py` — the Blender scripts
  for icons and buildings.
- `tools/ui_preview.gd`, `tools/shots.gd`, `tools/trailer.gd`, `tools/homes_shots.gd`,
  `tools/kit_preview.gd` — screenshot and video capture.
