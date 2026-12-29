# 0012. Play in order, and remember what each key was used for

Date: 2026-12-29
Status: Accepted

## Context

An outside review found notes that vanished and notes that hung, although
[0006](0006-note-scheduler.md) said stuck notes were structurally prevented.
That held only for the notes the pads made:

- `@block` acted on all of a block's incoming MIDI before playing any of it. A
  Gate pad pressed and let go within one block was cut before it had played:
  heard at 64 samples, silent at 512.
- A note-off was sent wherever a note-on *would now* go. If that had changed
  while the key was held (sampling ended, the key became a pad's note, Thru was
  turned off, the pad was given another note), the release went astray.
- Pass-through notes weren't in `SOUND`, so Panic couldn't stop them.
- A voice looked up its pad's play mode when released, so a held Loop pad
  changed to One Shot looped forever.
- A voice's play list held 4,096 notes, half of what a phrase may have.

## Decision

- `mpc_run_to(t)` plays every voice and sends every event before `t`. `@block`
  calls it before acting on each incoming note, and once for the rest of the block.
- `INKEY` records, per channel and note, what a key was used for when it went
  down. Its release goes to the same place. Pads are released by channel and
  note, not by note alone.
- A voice keeps the key and play mode it started with.
- Pass-through notes are entered in `SOUND` with an owner of their own. Panic,
  stopping REAPER and CC 120/123 silence them. Starting, looping, seeking,
  loading and sampling don't, since the key may still be held.
- A pad clicked and let go within one block is released in the next.
- 256 queue slots are kept for note-offs and pass-through, so a full queue
  drops new notes rather than releases.
- A play list holds 8,192 notes.

## Consequences

- The same performance gives the same notes at any buffer size; a test compares
  64, 512 and 4,096.
- A note-on and note-off at the very same sample still make no sound.
- Play lists take about 1.3M of the 8M memory slots JSFX has by default.
- In ysfx (which compiles real EEL2), 75 pad hits a second at 64-sample blocks
  went from about 3.8% to 4.7% of one core.
