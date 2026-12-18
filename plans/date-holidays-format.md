# date-holidays data format

**Status:** reference, 2026-12-18

The source dataset is [commenthol/date-holidays](https://github.com/commenthol/date-holidays), CC-BY-SA-3.0. Its format is defined by [`docs/specification.md`](https://github.com/commenthol/date-holidays/blob/master/docs/specification.md), the authority for the rule grammar, not the sample files.

## Structure

Per-country YAML under `data/countries/<CC>.yaml`, plus a shared `data/names.yaml`. A compiled bundle `data/holidays.json` is generated from them.

```yaml
holidays:
  <CC>:                 # IANA country code
    names: {en: …}
    dayoff: sunday      # default weekend day
    langs: [en, …]
    zones: [America/New_York, …]
    days:
      <rule string>:    # the grammar below — the map KEY
        name: {en: …, es: …}   # or `_name: <ref>` into names.yaml
        type: public|bank|school|optional|observance   # default public
        substitute: true       # appends "(substitute day)" to the name of a moved day
        disable: ['YYYY-MM-DD'] # and `enable:` to move
        note: …
    states:  { <state>: { names, langs, days, regions } }
    regions: { <region>: { names, days } }
```

## Reading the rules

The rule grammar is read by Tempo, as `Tempo.DateRule` (decision D5 in [rule-compiler.md](rule-compiler.md)), which reads a rule as date-holidays-parser does. `Tempo.Holidays.DateHolidays` maps each entry to a `%Holiday{}`: its rule text, its names in every language (codes mapped to CLDR's, as `CLAUDE.md` says), its type, its `active`, `disable` and `enable` dates, and whether date-holidays marks it `substitute: true`. `Tempo.Holidays.holidays/1` reads each rule with `Tempo.DateRule.parse/2`.

Every rule of the pinned dataset is read, in every calendar it uses: Gregorian, Easter and Orthodox Easter, equinoxes and solstices, Islamic (Umm al-Qura), Hebrew, Persian, Julian, Chinese, Korean, Vietnamese and Bengali. The build lists any rule it cannot read (`Tempo.Holidays.Build.unread_rules/1`); on date-holidays 4.0.1 there are none.

A holiday from another calendar than the Gregorian is given in its own calendar, and its metadata carries that calendar's module as `:calendar`; `Tempo.to_interval/2` gives its occurrences in a window, however many times it falls there.

## Conformance

`Tempo.Holidays.Fixtures` downloads the pinned date-holidays repository tarball and reads its `test/fixtures`. `Tempo.Holidays.Conformance` holds `holidays/1` to them, rule by rule and day by day. The `:conformance` test is excluded by default; run it with `mix test --only conformance`. On date-holidays 4.0.1 it checks 174,218 rules with none unsupported and none mismatched; the accepted differences are in the Conformance guide.

## Build pipeline

* **Source** (decided): the compiled `holidays.json` bundle of an exactly pinned date-holidays version from jsDelivr (`date-holidays@4.0.1` since 2026-12-17; `Tempo.Holidays.Build.pinned_version/0`). An exact pin makes the build reproducible, so the source need not be vendored in git. It keeps rule strings as `days` keys, so it parses with `:json` and fetches with `:httpc`, with no new dependency; the per-country YAML (needing `yaml_elixir`) is rejected on that basis.

* **Generate at build time**: the `:holidays` Mix compiler (`Tempo.Holidays.Build`) runs after the Elixir compiler and, when the pinned data or its data format is not already on disk, downloads the bundle and compiles every territory, its subdivisions included, to `priv/holidays/<CC>.etf`. It is a no-op once built, so warm builds and every consumer build touch no network. `mix tempo.holidays.update` forces a refresh.

* **No seed**: the compiled bundle is the only source; there is no hand-written fallback data.

## Tasks

* [x] Source decided: jsDelivr's `holidays.json` bundle of an exactly pinned date-holidays, `:json` and `:httpc`, no new dependency, no vendored source. Now 4.0.1.

* [x] `Tempo.Holidays.DateHolidays` maps a territory's `days` entries to `%Holiday{}`, resolving names (inline `name.<lang>`, `_name` into the shared `names` table, then the rule) and type, and dropping `false` (disabled) entries.

* [x] Build at compile time: the `:holidays` Mix compiler writes `priv/holidays/<CC>.etf` for every territory.

* [x] `Tempo.Holidays.Data` loads a territory's compiled holidays and its subdivisions'; no seed fallback.

* [x] States and regions: each subdivision's `days`, `langs` and names, merged over its parent's as date-holidays merges them.

* [x] Every calendar and grammar tier of the dataset, read by `Tempo.DateRule`: 0 unsupported rules in conformance.
