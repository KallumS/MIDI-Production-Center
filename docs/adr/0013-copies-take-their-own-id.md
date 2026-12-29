# 0013. A copied instance takes an ID of its own

Date: 2026-12-29
Status: Accepted

## Context

A phrase is sent to an instance by its saved ID ([0002](0002-phrase-loading.md)).
Duplicating a track or plug-in copies the ID, so a phrase loaded into one
replaced the other's as well. That was accepted as rare, but duplicating a
track is an ordinary thing to do, and a phrase is lost without a word.

## Decision

- Each instance takes a token when it starts: a counter in gmem slot 40 plus a
  random fraction. It is never saved.
- Running instances list their token, ID and the time in 256 entries from gmem
  slot 62000, every block. An entry five seconds old counts as gone.
- When two have the same ID, the one with the higher token (the newer) takes
  another. This is checked every 16 blocks and before any load is accepted.
- A load that has been acknowledged is not taken again, so an instance that was
  bypassed doesn't pick up its copy's phrase when it runs again.

## Consequences

- Both must be running for a clash to be seen. Until then no phrase can be
  loaded either.
- Undo can bring the shared ID back; it is put right the same way.
- An instance reopened within five seconds of closing may get a new ID. That is
  harmless: the scripts look the ID up each time.
- Past 256 running instances, the rest aren't listed and behave as before.
