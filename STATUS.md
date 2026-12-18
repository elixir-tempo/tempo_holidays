# Status

**Status:** active, 2026-12-18

**Next release:** 0.5.0
**Blocked on:** ex_tempo ~> 2.9

0.5.0 waits for ex_tempo 2.9, which gives a converted set's occurrences its metadata and is asked for `Tempo.RecurrenceSet.drop_when/2`, so a holiday repeating another's name on the same day is dropped as date-holidays drops it. 0.4.0 is the current release (2026-12-17): the date-holidays 4.0.1 data, on ex_tempo 2.8. 0.3.0 read Bangladesh's national days in the Bengali calendar, so every rule of the dataset is read. 0.2.0 gave holiday names in the request's locale, a Gettext catalog of them, and `day_start/1`. Public holidays as Tempo recurrences for any window, the [date-holidays](https://github.com/commenthol/date-holidays) dataset's rules read by `Tempo.DateRule`. Functional work is tracked in `TODO.md` and designed in `plans/`.
