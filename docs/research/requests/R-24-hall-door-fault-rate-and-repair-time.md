# R-24 — Charging-hall stall doors: how often one sticks shut, and how long it takes to free

Filed 2026-12-04 by Claude Code. Not blocking: migration 0859 is applied with the labelled assumptions below.

`db/migrations/0859` lets a charging hall's stall door stick shut in the twin. While it is stuck, no car is seated at
that fast-charger post, and a car inside waits to leave until the door is freed. The doors are high-speed roll-up
doors, one per post (0850). They work, opening and closing for each car, in cold or wet air, and stand open in mild dry
air. Two numbers are assumptions. Please answer each with the value, the date or product it applies to, and a source
URL.

## The rate

1. How often a high-speed roll-up door (fabric or self-repairing curtain, industrial, in a high-cycle bay) fails so that
   it stays shut and cannot be opened from its controls. Give it as mean cycles between such failures, or failures per
   1,000 operating hours, and say which failure modes are in it: curtain out of its guides, drive or motor, encoder or
   limit switch, safety edge or light curtain stuck tripped, controller fault, power loss.
   Assumed: 0.05 per 1,000 working door-hours per door. At 30 doors working all day, that is about one stuck door a month
   at the depot.
2. Whether the makers publish any reliability figure beyond rated cycles. Found so far: up to 1,000,000 cycles a year and
   a 12-year life for one maker's high-speed door
   (https://efaflex.com/product-detail/high-speed-roll-up-door-efa-srt-ms-performance/, read 2026-12-04). That is a
   design life, not a failure rate.
3. How the rate changes with cold, wind and ice, if anything is published. The twin's doors work only in cold or wet
   air, so the rate applies only then.

## The repair

4. How long a trained site technician takes to get a stuck door open again: the typical case (reset a tripped safety
   device, re-feed a curtain into its guides, a manual release) and the slow case (a drive, motor or controller swap
   that needs a service visit). Assumed: 30 minutes for every case.
5. Whether these doors have a manual release that lets one person open the door by hand when power or the drive fails,
   and how long that takes. Found so far: self-repairing curtains re-enter their guides on the next cycle after a minor
   impact (https://www.rytecdoors.com/sites/default/files/documents/Turbo-Seal%20SR%20LIT100719.pdf, read
   2026-12-04). So a knock does not leave a door stuck, which is why 0859 does not model one.

## The charger while the door is stuck (verification)

6. In OCPP 2.0.1, when a central system sends ChangeAvailability (Inoperative) to an EVSE that has a transaction under
   way, does the charging station answer `Scheduled` and change its state only when the transaction ends? Please give
   the requirement number and the text. 0859 assumes yes, from a pull request that cites G03.FR.03 and G04.FR.04
   (https://github.com/EVerest/libocpp/pull/213, read 2026-12-04). For that reason 0859 leaves a post's charger in the
   state it is in while a car is inside, and sets it 'Unavailable' only when the post is empty.

## Not asked

What a stuck door costs in uptime is the twin's to measure, not this request's. The repair time and rate set what it
measures.
