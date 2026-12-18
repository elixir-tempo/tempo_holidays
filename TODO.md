# TODO

Work on `tempo_holidays`. Design notes live in `plans/` once a topic needs more than a line here. Conformance against the full date-holidays fixture corpus (`mix test --include conformance`) holds every rule `Tempo.DateRule` reads to correct dates (zero mismatched), with the `divergent` differences the Conformance guide lists.

## Blocked

* [ ] **The same holiday twice on one day** — date-holidays keeps one holiday per name and start (`getHolidays` in date-holidays-parser, preferring a rule with no `and if` clause, then the shorter rule); we keep both. Over the fixtures' 9,875 territory-years that is 112 duplicated days under `dates: :substitute` (123 under `:both`; conformance counts 207 extra days of this kind): US Election Day in eight states, Malaysia's Chinese New Year, Germany's Reformation Day 2017, NSW's Anzac Day on a weekday, North Carolina's Christmas Eve and a few in Spain, Switzerland and Chile. `Tempo.RecurrenceSet.drop_when/2` is in ex_tempo 2.9, but dropping wherever a namesake starts on the day drops 60 conformance checks' days date-holidays keeps: it compares the name in its display language (Neuchâtel's two French Boxing Days), calls a substitute day `… (substitute day)` when the entry says `substitute: true` (Malaysia's Chinese New Year, Kazakhstan's Nauryz, Spain's `substitutes`), and compares start times (American Samoa's noon Christmas Eve, Malaysia's sunset Eid). A repeat is the same name in the territory's own language (user, 2026-12-18), and the wrapping is in; a substitute day repeats only a substitute day (user, 2026-12-18), blocked on a `drop_when` option comparing `:substitute`, asked of Tempo 2026-12-18; a repeat by start time alone is dropped (user, 2026-12-18), an accepted conformance divergence, in [plans/repeated-holidays.md](plans/repeated-holidays.md).

## Deferred

* [ ] **NSW Term 1 of 2031** — the 2030 calendar implies Term 1 of 2031 starts after Australia Day, on Tuesday 28 January, where the rules keep the six-week start, Thursday 30 January, with 199 school days. Left as is (user, 2026-09-30): the NSW module is not in good shape for its purpose as a showcase.

* [ ] **Report the date-holidays issues** — defects and gaps found in date-holidays, NSW's Saturday Anzac Day before 2026 and Russia's transferred days off among them, are kept in [plans/date-holidays-issues.md](plans/date-holidays-issues.md). Not reported yet (user, 2026-12-18); add each new one there.

## Done

* [x] **Conformance counts extra days** — on each day we must give no more holidays than date-holidays lists; it found the two defects below. 2026-12-18.

* [x] **Unknown holiday types left out** — a type date-holidays does not know (`observence`, `Observance`) leaves the holiday out, as date-holidays does, where it was public. 2026-12-18.

* [x] **Holidays named by their rule** — 42 named: a `name` without a language is read, and a subdivision's entry under the level above's key is merged over it. 2026-12-18.

* [x] **`holidays/1` and `holiday/2`** — the territory by `:territory` or `:locale` option only, Tempo's default territory with neither; `holidays/2` removed. 2026-12-18.

* [x] **`holiday/2`** — one holiday of a territory by id or name in any language, the holiday itself or a set when several share the name, carrying what a bridge or moved holiday depends on; `{:unknown_holiday, name}` otherwise. 2026-12-17.

* [x] **Release 0.4.0** — the date-holidays 4.0.1 data on ex_tempo 2.8 from hex, with Calendrical 2.6 and Localize 1.12. 2026-12-17, v0.4.0.

* [x] **ex_tempo from hex again** — `{:ex_tempo, "~> 2.8"}` in place of the `../tempo` path dependency; 2.8.0 reads the 4.0.1 rules 2.7.0 did not. Data rebuilt with no rule unread; 255 tests pass and conformance is unchanged. 2026-12-17.

* [x] **date-holidays 4.0.1** — the pin moved from 3.38.0; names in typographic apostrophes, the template regenerated, the data under CC-BY-SA-4.0. `Build` lists a rule left out for its `active`, `disable` or `enable` dates. Conformance 173,349 matched, 0 mismatched, 0 unsupported, on Tempo `main`. 2026-12-17.

