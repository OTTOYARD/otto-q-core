# From the lab to the live twin

> **The figures in this file no longer count (2026-12-30).** They come from older rules. An independent check then found that cars with dirty
> sensors waited out in the city for hours, and that no table counted that wait. The rule is corrected in the code beside this file (rules 10),
> and the days are being played again. Until the new tables are here, quote no fleet size from this folder.

**Nothing on this page is applied. Each part needs Chase's go-ahead.** The capacity in `capacity.md` is what the depot does with OTTO-Q as the lab files make
it. Production's OTTO-Q does not do these things yet, so production would not reach that number today.

## 1. What OTTO-Q needs

In this order: first what breaks a house rule or misleads a reader today, then what makes the number. Each goes in as its own migration behind a dial that starts off, so it can
be switched on, measured and switched off again.

| # | change | where in the engine | lab file | what it needs from outside |
|---|---|---|---|---|
| 1 | The wait for a charger is timed from the gate, not from the call | `public.ottoq_kpi_charge_wait`, `ottoq_twin_kpi_board`, `ottoq_visit_outcomes` and what reads them: all use `ottoq_visit_needs.arrived_at`, stamped at the call | `score_day.py` shows how | nothing. Reporting only |
| 2 | A car called home for a fault gets the fault repaired | `twin.ottoq_sim_observe_asset` | `p4_traps.sql` | nothing |
| 3 | No random mark puts a car first or last in a line (rule 14) | `twin.ottoq_sim_observe_asset` | `p4_fair.sql` | nothing |
| 4 | A car stays in a service bay until its work can be done, no bay is held for a car that is not ready, and a bay is free when the job in it ends (rule 9). **A car that needs a bay takes an empty one before its charge and before a wash**, and a car that broke down inside the depot is never passed over for a deep clean still open. A second breakdown in the bay lengthens the stay. The service step looks at 140 cars and not 40, or a big depot's last cars are never seen | `twin.ottoq_sim_advance_service_flow`, `public.ottoq_decide_tick` (the post step, the needs card and the service step), `ottoq.ottoq_book_workflow_legs`, `ottoq.ottoq_stall_free_between` | `p4_bays.sql`, `p4_traps.sql` | nothing in the twin. At a real depot: the technician says when the work is done |
| 5 | A rider's report on a parked car asks for work of its own; a sensor clean the check measured is done | `ottoq.ottoq_rider_flag_indepot_sweep`, `public.ottoq_arch_raise_needs` | `p4_flags.sql`, `p4_fair.sql` | nothing |
| 6 | A parking stall held for a car that is elsewhere is given back; one lost message does not call a car home; a car that is parked while it still counts as "at the gate" is seen by the service step | `ottoq.ottoq_place_unplaced_vehicles`, `public.ottoq_recall_naive_threshold_v1` | `p4_traps.sql` | nothing |
| 7 | The yard never holds more cars than it has places | `twin.ottoq_sim_auto_dispatch_tick` | `p4_yard.sql` | a place for ready cars to wait away from the depot, by night and, for a large fleet, by day |
| 8 | **Every call home is an appointment for a charger that will be open**, and the charges of the next rush are spread over the quiet hours before it. A car is called to arrive up to 15 minutes before its charger opens, because 18 trips home in 100 run late. **In the cold a car keeps more battery for the way home**: what 90 minutes in traffic would use, and 1% (5% in mild air, about 10% at 0 °C) | new: `lab.appointments`, `lab.look_ahead`, `lab.hours_ahead`. In the lab they run inside the twin's telemetry step. In production they belong in OTTO-Q's decision step, so that a real depot runs them too | `p4_appointments.sql` | from each fleet: battery, place, and whether a rider is aboard, about once a minute; the hours riders are expected to ask for cars; **and the right to call a car home at a given minute**; how late cars really are |
| 9 | A wash on the car's own clock, on a visit it makes anyway; sensors cleaned while it is here | `ottoq.ottoq_derive_visit_needs`, `public.ottoq_arch_found_needs` | `p4_washes.sql`, `p4_fair.sql` | how often each owner wants a wash |
| 10 | Upkeep about once a quarter (rule 15), done ahead in the last tenth of it by a timetable: a job goes into an empty bay when no car known to need a bay would start later for it and riders have their cars; wheels are loaded for the cars that are here, and a set is rolled to the empty bay when its own is busy | `ottoq.ottoq_derive_visit_needs`, `public.ottoq_card_work_owed`, `public.ottoq_wheel_wall_load`, new: `lab.upkeep_next` | `p4_upkeep.sql`, `p4_bays.sql`, `p4_racks.sql` | the real intervals and job times: Chase's to set. **A new depot habit: a technician carries a wheel set to the other bay, about 10 minutes (assumed)** |
| 11 | A third small trouble code calls a car home when a service bay will be open for it, after 4 hours in any case. Today the engine calls it at once, bay open or not. A serious code still calls at once | `public.ottoq_recall_naive_threshold_v1`; new: `lab.codes_next` | `p4_bays.sql` | *and a question:* should a third small code (`dtc_debt_threshold`, 3) send a car to a bay at all? It makes 6.3 of the 16.6 jobs a day that come by themselves at 650 cars. Without it 2.0 in 100 of those jobs wait over 30 minutes at 700 cars, and not 5.4. Chase, and what each maker says about its small codes |

