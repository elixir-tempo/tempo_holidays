# Changelog

## [v0.7.1] — 2026-12-23

### Changed

* Requires ex_tempo 2.13, which writes a span cut from weeks in week dates; the user guide's first free fortnight is now `~o"2027Y14W1K/15W7K"`, the same 5 to 18 April.

## [v0.7.0] — 2026-12-21

### Changed

* Requires ex_tempo 2.12, whose `Tempo.to_week_start/2` takes a locale's weeks and whose `Tempo.members_within/3` keeps the weeks inside a period's free time. The user guide's new "Free weeks" section finds the first two holiday-free weeks of a month.

* The New South Wales school terms take the public holidays as `:except` where they use the working week, as ex_tempo 2.12's `Tempo.workdays/1` gives the week alone.

## [v0.6.0] — 2026-12-18

### Changed

* Requires ex_tempo 2.10, for `Tempo.RecurrenceSet.drop_when/2`'s `:matching` and `Tempo.DateRule.parse/2`'s `:observed_metadata`.

* A day a holiday is moved to is marked `substitute: true` only where date-holidays marks its entry a substitute; Madrid's Community Day moved to Monday 3 May 2027 is the holiday itself, with no mark.

### Fixed

* A substitute day is no longer dropped for a holiday's own day of its name: Kazakhstan's Nauryz of 21 March, moved to Monday the 23rd, is given beside the 23rd's own, as date-holidays gives both.

## [v0.5.0] — 2026-12-18

### Breaking changes

* `Tempo.Holidays.holidays/2` is removed for `holidays/1`, which takes the territory by option: `holidays(:AU)` becomes `holidays(territory: :AU)`, and `holidays(:GB, subdivision: "ENG")` becomes `holidays(territory: :GB, subdivision: "ENG")`. With neither `:territory` nor `:locale`, the territory is Tempo's default, `Tempo.Territory.resolve(nil)`.

### Added

* `Tempo.Holidays.holiday/2` gives one holiday by its id or its name in any language, `holiday("Christmas Day", territory: :US)`, with the options of `holidays/1`. One match is the holiday itself, several a set of them; none is `{:error, {:unknown_holiday, name}}`.

* `Tempo.Holidays.Data.languages/2` takes a subdivision, whose own languages come first where the dataset gives them (Neuchâtel's French before Switzerland's Swiss German).

### Changed

* Requires ex_tempo 2.9: each occurrence of a converted set of holidays carries the set's `territory`, `subdivision` and `dates` beneath its own metadata.

### Fixed

* A holiday two rules give on one day, by its name in the territory's own language, is given once, as date-holidays gives it: NSW's Anzac Day on a weekday, US Election Day, Germany's 2017 Reformation Day. A substitute day is still dropped for an own day of its name (Kazakhstan's Nauryz, 28 conformance days) until Tempo can tell them apart.

* A holiday whose type date-holidays does not know (Croatia's Day of the Croatian Parliament, `observence`; Saint Barthélemy's Mardi Gras, `Observance`) is left out, as date-holidays leaves it out, where it was a public holiday.

* 42 holidays named by their rule string now have their names: a `name` written without a language is read, and a subdivision's entry under the key of the level above is merged over that entry, as date-holidays merges it. `holidays.pot` gains their 22 names.

## [v0.4.0] — 2026-12-17

### Breaking changes