* [x] **Bengali (`bengali-revised`) calendar dates** — Bangladesh's eight national days, read in Calendrical's `Calendrical.Bangla.Revised1987` through Tempo's reader; conformance has no unsupported rule left. 2026-11-01, v0.3.0, on Calendrical 2.5 and Tempo 2.4.

* [x] **Release 0.2.0** — holiday names in the request's locale, `day_start/1` through `Tempo.day_start/1`, on ex_tempo 2.3 and Calendrical 2.4. 2026-11-01, v0.2.0.

* [x] **Day-start projection through Tempo** — `day_start/1` places a holiday of a sunset calendar through `Tempo.day_start/1` and Calendrical's `day_bounds/1`, calendar-relative; `DayStart` and `tz_world` removed. Built on path dependencies to ex_tempo and Calendrical until they are published. 2026-11-01.

* [x] **Hebrew holidays placed by their day start** — fixed by Tempo's `to_elixir/1` (2.3.0) and the narrowed fallback, which now returns any error. 2026-11-01.

* [x] **Localized names (MF2)** — names in the request's locale: the dataset's (77 languages, under CLDR codes), a Gettext MF2 catalog (`mix tempo.holidays.gettext` writes its template), English, the territory's own languages. 2026-11-01.

* [x] **Conformance harness speed** — ~25 min → 223 s on the public path → 49 s on the current upstreams → 4 s with a fixture to a task across the schedulers, results identical. 2026-11-01.

* [x] **Coverage to 90%** — 90.9% with the build-time and test-support modules excluded in `mix.exs`; the CI lint row runs `mix test --cover --include conformance`. 2026-11-01.

* [x] **Lunations** — the lunisolar workload from 53.1 s to 2.07 s, results identical; Tempo finds a traditional month's ordinal with Calendrical's `month_from_traditional`, which reads the year's leap month and builds no date. 2026-11-01.

