# date-holidays issues

**Status:** reference, 2026-12-28

Defects and gaps in [date-holidays](https://github.com/commenthol/date-holidays) and its parser, found while building `tempo_holidays` on it. None has been reported upstream yet; that is decided later, issue by issue. Each entry says where the issue is, what it does, what it means for `tempo_holidays`, and how we handle it meanwhile. Add new ones here as they are found. A difference that turns out to be ours belongs in `TODO.md` instead: NSW's doubled Anzac Day was first thought to be date-holidays', but date-holidays drops a holiday that repeats another's name on the same day, and `tempo_holidays` does not.

## France's Mother's Day is on Pentecost in some years

* **Where** — France's `sunday before 06-01`, and the territories that take France's holidays (`BL`, `GF`, `GP`, `MF`, `MQ`, `NC`, `PF`, `PM`, `RE`, `WF`, `YT`).

* **What** — article 2 of the law of 24 May 1950 (no. 50-577) puts the *fête des Mères* on the last Sunday of May, or on the first Sunday of June where that Sunday is Pentecost. The data has the last Sunday of May in every year, so it is a week early where Easter is from 6 to 12 April: since 2000, in 2004, 2007, 2009, 2012, 2020 and 2023, and next in 2034.

* **Effect here** — `tempo_holidays` gives the same day, a week early in those years.

* **Handling** — none. The data is used as it comes, and is right here when it is right upstream. Sweden's entry has the same rule and no such law, so the fix belongs in France's alone.

* **Fix to suggest** — `sunday before 06-01 if is observance holiday then next sunday`, as Pentecost is an observance in France's data. Read by Tempo, it gives the right day in every year from 2000 to 2050 for France and each territory but Guadeloupe, whose data removes Pentecost (`easter 49: false`) and so needs the date another way. Not run in date-holidays' own parser.

* **Seen in** — 4.0.1, 2026-12-27. No issue or pull request for it upstream on 2026-12-28.

## Russia's transferred days off are listed for 2022 only

* **Where** — the dated rules in Russia's data (`2022-03-07`, `2022-05-02`, `2022-05-03`, `2022-05-10`, `2022-06-13`, each "Day off (transferred from …)").

* **What** — Article 112 of the Labour Code excludes the New Year holidays (1–8 January, Orthodox Christmas on 7 January among them) from the rule that moves a weekend day off to the next working day. A government decree moves those days instead, year by year, usually to early May or the end of the year. The data carries the 2022 decree's days and no other year's.

* **Effect here** — for any year but 2022, the days off the decree moves are missing from Russia's holidays.

* **Handling** — none yet. A host can add a year's transferred days through the `:holidays` configuration.

* **Seen in** — 4.0.1, 2026-12-18.

## NSW's Saturday Anzac Day before 2026 has a Monday it did not have

* **Where** — New South Wales' `04-25 and if saturday then next monday`, active until 25 April 2026.

* **What** — before 2026 a Saturday Anzac Day gave NSW no additional day: Anzac Day 2020 was a Saturday, and Term 2 of 2020 started on Monday 27 April, the day the data gives as a holiday. date-holidays' own fixture for NSW in 2020 lists it, as "Anzac Day (substitute day)".

* **Effect here** — NSW has a holiday on 27 April 2020, and the NSW school terms read it against the term dates.

* **Handling** — none yet.

* **Seen in** — 4.0.1, 2026-12-18; first noted 2026-09-30.

## The Hijri calendar is moment-hijri's table, not the official Umm al-Qura

* **Where** — date-holidays-parser's `src/internal/hijri-calendar.js`, generated from moment-hijri's 1969–2077 table.

* **What** — KACST's official Umm al-Qura month lengths, which Calendrical's `Calendrical.Islamic.UmmAlQura` takes, split two pairs of months the other way: Jumada al-awwal and al-thani 1446, and Jumada al-thani and Rajab 1451. A holiday in the later month of a pair is a day apart. Iran's 3 Jumada al-thani 1446 is 4 December 2024 by KACST, 5 December by date-holidays; 13 and 27 Rajab 1451 are a day earlier by date-holidays in 2029.

* **Effect here** — 18 conformance checks differ, counted as divergent ("Islamic holidays where Tempo is more correct than date-holidays").

* **Handling** — we keep the official calendar.

* **Seen in** — 4.0.1, 2026-12-17.

## A disabled date drops a holiday's other occurrence in the same year

* **Where** — date-holidays' `PostRule.disable`, which calls `ev.reset()` when a disabled date matches any of the event's dates.

* **What** — when a holiday occurs twice in a year and its data moves one occurrence, the other is dropped too. Guyana's Mawlid (Youman Nabi) fell on 3 January and 23 December 2015; the data moves the December one to the 24th, and date-holidays then loses 3 January.

* **Effect here** — one conformance check differs, counted with the Islamic divergences.

* **Handling** — we give both occurrences.

* **Seen in** — 4.0.1, 2026-12-17.

## Language codes that are not CLDR's

* **Where** — holiday `name` maps, the `names` table and each territory's `langs`.

* **What** — some languages are written under codes that are not CLDR's (or ISO 639-1's): `jp` for Japanese, `cz` for Czech, `ge` for Georgian, `lat` for Latin, `no` for Norwegian Bokmål. Czech is sometimes written under both `cs` and `cz`. A few name maps carry a `type` key, which is no language. One shared name is under `ls`, a code of uncertain language.

