# P4: how many cars can the standard depot look after in a day?

The question (Chase, 2026-12-29): with the standard depot as it is (30 fast chargers, 3 wash bays, 2 service bays,
the arm at the post), how large a ride-hail fleet can it keep serviced, with **no wait longer than 20 to 30 minutes for
a charge or a service**, while cars stay out earning until they really need to come home?

Status on 2026-12-29: **work in progress. No figure in this folder may be quoted yet.** The engine days run so far used
inputs and rules with faults listed below. The corrected days are being built.

## Two instruments

| instrument | what it is | speed | what it may be used for |
|---|---|---|---|
| the lab engine (`../p2_capacity/capacity_day.py`) | production's own OTTO-Q engine on a private replica, a tick every 5 simulated minutes | 45 to 75 min for a two-day run of 300 to 600 cars | every figure we publish |
| the fast model (`fast_model.c`, `fast_model.py`) | a minute-by-minute copy of the same depot, cars, demand and rules, without the engine | under a second a day | finding where to look: sweeps of fleet size, rules and inputs. Never published on its own |

`python3 fast_model.py check` compares the fast model with a finished engine day from the same 6 AM start.

## The pass mark

A fleet size passes when at least 95% of charges and washes start within 30 minutes of the car reaching the gate, no
car is left waiting at the end, and riders get at least 97% of the car-hours they ask for from 8 AM to 10 PM.

## Faults found in our own test rig (2026-12-29)

Found by reading the finished replicas and the engine's own functions; each has a finished or running day behind it. A
second, independent check of every row is still under way, so treat the sizes as first measurements.

| fault | effect on the number | where |
|---|---|---|
| A car that comes home at 79% can neither charge nor leave in the 80% what-if | 11.5% of the fleet's day lost at 300 cars, about 3% at 500 to 600 | `whatif_deploy_floor_75.sql`: each car's own ready line is copied at run start and stays at 80 |
| Cars are called home again for a wash they have just had | about a third of washes at 300 cars, 9 to 18% at 500 to 700 | `ottoq_recall_naive_threshold_v1`, wash group with no memory |
| Wash-night cars are all called in one step at 9 PM | about half of all waiting for a post that night | same rule |
| Night calls look for a free parking stall, never for a free post | the night queue is of our own making | `ottoq_plan_dispatch_tick`, recall phase |
| A lost first message makes a car look silent for hours, so it is called straight back | about 3% of departures | `ottoq_recall_naive_threshold_v1`, contact rung |
| A car called home for a serious fault never gets the repair | breaks house rule 9 | `twin.ottoq_sim_observe_asset` |
| A post stays blocked 8 to 9 minutes after each charge, about 7 of them only because the lab moves in 5-minute steps | about 11% of post capacity | two dials: `robotic_demate_seconds`, `cabin_robot_after_charge_lead_min` |
| Any number of cars can stand inside with no stall | every fleet above about 150 cars overfills the yard at night | `ottoq_place_unplaced_vehicles` |
| Overnight holds lock empty parking stalls | up to 88 of 101 stalls at 6 AM | `ottoq_plan_visit_itinerary` |
| Cars no rider asks for keep driving as if busy | overstates the charging a fleet needs | `twin.ottoq_sim_advance_deployed_telemetry` |
| The measured day starts with a nearly full fleet | flatters large fleets | the lab day's 6 AM start |

## Files

| file | what |
|---|---|
| `read_day.py`, `wait_table.py`, `curve.py`, `post_states.sql`, `surge_read.py` | read a finished engine day |
| `fast_model.c`, `fast_model.py`, `sweep.py`, `sweeps/` | the fast model and its sweeps |
| `engine_start.py`, `starts/` | a finished day's cars at 6 AM, so the fast model can start from the same place |
| `ridehail*.sql`, `whatif_*.sql`, `surge_*.sql` | what-if changes, applied to one lab replica only, never to production |
| `jobs_*.txt` | the runs, as queued |
| `results.jsonl`, `days.jsonl`, `surge.jsonl` | one row a run |

## Superseded

`capacity_curve.*` and every row of `wait_table.md` before the `rh6` rows: cars were called home at 45 to 80% battery,
which is not how a ride-hail fleet works. The `rh6` and `rh7` rows carry the faults above.
