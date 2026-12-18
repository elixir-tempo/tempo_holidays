# Repeated holidays

**Status:** in progress, 2026-12-18

date-holidays gives a holiday once on a day; `tempo_holidays` gives every rule's occurrence, so where two rules of one name fall on the same day the day comes twice (207 extra days in conformance). ex_tempo 2.9's `Tempo.RecurrenceSet.drop_when/2` can drop a member's occurrence where another's starts. This records what date-holidays counts as a repeat, why dropping wherever a namesake starts is wrong, and the draft.

## What date-holidays counts as a repeat

`getHolidays` in date-holidays-parser sorts each year's occurrences by start, then type (public, bank, school, optional, observance), then rule (one without `substitutes` or `and if` first, then the shorter), and keeps the first of each `name + start`. Three things go into that key:

* **The name in the language it displays.** Neuchâtel's fixture is French, where `12-26` is "Saint-Etienne" and `12-26 on monday` "Lendemain de Noël": both are kept, though both are "Boxing Day" in English.

* **A substitute day's own name.** An occurrence is named `… (substitute day)` when its date was moved by an `and if` or `substitutes` rule *and* the entry is written `substitute: true` (`_dateByRule`, `Rule.dateIfThen`). So a substitute day never repeats a holiday's own day: Malaysia's 2023 Chinese New Year gives its second day and the first day's substitute both on 23 January; Kazakhstan's Nauryz and Spain's `substitutes` entries likewise. 82 `and if` or `substitutes` entries are not written `substitute: true` (Hong Kong's, Bolivia's, Botswana's among them), and their moved days do repeat.

* **The start instant.** American Samoa's `12-24` (from midnight) and `12-24 12:00` (from noon) are both kept, as are Malaysia's enabled 10 July 2022 Eid al-Adha (midnight) and its states' 11 Dhu al-Hijjah (from sunset the evening before). `tempo_holidays` gives a holiday's day without its start time, so these are one day twice here.

## The draft and what it does

Wrapping each holiday in `drop_when(member, falls_on: set of its namesakes ranked before it)`, by the English name, read in the set's calendar, leaving a member decided by a type (`falls_on: %{type: ...}`) as it is: all 207 extra days go, and 60 conformance checks lose a day date-holidays keeps (17 Malaysian Chinese New Year, 30 American Samoa, 5 Kazakhstan, 6 Spain, 2 Neuchâtel) with 4 more Islamic divergences (Malaysia's 2022 Eid al-Adha).

## Decisions

* 2026-12-18 (the user) — a repeat is the same name in the territory's own language: the first of its languages the holiday is named in, a subdivision's own `langs` before its territory's (`Tempo.Holidays.Data.languages/2`), so a repeat is the same in every locale. Neuchâtel's two Boxing Days are kept; Switzerland's, both Stephanstag in Swiss German, are one.

* 2026-12-18 (the user) — a substitute day repeats only a substitute day, as date-holidays names it apart (`… (substitute day)`). Every one of the 28 checks it affects is an entry written `substitute: true`, and across the fixture territories from 2000 to 2050 no unflagged entry's moved day repeats a namesake's own day, so matching on `Tempo.DateRule`'s `%{substitute: true}` reproduces date-holidays on this data; the conformance gate would show a change as unexplained extra days. Needs a `drop_when` option comparing a metadata key (`matching: [:substitute]`), asked of Tempo 2026-12-18 and built for ex_tempo 2.10.

* 2026-12-18 (the user) — holidays of one name on one day that date-holidays keeps apart only by their start times (American Samoa's midnight and noon Christmas Eve, Malaysia's 2022 Eid al-Adha from midnight and from sunset) are a repeat here, where a holiday has no start time, and one is given. Conformance counts them as a divergence, "Holidays of one name on one day at two start times, given once here" (34 checks).

## Where it stands

`without_repeats/2` in `lib/tempo/holidays.ex` wraps each holiday in `drop_when` against its namesakes ranked before it. Conformance: the 207 repeated days are gone; the 34 start-time checks are an accepted divergence.

The 28 checks where a substitute day is dropped for an own day of its name were accepted in 0.5.0 (user, 2026-12-18). Against ex_tempo 2.10 (`../tempo`, unreleased), `dropped_member/2` passes `matching: [:substitute]`, and the divergence is gone from `test/support/conformance.ex`: conformance has none of them.

`matching` alone left Madrid's Community Day in 2021 and 2027. Its plain `05-02 if Sunday then next Monday` has no `substitute: true`, so date-holidays names that Monday plainly, while `Tempo.DateRule` tagged every observed day substitute. The build now keeps the entry's flag (`Holiday.substitute_days`, data format 8) and parses an unflagged entry with `observed_metadata: %{}` (ex_tempo 2.10), so its moved day carries no mark (user, 2026-12-18). What remains is to require ex_tempo `~> 2.10` once it is published.