* **Effect here** — a locale would not find those names as the dataset writes them.

* **Handling** — the build maps the codes to CLDR's (`@language_codes` in `Tempo.Holidays.DateHolidays`), keeps the CLDR code's name where both are written, and drops `type` (`@not_languages`). `ls` is kept as written.

* **Seen in** — 3.38.0 and 4.0.1.

## Holiday types written wrongly

* **Where** — Saint Barthélemy's `easter -47` (Mardi Gras), `type: Observance`, which France's data shares, and Croatia's `10-08` (Day of the Croatian Parliament, from 2020), `type: observence`.

* **What** — the types are `observance` miswritten, in capitals and misspelt. date-holidays does not recognise them and leaves the holidays out.

* **Effect here** — until 2026-12-18 we read a type we did not recognise as `:public`, so both were public holidays here: 60 conformance days date-holidays does not give.

* **Handling** — a holiday of a type date-holidays does not know is left out, as date-holidays leaves it out (`Tempo.Holidays.DateHolidays.known_type?/1`).

* **Seen in** — 4.0.1, 2026-12-18.

## Cook Islands fixtures written before the subdivision keys were upper-cased

* **Where** — date-holidays' test fixtures for the Cook Islands' islands, `CK-Rarotonga-2016.json` and the rest, named in mixed case.

* **What** — 4.0 upper-cased the Cook Islands' and New Zealand's subdivision keys "so their rules apply" and rebased the fixtures, but the islands' fixtures were not written again: they hold the country's holidays without each island's Gospel Day.

* **Effect here** — 116 conformance days we give that the fixtures do not, counted apart ("Fixtures written before the data's subdivision keys were upper-cased").

* **Handling** — the conformance harness counts a fixture named in lower case in that category.

* **Seen in** — 4.0.1, 2026-12-18.

## Fixtures for subdivisions the data no longer defines

* **Where** — date-holidays' test fixtures for Mauritius' districts.

* **What** — the fixtures were generated from an older release of the data, which the current one no longer holds, so they list holidays for subdivisions that no longer exist.

* **Effect here** — 850 conformance checks are counted as divergent, and 96 days we give that the fixtures do not are counted apart ("Fixtures for subdivisions the data no longer defines").

* **Handling** — the conformance harness reads the country's holidays for such a subdivision, as date-holidays does.

* **Seen in** — 4.0.1.
