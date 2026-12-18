# Taldramir, the Whispering Wood — reference

Our summary of Wowhead's walkthrough (author Serenal, updated 2026-12-13,
patch 1.60.1), read 2026-12-14 from a saved copy of the page:
https://www.wowhead.com/forever/guide/raids/taldramir-the-whispering-wood-legendary-walkthrough

Wowhead says it's mostly datamined: Parts 1, 2 and 4 confirmed in game, the
rest may change. When the guide updates, diff it against this and the data in
`modules/vault/taldramirdata.lua`.

## Basics
- Staff 266153: level 60, Priest / Shaman / Druid (Paladins can't use it).
- Stages: Twisted Bough of the World Tree 266151 (ilvl 62) → Bough of the
  World Tree 266152 → Taldramir 266153.
- No reputation or flight path requirement is mentioned. Underwater breathing
  is recommended (the Seed is at the bottom of the Well of Eternity).

## The chain
| Step | Where / who | IDs |
|---|---|---|
| Loot Twisted Bough, equip it | Nythus the Dreambound, Hyjal Summit | item 266151, npc 250078 |
| Saturated Power: get the Seed of the World Tree | Noruu, by the Mount Hyjal inn; seed at 74.4 36.4 | quest 94859, item 266217, npc 258908 |
| Communing with Dreamers | Elaren Stargrove, Stormrage Barrow Dens, Moonglade 66.8 59.6 | quest 94874, npc 258912 |
| Zavirax's story | Zavirax, nearby | npc 259021, quest unknown |
| The Book Thief: dispel spores, loot the book from the imp | | quest 95013, item 267307 |
| Make a Deal | Elaren | quest 95249, item 267309 |
| Undying Leaves: 25 Undying Leaf from Hyjal Summit | Zavirax | quest 94915, leaf ID unknown |
| Bough of the World Tree (stage 2) | not confirmed | item 266152 |
| Archimonde's Fall, solo | Battle for Mount Hyjal | npc 259590, quest unknown |
| Place the six vessels | Elaren | quest unknown |
| Awaken the Wisps → Nordrassil's Hope | | item 271789 |
| The Wild King, holding Nordrassil's Hope | Hyjal Summit final boss, 20-player | npc 256409 |
| Awaken Taldramir | | quest unknown |

## Vessels (crafter needs 300)
Letters of Recommendation are Bind on Equip, from each profession's vendor
at the Azeroth Commerce Authority (Redridge) or Durotar Supply and Logistics
(outside the Crossroads), after handing in a quest there.

| Profession | Letter | Recipe | Rare reagent | Vessel | Craft at |
|---|---|---|---|---|---|
| Alchemy | 268605 | 266132 | Peculiar Fungus 266138 | Blessed Moonwell Water 266144 | Jaedenar corrupt moonwell |
| Blacksmithing | 268606 | 266133 | Incendius' Fury 266139 | Dark Iron Brazier 266145 | any anvil |
| Enchanting | 268607 | 266134 | Scholomance Ritual Candle 266140 | Wisplight Lantern 266146 | Sacred Moonstone |
| Engineering | 268608 | 266135 | Radiant Power Crystal 266141 | Moongazer's Lens 266147 | anywhere |
| Leatherworking | 268609 | 266136 | Smoldering Hide of the Beast 266142 | Drums of Glory 266149 | anywhere |
| Tailoring | 268610 | 266137 | Hexxed Cloth 266143 | Shroud of Stars 266150 | anywhere |

Mats and quest items per vessel are in `taldramirdata.lua`. Oddities:
- Engineering's Radiant Power Crystal has two IDs: 268538 (the quest item)
  and 266141 (the reagent).
- The pylon puzzle uses Blue/Green/Red/Yellow Power Crystal
  (11184/11185/11186/11188), counts not given.
- Recipe sources (area): Blackmaw Hold, Blackrock Depths, Scholomance, The
  Shaper's Terrace, Upper Blackrock Spire, Sunken Temple.

## Still unknown
Quest IDs for Zavirax's story, Archimonde's Fall, placing the vessels and
Awaken Taldramir; the Undying Leaf item ID; the vessel letters' quests.
