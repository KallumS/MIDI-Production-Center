# 0010. EEL2's names ignore case: the tests fold them, and no two may differ only by case

Date: 2026-11-19
Status: Accepted

## Context

EEL2 treats `P_ST` and `p_st` as one variable, in REAPER as everywhere.
The test interpreter (ADR 0007) didn't: it kept names as written. So three
bugs that REAPER plays were invisible to it, and all 137 checks passed:

- The pad record's stride `P_ST` and the stutter switch `p_st` were one
  variable. Reading the switch every block (`mpc_read_params`) set the stride
  to 0, so all 64 pads were the same record: whatever was transferred last,
  and in practice every pad empty. This is very likely the first REAPER try's
  "couldn't get it to play anything" (session log of 2026-09-24).
- `mpc_region_list(dst, maxn, S, E, rev)` had locals `s, e` for each note's
  start and end, the same variables as the region's `S, E`: the region moved
  to the first note it read, and a pad's play list came out wrong.
- `u_draw_minilist` had the same mix-up, drawing the pad's notes wrongly.

Found by Kalibre, which runs this JSFX through ysfx (REAPER's EEL2): the pads
stayed empty there although every test here passed.

## Decision

- The interpreter folds every name to lower case as it reads it (`eel2.py`),
  so the tests run the code as REAPER does.
- A static check (`jsfx.case_clashes`) fails on two spellings of one name:
  within a function (its parameters, locals and what it names) and across all
  globals. The suite checks that the checker catches all three kinds.
- The pad stride is `PAD_STRIDE`; the two functions' note start and end are
  `ns` and `ne`.

## Consequences

Tests that read the plug-in's variables by name look them up in lower case
(`g()` in `test_mpc.py`). A name may still be written in any case, but only one
way: `PAD` and `pad` can't both be used.
