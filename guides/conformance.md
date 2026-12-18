# Conformance

`tempo_holidays` is validated against [date-holidays](https://github.com/commenthol/date-holidays) itself. The upstream project ships a fixture corpus — the dates it computes for every territory across a range of years — and the conformance test checks that `Tempo.Holidays.holidays/1` gives the same Gregorian dates.

## Running it

The corpus is large, so the test is opt-in:

```bash
mix test --include conformance
```

It downloads and caches the pinned date-holidays tarball. Then, for each territory and year of the fixtures, it asks `Tempo.Holidays.holidays/1` for the territory's holidays with `dates: :both` (a substituted holiday on its own date and on its substitute, as date-holidays lists them) and converts them over the year. For each rule of the fixture, the days our occurrences of that rule start on must hold every date the fixture gives the rule, and lie among the dates the fixture gives the year. A holiday is counted in the year it starts in, as date-holidays counts it, so a period date-holidays splits at the year end, and which we hold as one period, matches its January half by the period begun in December. Results are grouped into four buckets.

## The buckets

* **matched** — our dates agree with date-holidays. Over 99% of rules.

* **unsupported** — a rule of the fixture our data does not hold. This must stay at zero; it does.

* **mismatched** — a rule we read but compute the wrong dates for. This is the number that must stay at zero; it does.

* **divergent** — an *accepted* reference difference, not a defect, excluded from `mismatched`. See below.

## Extra days

Each fixture is also checked day by day: on each day, we must give no more holidays than date-holidays lists for it. Names are not compared, as a fixture names its holidays in its territory's language. An extra day is counted under one of these, and the gate fails on any other:

* **Holidays repeating another's name on the same day** — date-holidays keeps one holiday per name, in the territory's own language, and start, and so does `tempo_holidays`, with `Tempo.RecurrenceSet.drop_when/2`. A day of this kind is a repeat left in.

* **Islamic holidays where Tempo is more correct than date-holidays** — the other side of the divergence below: our day where date-holidays has another.

* **Fixtures for subdivisions the data no longer defines**, and **fixtures written before the data's subdivision keys were upper-cased** — the Cook Islands' islands, whose fixtures hold the country's holidays without each island's own.

## Why divergences are kept

Two kinds of difference are counted as divergent:

* **Islamic holidays where Tempo is more correct than date-holidays** — `tempo_holidays` reads them in Calendrical's Umm al-Qura calendar, which takes KACST's official month lengths; date-holidays takes its months from moment-hijri's older 1969–2077 table. Across the fixtures' years the two agree except in two pairs of months, Jumada al-awwal and al-thani 1446 and Jumada al-thani and Rajab 1451, whose days each splits the other way, so a holiday in the later month falls a day apart. date-holidays also drops a year's other occurrence of a holiday when its data moves one, as with Guyana's Youman Nabi on 3 January 2015. Chasing the table would mean abandoning the authoritative source.

* **Holidays of one name on one day at two start times, given once here** — date-holidays keeps one holiday per name and start, so it keeps American Samoa's Christmas Eve from midnight and from noon, and Malaysia's 2022 Eid al-Adha from midnight and from sunset the evening before. A holiday has no start time in `tempo_holidays`, so these are one holiday twice on the day, and it gives one.

* **Substitute days dropped for an own day of their name** — date-holidays names a substitute day apart, `… (substitute day)`, so it keeps Kazakhstan's 21 March moved to Monday the 23rd beside the 23rd's own Nauryz, and Malaysia's Chinese New Year substituted on its second day beside that day. `Tempo.RecurrenceSet.drop_when/2` does not yet compare a day's `:substitute` tag, so `tempo_holidays` drops one. These 28 checks are accepted until Tempo can, and will then match.

* **A fixture for a subdivision the data does not define** — the fixtures for Mauritius' districts were generated from an older release of the data, which the current one no longer holds.

The figures for each bucket are printed when the test runs.
