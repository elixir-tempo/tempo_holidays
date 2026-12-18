# Status

**Status:** active, 2026-12-18

0.6.0 is the current release (2026-12-18), on ex_tempo 2.10: a substitute day is kept beside a holiday's own day of its name, and only the days date-holidays marks are marked `substitute: true`, so conformance has no mismatch and no accepted difference of that kind. 0.5.0 (2026-12-18), on ex_tempo 2.9, gave a holiday two rules give on one day once, with `Tempo.RecurrenceSet.drop_when/2`. 0.4.0 (2026-12-17) gave the date-holidays 4.0.1 data, on ex_tempo 2.8. 0.3.0 read Bangladesh's national days in the Bengali calendar, so every rule of the dataset is read. 0.2.0 gave holiday names in the request's locale, a Gettext catalog of them, and `day_start/1`. Public holidays as Tempo recurrences for any window, the [date-holidays](https://github.com/commenthol/date-holidays) dataset's rules read by `Tempo.DateRule`. Functional work is tracked in `TODO.md` and designed in `plans/`.
