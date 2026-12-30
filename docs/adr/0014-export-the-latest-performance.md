# 0014. Always remember the latest performance, and export it through the scripts

Date: 2026-12-30
Status: Accepted

## Context

What the pads play could only be kept by recording the track's MIDI output in
REAPER. The musician wants to play, then turn it into an editable MIDI item. A
JSFX can't create items.

## Decision

- The plug-in always records what its pads send, where it is sent. So an export
  is what was heard, and nothing needs arming.
- A performance begins when REAPER starts, stops or jumps forward, or after five
  seconds' pause while stopped. It replaces the last only once a note plays.
- Over a loop, only the last pass is exported. A pass stopped before half way
  round gives the full one before it, or stopping just after the loop comes
  round would lose the pass that was wanted. Passes with no notes are skipped.
- Notes are kept in beats from the start of the pass, and the pass carries its
  project time. The script turns that into a place in the project.
- The script asks and the plug-in answers, over gmem slots of their own, so a
  load isn't disturbed. The window's button only asks the background loader to
  do the same, so there is one path.
- The item goes on a new track. On the plug-in's own track, or inside its
  folder, the notes would play the pads again.
- The loader says what it can do in slot 31, so the window can tell when the
  scripts are older than the plug-in.

## Consequences

- Trying out a pad after stopping replaces the performance.
- The last 8,192 notes are kept; the script says how many were left out.
- Notes passed through, controllers and pitch bend aren't exported.
- The plug-in and the scripts must be released together.
- Kalibre runs these scripts but can't yet make tracks or items for them, so its
  copy has to wait for that.