* [x] **Release review for v0.1.0** — the README in the house structure, the user guide's and the README's examples run as doctests (`test/tempo/guides_test.exs`), the user guide's business days and its `:locale` sentence corrected, the CHANGELOG's Highlights, `Build.build/1` returning errors where it raised, `Build` documented to the template, the package metadata and STATUS current; the package (207 territories' data, 124 KB) built and read. 2026-10-28.

* [x] **Guides** — the User guide and the Conformance guide, wired into `mix.exs` extras. 2026-10-28.

* [x] **Tempo from hex** — `{:ex_tempo, "~> 2.1"}` now Tempo 2.1 is published with `Tempo.DateRule`, in place of GitHub `main` (D10); 206 tests and the conformance run unchanged on it. 2026-10-28.

* [x] **Holidays of your own** — `add/3` adds a holiday read from a rule to a set of holidays (with its `:dates`, whatever its type, in place of one of its id) and `remove/2` removes by id or name; `config :tempo_holidays, holidays:` with `:add` and `:remove`, keyed by territory or subdivision; `:include` and `:exclude` select types alone (D13–D17). 2026-10-28.

* [x] **Brazil's ANBIMA holidays without Election Day** — `remove(brazil, "Election Day")` on `holidays(:BR, include: [:public, :bank])` is ANBIMA's national list. 2026-10-27.

* [x] **`Tempo.Holidays.compile/2`** — a holiday from a rule in the date-holidays grammar, tagged as the dataset's holidays are. 2026-10-27.

* [x] **The dataset on `Tempo.DateRule`** — each rule is read by Tempo's reader of the date-holidays grammar when a territory's holidays are first asked for, and kept per territory, subdivision and `:dates` reading, its substitute entries paired once; the conformance harness runs on `holidays/2`. 170,818 checks, 0 mismatched, 0 unsupported. 2026-10-27.

* [x] **Two nested weekday rules** — `Thursday before easter -46` (Fat Thursday, PL) and `friday before 1st monday before 06-01 since 2009 and prior to 2016` (US) are read by `Tempo.DateRule` and match date-holidays. 2026-10-27.

* [x] **Back to the published Tempo** — `{:ex_tempo, "~> 2.0"}`, `{:calendrical, "~> 2.1"}`, `{:localize, "~> 1.4"}` and `{:astro, "~> 2.9"}` from hex, no overrides. A lunisolar day 0 (the eve) is day 1 moved back one, Calendrical 2.1 holding a month to its days. 2026-10-27.

* [x] **date-holidays 3.38.0** — the pin moved from 3.37.0; Benin's "Thursday before 2nd Friday after 01-01" compiles (an outer weekday before, as well as after, the nth weekday after a date). Conformance 170,663 matched, 0 mismatched, 0 unsupported. 2026-10-27.

* [x] **The data from any date-holidays release** — `mix tempo.holidays.update --version` writes to the directory `config :tempo_holidays, data_dir: {app, path}` names, which `Tempo.Holidays.Data` reads where its format is current; the task lists the rules it leaves out, and `Data.version/0` says which release is loaded. 2026-10-27.

* [x] **No warning without tz_world** — a host without the optional `tz_world` compiled `DayStart` with a warning on Elixir 1.20; `@compile {:no_warn_undefined, TzWorld}`. 2026-10-27.

* [x] **`day_start/2` beside civil holidays** — a set is of one frame in Tempo 2.0, so the civil days beside projected evenings are the days they are where the day start is read: the zone named, a location's zone, or the reference place of the set's sunset holidays; a lazy set needs a location (Tempo decision 41). 2026-10-14.

* [x] **On Tempo 2.0** — every recurrence is built from its parts (`Tempo.every/2`, `Tempo.selection/1`, `Tempo.new/1`, `Tempo.IntervalSet.new/2`), never written as ISO 8601 text and read; a multi-day holiday is a selection window rather than an `:occurrence_duration` directive; a conditional member is rebuilt from its rule (`Rule.base_recurrence/1`, `:falls_on`) rather than taken apart; NSW counts weeks from Mondays as dates. Tempo's laws change what is written: a date end is read through (`2026Y3M19D/22D`), an open year range is written `{2017Y/..}`, a Hebrew or lunisolar occurrence keeps its traditional month (`7m`). Rules of another calendar beside Gregorian ones are read in the set's calendar (Tempo decision 40). Conformance unchanged: 168,186 matched, 0 mismatched. 2026-10-14.

* [x] **`day_start/2` tells a sunset holiday by its rule's calendar** — the user, 2026-10-12: "carry the rule's calendar in metadata for day_start". Each member built from a rule of another calendar carries `:calendar`, the rule's calendar module, and `day_start/2` reads it, falling back to the calendar of the day itself, since a set of occurrences is now in one calendar. 2026-10-12.

* [x] **Year gates in the calendar of the rule** — Tempo 2.0 reads a recurrence's domain in the recurrence's calendar, so the Gregorian year gates of the 16 rules of another calendar (`since`, `prior to`, `active`, `disable`) are converted when each member is built, to the years of the rule's calendar whose occurrence falls in them; a parity, leap or every-N gate beside such a rule has no recurrence. A solar term is asked of `[u-ca=gregory]`, Tempo's default calendar having none, and `Tempo.bounded?/1` replaces the removed `Tempo.IntervalSet.bounded?/1`. Conformance unchanged: 168,186 matched, 0 mismatched. 2026-10-12.

* [x] **NSW school terms and holidays** — `Tempo.Holidays.SchoolTerms.NSW`: terms, holidays and development days for both divisions from seven rules, matching every published calendar 2016–2030. 2026-09-29.

* [x] **Everyday-questions livebook** — `livebook/everyday-holidays.livemd`: the next Victorian school holidays, the days until Illinois' Election Day, England's holidays this year and those it shares with Australia, through `holidays/2`; Tempo carries the same livebook with the rules written out. 2026-09-29.

* [x] **Tempo 2.0 vocabulary** — on Tempo `main`: `materialise/3` gone for `holidays/2` then `Tempo.to_interval_set/2`; `day_start/2` over occurrences; one `:subdivision`; `dates: :substitute | :gazetted | :both`; a period split over the year end is one member; a dated period keeps its length. 2026-09-29.

* [x] **`holidays/2`, selected by type** — `recurrences/2` renamed `holidays/2`; `:include` / `:exclude` keep and leave out holiday types (a type or a list, `:exclude` winning), on `materialise/3` too; a kept conditional carries the holidays it depends on, so a selection never changes a date. 2026-09-28.

* [x] **Holidays as recurrences with metadata** — `holidays/2` returns a `Tempo.RecurrenceSet`, one member per holiday tagged `:id`/`:name`/`:type` (observed days nested, marked `substitute: true`); `materialise/3` a labelled `Tempo.IntervalSet` over any window; `recurrence_set/2` is gone and `%Holiday{}` is internal. 2026-09-27.

* [x] **Conditional holidays as conditional members** — the bridge and the three `if is … holiday then …` moves are `keep_when`/`move_when` members resolved by Tempo's second pass: all 1,828 rules declarative, conformance 0 mismatched. 2026-09-27.

* [x] **Holidays as a Tempo grammar** — the core objective: every holiday is a Tempo recurrence composing through set algebra ([plans/holiday-grammar.md](plans/holiday-grammar.md)). 2026-09-27.

* [x] **Non-leap years and zoned equinoxes** — the 3 non-leap rules use Tempo's `c` domain filter, and the 5 equinox/solstice rules in a zone a zoned event (`(march-equinox@+09:00)e`, `(june-solstice@America/Santiago)e`); a time zone database is now required. 1,824 of 1,828 rules declarative. 2026-09-27.

* [x] **Nested weekday after a date** — `thursday after 1st sunday after 09-01` (Jeûne genevois) and `monday after 3rd sunday after 09-01` (Valais) are a §12.10 window off a window, matching the concrete computation over 1900–2100. 2026-09-27.

* [x] **Vietnamese recurrences** — the 10 Vietnamese lunisolar rules are `[u-ca=vietnamese]` recurrences now that Calendrical registers the calendar, matching `materialise/2` over 2000–2035. 2026-09-27.

* [x] **`materialise/2` on the parsed form** — it evaluates each rule's recurrence, built once per territory (`Rule.prepare/1`, cached by `Data`) or per distinct rule in the harness; `materialise_concrete/2` keeps the kind-by-kind path for the 24 `:needs_window` rules and as the independent check. 2026-09-24.

* [x] **Gates in recurrences** — year ranges, `active` windows, every-N-years and weekday gates fold into the recurrence, and a substitution or `disable`/`enable` move makes it a `Tempo.RecurrenceSet`; 1,804 of 1,828 stored rules match `materialise/2` exactly over 2000–2035. 2026-09-24.

* [x] **Vietnamese dates on the Vietnamese calendar** — `materialise/2` relabelled a Vietnamese date as Chinese (a shared CLDR type), landing on China's day in years the calendars split (Tết 2007 on 18 February, not the 17th). 2026-09-24.

* [x] **5th-weekday overflow, declaratively** — the n-th weekday from the 5th on is taken within the `7n`-day window from the 1st (`FLLL10M1DN/P35DN1K5IN`), so `5th monday in October` overflows to 1 November as date-holidays does; `materialise/2` shares the form and the imperative `overflow_weekday/2` is gone. 2026-09-24.

* [x] **Declarative lunisolar, Islamic-rollover and multi-day recurrences** — lunisolar via the `m` traditional-month selection (offset folded into the day, the eve a backward window; 58/58), the Islamic `30 <month>` rollover as a window's last day, and `count > 1` spans as `:occurrence_duration`; conditional rules now return `:needs_window` and `recurrence_set/2` keeps member span metadata. 11,546 recurrence-vs-materialise spans exact. 2026-09-24.

* [x] **Taiwan Chinese New Year makeup days** — the substitution target is now weekday-bounded, so date-holidays' malformed chained TW rule (`…then next Saturdayif Wednesday…`, a missing space) parses instead of derailing; the 7-way lieu-day chain compiles and computes the correct observed dates. 2026-09-23.

* [x] **Day-start projection (`:day_start`)** — `materialise/3` projects a sunset-starting-calendar holiday (Islamic, Hebrew) onto the Gregorian timeline as a datetime interval that begins the evening before: `:evening` (18:00 proxy) or `:sunset` (true, via Astro), at the calendar's canonical reference (Mecca/Jerusalem) or an explicit zone-id / `{lng, lat}` location (`tz_world`-resolved, optional dep). `:midnight` (default) keeps the in-calendar day. New `Tempo.Holidays.DayStart`. 2026-09-22.

* [x] **Islamic day-count rollover** — the `:islamic` tier anchors on `first_day_of_month + (day-1)`, so a day beyond the month's length (`30 Ramadan` in a 29-day Ramadan → Eid, `30 Safar` → 1 Rabi) rolls into the next month and is labelled with its true in-calendar date instead of being dropped. With date-holidays' own `disable`/`enable` table corrections (which we apply), only **2** genuine off-by-one cases remain, accepted `divergent` — Calendrical authoritative. 2026-09-22.

* [x] **Vietnamese lunisolar** — `vietnamese <month>-<leap>-<day>` via `Calendrical.Vietnamese` (UTC+7 meridian, `[u-ca=chinese]` type). A lunisolar date is attributed to the Gregorian year it falls in (fixes Ông Táo, the 12th month), and a `<n> day[s] before/after <base> [P<n>D]` prefix carries Tết's eve. VN: 405/405 conform. 2026-09-22. [plans/vietnamese-calendar.md](plans/vietnamese-calendar.md)

* [x] **Inter-holiday / bridge-day rules** — the two `date-holidays-parser` `PostRule` forms, resolved in a country-level second pass: a *bridge* (`09-22 if 09-21 and 09-23 is public holiday`, Japan's Citizens' Holiday — kept only when the flanking dates are holidays of the type) and an `if is <type>? holiday then <count>? <dir> <weekday|day> omit …` move (CH-GL, NF, NZ-OTA — the `dateDir` offset mirrored in JS weekday indices). `Rule.conditional?/1` + `resolve_conditional/4`; `Holidays.materialise/2` and the conformance harness both tally the year's `{gregorian_days, type}` set (self excluded) and resolve against it. CH/JP/NF/NZ: 0 mismatches (11,570/11,570). 2026-09-22.

* [x] **Territory inheritance (`_days`)** — a territory inheriting another's holidays (JE/GG/IM ← GB, the French overseas ← FR, 22 in all) now carries the full inherited set plus its own, own entries overriding by rule and `false` removing an inherited one (`Build.resolve_days/2`, mirroring `Data._assign`). Also fixed the conformance harness's 3-part territory split (`BR-SP-SP`) and the Nth-weekday-in-month overflow (`5th monday in October` → 1 Nov) and date-precise `since`/`prior to YYYY-MM-DD` gating (Norfolk). 2026-09-22.

* [x] **Per-clause substitution + enable-as-move** — studied `date-holidays-parser`'s `Rule.dateIfThen` and `PostRule.disable`: each `if`/`and if`/`substitutes` clause carries its own mode with a *persistent* modifier (a leading `and` makes it and every later clause additive), and the first clause a date triggers fires and locks it. Fixed the mixed shift/add rules (Tonga) and the `substitutes … and if …` case (Japan). `disable`+`enable` is now a move — the enable is added only when a disable matches a computed date (fixes St Vincent's Carnival, whose disable date didn't match). 2026-09-22.

* [x] **Grammar coverage refinements** — Easter/orthodox `P<n>D` spans (`easter -6 P5D`); calendar durations with a time suffix (`1 Shawwal P3DT0H0M`); a weekday after the Nth weekday after a date (`monday after 3rd sunday after 09-01`, new `:nested_after_date` kind, ~30 entries); and the `and` chaining a `since` condition to a bare `if` (a move, not an added observance — Zambia). 2026-09-22.

* [x] **Year-boundary substitution** — `materialise/2` gathers a substituted rule's occurrences across the target year and its two neighbours and keeps those whose observed date lands in the target Gregorian year, matching date-holidays' attribution (New Year on a weekend → observed 31 Dec belongs to the prior year). 2026-09-22.

* [x] **IANA-zone equinox/solstice** — added `{:tz, "~> 0.28"}` as a direct dependency and pass `Tz.TimeZoneDatabase` to `DateTime.shift_zone/3`, so Chile's `june solstice in America/Santiago` resolves; numeric offsets and GMT still need no tz data. 2026-09-22.

* [x] **Equinox / solstice tier** — `<march|september> equinox` / `<june|december> solstice` via `Astro.equinox/2`,`Astro.solstice/2`, with an optional `<n> days before/after` and `in <timezone>`; the civil date is taken in that timezone (Japan's Vernal/Autumnal Equinox Days in `+09:00`), GMT when none. Fixed a latent `strip_time` bug that ate the `HH:MM` of a `+HH:MM` offset. Named IANA zones skip cleanly without a host tz database (the remaining astronomical gap, below). 2026-09-22.

* [x] **Chinese, Korean and solar-term tiers** — lunar `chinese|korean <month>-<leap>-<day>` (with `P<n>D` span and day-0 eve) via `gregorian_date_for_lunar/3`, returned in-calendar (`[u-ca=chinese]` / `[u-ca=dangi]`) with the traditional→ordinal month resolved past intercalary months; and `chinese <term>-<day> solarterm` (Qingming) via `Calendrical.Lunisolar.solar_longitude_on_or_after/3` in China time. Scoped conformance for CN/HK/TW/SG/MY/…: 0 chinese mismatches (was ~1575). 2026-09-22.

* [x] **Hebrew and Julian calendar tiers** — `<day> <Hebrew month>` via `Calendrical.Hebrew.dates_in_gregorian_year/3` (month names → CLDR-civil numbering; `AdarII` → month 7 in both leap and ordinary years), and `julian MM-DD` via `Calendrical.Julian.dates_in_gregorian_year/3` converted to Gregorian (covers Orthodox/Coptic/Ethiopian Christmas). Scoped conformance for IL/RU/RS/UA/EG/ER/ME: 0 calendar mismatches, 1 unsupported. 2026-09-22.

* [x] **Occurrence-level metadata gates** — `active` windows (`[from, to)`), `disable`d and `enable`d dates from date-holidays metadata, applied to the computed dates in `Tempo.Holidays.Rule`; a `disable`+`enable` pair moves an occurrence (UK 2022 Jubilee). The conformance harness enriches each compiled rule with the built data's gates so the metric reflects them. Localize bumped to `~> 1.3`. 2026-09-22.

* [x] **Locale / LanguageTag requests + state/region data** — `holidays/2`, `materialise/3` accept a territory code, a validated BCP 47 locale (string/atom/`Localize.LanguageTag`), or a holiday list, deriving territory + state (division) + region (subdivision), overridable by option. The build compiles country + state + region holidays (state `days` merged over the country's), and the loader picks the most specific level, falling back to the country. `en-US-u-sd-usca` → California; AU-NSW carries King's Birthday. 2026-09-21.

* [x] **Conformance harness** — `Tempo.Holidays.Fixtures` + `Conformance` run every compiled rule against the full date-holidays fixture corpus (9,695 files) as an opt-in `:conformance` test; ~96% of rules match. 2026-09-21.

* [x] **Grammar tiers** — fixed dates + `P<n>D` spans, weekday-in-month, relative and nested weekdays (Election Day, Black Friday), month-anchor weekdays, specific dates, Persian calendar; plus `on`/`not on <weekday>`, `since`/`prior to`, even/odd, leap and `every N years` filters. 2026-09-21.

* [x] **Substitution modes** — `and if` adds the observed day, bare `if` moves it, `substitutes …` is the observed day alone; comma-spaced multi-weekday triggers. 2026-09-21.

* [x] **Islamic (Hijri) tier → Umm al-Qura** — projected onto a Gregorian year via Calendrical's `dates_in_gregorian_year/3`, returned in `[u-ca=islamic-umalqura]` (matches date-holidays 95% vs civil's 38%); `materialise/2` returns a list, so a date falling twice in a year yields both. 2026-09-21.

* [x] **Real-data pipeline, no seed** — the `:holidays` Mix compiler generates `priv/holidays/<CC>.etf` for every territory from a pinned date-holidays bundle (`3.37.0`), shipped in the package and loaded by `Data.for_territory/1`. 2026-09-21.

* [x] **All holiday types** — every date-holidays `:type` is carried (public through observance). 2026-09-21.

* [x] **Name-aware coalescing** — abutting occurrences of the same holiday merge into one period; different neighbours stay apart. 2026-09-21.
