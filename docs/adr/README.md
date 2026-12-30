# Architecture decision records

Each file records one significant decision: the situation, what was decided,
and what it costs. They are never rewritten after the fact - if a decision
changes, add a new record that supersedes the old one and mark the old one's
status.

| # | Decision | Status |
| --- | --- | --- |
| [0001](0001-jsfx-not-clap.md) | Build as a JSFX plug-in, not CLAP | Accepted |
| [0002](0002-phrase-loading.md) | Load phrases by live sampling and loader scripts over gmem | Partly superseded by 0013 |
| [0003](0003-phrase-stored-in-project.md) | Store the phrase, markers and pads in the project | Accepted |
| [0004](0004-note-fx-semantics.md) | How audio effects translate to MIDI | Accepted |
| [0005](0005-per-voice-play-lists.md) | Each voice plays its own copy of its slice | Partly superseded by 0008 and 0012 |
| [0006](0006-note-scheduler.md) | One output scheduler that owns every note | Partly superseded by 0012 |
| [0007](0007-test-harness.md) | Verify with an EEL2 interpreter plus static checks | Accepted |
| [0008](0008-pads-own-regions-transfer.md) | Pads hold their own regions; "transfer to pads" | Accepted |
| [0009](0009-window-text-follows-apples-writing-guidelines.md) | The window's text follows Apple's writing guidelines | Accepted |
| [0010](0010-eel2-names-ignore-case.md) | EEL2's names ignore case: the tests fold them, and no two may differ only by case | Accepted |
| [0011](0011-the-window-in-eleven-themes.md) | The window in eleven themes, and what changes fades | Accepted |
| [0012](0012-play-in-order-and-remember-keys.md) | Play in order, and remember what each key was used for | Accepted |
| [0013](0013-copies-take-their-own-id.md) | A copied instance takes an ID of its own | Accepted |
| [0014](0014-export-the-latest-performance.md) | Always remember the latest performance, and export it through the scripts | Accepted |

## Template

```
# NNNN. Title

Date: YYYY-MM-DD
Status: Proposed | Accepted | Superseded by NNNN

## Context
## Decision
## Consequences
```