* Holiday names use date-holidays' typographic apostrophes (`New Year’s Day`): 146 msgids of `priv/gettext/holidays.pot` changed from `'` to `’` and 19 more were renamed upstream, so translation catalogs need updating.

### Changed

* Requires ex_tempo 2.8, which reads the rules date-holidays 4.0.1 adds, with Calendrical 2.6 and Localize 1.12 as it does.

* The data is date-holidays 4.0.1 (1,812 rules, from 1,719), redistributed under CC-BY-SA-4.0 as date-holidays now licenses it.

* New Zealand's Timaru region is `CAN-TIMARU` in a set's metadata, as the data now spells it; a subdivision is still found in any case.

* Korea's New Year (Seollal) begins the day before the lunar new year, as date-holidays now gives its three days.

### Fixed

* `mix tempo.holidays.update` lists a rule left out because `Tempo.DateRule` does not read it with its `active`, `disable` or `enable` dates; it listed only rules unread alone. `Tempo.Holidays.Build.unread_rules/1` gives the list from a bundle.

## [v0.3.0] — 2026-11-01

### Added

* Bangladesh's national days written in the Bengali calendar (Victory Day, Independence Day, Pohela Boishakh and five more) are read, through Tempo 2.4 and Calendrical 2.5's Bangla calendar; every rule of the dataset is now read, and 169,919 of the 170,818 conformance checks agree.

### Changed

* Requires ex_tempo 2.4, Calendrical 2.5 and Localize 1.6.

## [v0.2.0] — 2026-11-01

### Breaking changes

* `Tempo.Holidays.day_start/1` replaces `day_start/2`: a day start is its calendar's, sunset at its own place (Mecca, Jerusalem), through `Tempo.day_start/1`, so `:evening`, `:sunset` and located day starts are gone, with `Tempo.Holidays.DayStart` and the optional `tz_world`.

### Added

* Requires ex_tempo 2.3 and Calendrical 2.4.

* Holiday names in the request's locale (`Tempo.Holidays.Names`): the dataset's in 77 languages, a Gettext catalog of MF2 messages (`Tempo.Holidays.Gettext`), then English, then the territory's own languages.

* `mix tempo.holidays.gettext` writes the catalog's template, `priv/gettext/holidays.pot`; `config :tempo_holidays, gettext: …` names an application's own backend. `Tempo.Holidays.Data.languages/1` gives a territory's own languages.

### Changed

* A holiday's `:name` is in the language of the `:locale` option, else of `Localize.get_locale/0`: an `en-US` process reads US names (`"Labor Day"`) where it read the dataset's generic English.

* A removal configured by name removes a holiday by its name in any language the dataset gives.

### Fixed

* A Hebrew holiday written with a traditional month is placed by its day start, where it was left a whole day without a word.

* A holiday the dataset names in no English reads in the territory's language (Glarus' `"Näfelser Fahrt"`), where its name was its rule; Czech, Japanese, Georgian, Latin and Norwegian names are kept under CLDR's codes.

* A territory code of other than two letters never names a file to read, where `Tempo.Holidays.Data.for_territory/2` read a path built from any string.

## [v0.1.0] — 2026-10-28

First release: public holidays for every territory in the [date-holidays](https://github.com/commenthol/date-holidays) dataset, as Tempo recurrences for any window. The [README](https://hexdocs.pm/tempo_holidays/readme.html) and the [user guide](https://hexdocs.pm/tempo_holidays/user-guide.html) describe it in full.

### Highlights

* **Every territory** — the 207 territories of date-holidays 3.38.0 and their subdivisions, with every holiday type, from a CLDR territory code or a BCP 47 locale.

* **Holidays as recurrences** — `Tempo.Holidays.holidays/2` gives a territory's holidays as a `Tempo.RecurrenceSet`, each rule read in its own calendar by `Tempo.DateRule`, and `Tempo.to_interval/2` gives the days of any window.

* **Observed days** — `:dates` gives a holiday on its substitute day, on its own date or on both; a bridge day, or a holiday moved off another, is decided against the set.

* **Holidays of your own** — `Tempo.Holidays.compile/2` reads a rule into a holiday, `add/3` and `remove/2` change a set, and `config :tempo_holidays, holidays:` changes a territory's for every request.

* **Day starts** — `day_start/2` (since 0.2.0 `day_start/1`) begins a holiday whose day begins at sunset on the evening before, at the calendar's reference place or a location of your own.

* **School terms** — `Tempo.Holidays.SchoolTerms.NSW`, New South Wales' public school terms, holidays and development days, matching every calendar published for 2016–2030.

* **Data you can update** — the data ships in the package, and `mix tempo.holidays.update` builds a newer date-holidays release into an application.

* **Conformance** — 169,799 of the 170,818 checks of date-holidays' fixture corpus agree and none disagree; the eight rules of the Bengali calendar are not read yet.