Change 8 makes most of the number, and its last column is the answer to "what must a partner connect": four readings and one permission. Changes 4 and 10 keep the two service bays from being what limits it.

## 2. What the twin's world needs

So that the live twin's day is the day that was measured: riders by hour (`ridehail_v1.sql`), miles and energy a car (`p4_road.sql`), a battery that is cooled while it charges (`p4_cooled_pack.sql`, finding
G186), two minutes to drive in and connect (`p4_plug_in.sql`), the Cybercab's battery (`p4_traps.sql`), rider reports through the whole day (`p4_flags.sql`), cars that meet traffic on the way home (`p4_late.sql`: the twin deals
each trip a delay and shows it, and never lets it delay the car). These change every live figure, so no figure from before
and after may stand side by side.

## 3. Hundreds of cars in the live twin

**Today, with no change to production:** the recorded day (cockpit repository, `/day.html`) plays a measured lab day, every car of it, in the twin's own 3D yard. It is a recording and says so.

**Live** needs parts 1 and 2 first, or the live twin will show a different depot from the one that was measured. Then:

| step | why | state |
|---|---|---|
| Add the cars: copies of the twin's own 116, in the same mix (`../p2_capacity/grow_fleet.sql` does it in the lab) | the engine reads a depot's fleet as the cars homed there | the lab file refuses to run outside the lab, on purpose. They would stand under the twin's partner names: Chase's decision |
| Take them out again by their home depot, never by deleting | runs already recorded point at them | as the engine does for the Benchmark depot's cars |
| A start that takes longer than 20 seconds | the start of a 300-car run is estimated at 23 to 33 s, and the request is cut at 20 | to build: start in the background |
| Start on a yard already at work, not all at once (`docs/RUN_START.md`) | 30 chargers filled in one tick on 2026-11-18 | `settle.py` does this in the lab |
| Release more cars a tick for that run (`deploy_release_per_tick_cap`) | production's 6 a tick lets out about 145 cars an hour at 300 cars and about 67 at 600; the busiest hour needs 64 at 650 cars with the yard limit, 124 to 149 without | a dial |
| Pause the learning jobs (786, 789, 790) or keep the run out of them | they would learn from a fleet that is not the depot's | a decision |
| Each car waits for its own stall in the yard's picture | at 600 cars one parked car in ten is drawn in another car's stall | built for the recorded day. The live twin's motion limits have to be met with it first |

At most 131 cars are inside at any moment, whatever the fleet, and all of them are drawn. The rest are out with riders, and the board counts them.
