# Status

**Status:** active, 2026-12-17

**Next release:** 0.4.0
**Blocked on:** ex_tempo 2.8.0

0.3.0 is the current release (2026-11-01): Bangladesh's national days written in the Bengali calendar are read, through Calendrical's Bangla calendar, so every rule of the dataset is now read. 0.2.0 gave holiday names in the request's locale, a Gettext catalog of them, and `day_start/1`. Public holidays as Tempo recurrences for any window, the [date-holidays](https://github.com/commenthol/date-holidays) dataset's rules read by `Tempo.DateRule`. Functional work is tracked in `TODO.md` and designed in `plans/`.

0.4.0 moves to the date-holidays 4.0.1 data. It takes Calendrical, Localize and Astro from hex, and Tempo from `../tempo` until 2.8.0, which reads the rules 4.0.1 adds, is published.
