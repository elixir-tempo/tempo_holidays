# Status

**Status:** active, 2026-12-18

**Next release:** 0.5.0
**Blocked on:** how a repeated holiday is matched to date-holidays' (see TODO), decision expected 2026-12

0.5.0 is on ex_tempo 2.9, whose `Tempo.RecurrenceSet.drop_when/2` is to drop a holiday repeating another's name on the same day, as date-holidays drops it; how it identifies a repeat is still to be decided. 0.4.0 is the current release (2026-12-17): the date-holidays 4.0.1 data, on ex_tempo 2.8. 0.3.0 read Bangladesh's national days in the Bengali calendar, so every rule of the dataset is read. 0.2.0 gave holiday names in the request's locale, a Gettext catalog of them, and `day_start/1`. Public holidays as Tempo recurrences for any window, the [date-holidays](https://github.com/commenthol/date-holidays) dataset's rules read by `Tempo.DateRule`. Functional work is tracked in `TODO.md` and designed in `plans/`.
