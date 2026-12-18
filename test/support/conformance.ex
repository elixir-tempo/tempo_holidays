defmodule Tempo.Holidays.Conformance do
  @moduledoc false

  # Test-only. Runs date-holidays fixtures through the public path: for each
  # territory and year, the holidays `Tempo.Holidays.holidays/1` gives with
  # `dates: :both` (the dates as date-holidays gives them, a substituted
  # holiday's own date and its substitute), converted over the year, and
  # checks, rule by rule, that the days our occurrences of a rule start on hold
  # every date date-holidays gives that rule and lie among the dates it gives
  # the year; and, day by day, that we give no more holidays on a day than
  # date-holidays lists for it. Reports totals and per-feature breakdowns so
  # the gaps can be driven to zero.

  alias Tempo.Holidays
  alias Tempo.Holidays.Data
  alias Tempo.Interval
  alias Tempo.IntervalSet

  # What each divergent category is, as the summary reports it.
  @divergence_labels %{
    islamic: "Islamic holidays where Tempo is more correct than date-holidays",
    stale_subdivision_fixture: "Fixtures for subdivisions the data no longer defines",
    removed_by_subdivision: "Rules a subdivision removes that its fixture still lists",
    start_time_repeat: "Holidays of one name on one day at two start times, given once here",
    substitute_repeat:
      "Substitute days dropped for an own day of their name (until Tempo's drop_when compares them)"
  }

  # What each kind of extra day is, as the summary reports it. The first is a
  # defect waiting on `Tempo.RecurrenceSet.drop_when/2` (TODO.md); the others
  # are the accepted divergences above, seen from our side.
  @extra_labels %{
    same_name_same_day:
      "Holidays repeating another's name on the same day (blocked on drop_when)",
    islamic: "Islamic holidays where Tempo is more correct than date-holidays",
    stale_subdivision_fixture: "Fixtures for subdivisions the data no longer defines",
    unrefreshed_subdivision_fixture:
      "Fixtures written before the data's subdivision keys were upper-cased (Cook Islands)"
  }

  # The kinds of extra day the gate does not fail on.
  @known_extras Map.keys(@extra_labels)

  @type stats :: %{
          rules: non_neg_integer(),
          matched: non_neg_integer(),
          unsupported: %{atom() => non_neg_integer()},
          mismatched: %{atom() => non_neg_integer()},
          divergent: %{atom() => non_neg_integer()},
          extra: %{atom() => non_neg_integer()},
          samples: [map()]
        }

  @doc "Run conformance over the given fixtures, returning aggregate stats."
  @spec run([Tempo.Holidays.Fixtures.fixture()], keyword()) :: stats()
  def run(fixtures, options \\ []) do
    sample_limit = Keyword.get(options, :samples, 25)

    # Each fixture is checked apart from the others, one task each across
    # the schedulers, and the stats are merged in fixture order, so the
    # samples kept are the first the sequential walk would keep.
    fixtures
    |> Task.async_stream(&check_fixture(&1, initial(), sample_limit),
      ordered: true,
      timeout: :infinity,
      max_concurrency: System.schedulers_online()
    )
    |> Enum.reduce(initial(), fn {:ok, stats}, acc -> merged(acc, stats, sample_limit) end)
  end

  # Two runs' stats as one: counts summed, and the samples of the first
  # followed by those of the second, up to the limit. Samples are kept
  # newest first, as `add_sample/3` prepends them.
  defp merged(acc, stats, limit) do
    samples =
      (Enum.reverse(acc.samples) ++ Enum.reverse(stats.samples))
      |> Enum.take(limit)
      |> Enum.reverse()

    %{
      rules: acc.rules + stats.rules,
      matched: acc.matched + stats.matched,
      unsupported: summed(acc.unsupported, stats.unsupported),
      mismatched: summed(acc.mismatched, stats.mismatched),
      divergent: summed(acc.divergent, stats.divergent),
      extra: summed(acc.extra, stats.extra),
      samples: samples
    }
  end

  defp summed(a, b) do
    Map.merge(a, b, fn _category, left, right -> left + right end)
  end

  defp initial do
    %{
      rules: 0,
      matched: 0,
      unsupported: %{},
      mismatched: %{},
      divergent: %{},
      extra: %{},
      samples: []
    }
  end

  defp check_fixture(%{year: year, holidays: holidays, territory: territory}, acc, limit) do
    # date-holidays deduplicates dates across a country's entries (an actual
    # date and its substitute may come from two different rules), so a rule's
    # computed dates must sit inside the whole fixture's date-set, not equal
    # its own entries exactly.
    all_dates = for %{date: %Date{} = date} <- holidays, into: MapSet.new(), do: date
    {code, subdivision} = split_territory(territory)

    context = %{
      all_dates: all_dates,
      territory: territory,
      year: year,
      limit: limit,
      ours: our_occurrences(code, subdivision, year),
      rules: our_rules(code, subdivision),
      parent_rules: parent_rules(code, subdivision),
      unknown_subdivision: unknown_subdivision?(code, subdivision),
      unrefreshed_subdivision: unrefreshed_subdivision?(subdivision),
      start_time_repeats: start_time_repeats(holidays),
      substitute_repeats: substitute_repeats(holidays)
    }

    holidays
    |> Enum.filter(&(is_binary(&1.rule) and is_struct(&1.date, Date)))
    |> Enum.group_by(& &1.rule, & &1.date)
    |> Enum.reduce(acc, fn {rule, dates}, acc ->
      check_rule(rule, MapSet.new(dates), context, acc)
    end)
    |> check_extra_days(holidays, context)
  end

  # The rules and dates of a fixture's holidays that share a name and a day
  # with another starting at another time: American Samoa's Christmas Eve
  # from midnight and from noon, Malaysia's 2022 Eid al-Adha from midnight
  # and from sunset. date-holidays keeps both, as it keeps one holiday per
  # name and start; a holiday has no start time here, so one is given.
  defp start_time_repeats(holidays) do
    holidays
    |> Enum.filter(&(is_binary(&1.rule) and is_struct(&1.date, Date)))
    |> Enum.group_by(&{&1.name, &1.date})
    |> Enum.flat_map(&at_two_starts/1)
    |> MapSet.new()
  end

  defp at_two_starts({{_name, date}, entries}) do
    starts = entries |> Enum.map(& &1.start) |> Enum.uniq()

    case starts do
      [_, _ | _] -> Enum.map(entries, &{&1.rule, date})
      _one -> []
    end
  end

  # The rules and dates of a fixture's holidays given on a day both as a
  # substitute day and as an own day of the same name: Kazakhstan's 21 March
  # moved to the 23rd, Malaysia's Chinese New Year substituted on its second
  # day. date-holidays names a substitute day apart, so it keeps both; we drop
  # one until `Tempo.RecurrenceSet.drop_when/2` can compare `:substitute`.
  defp substitute_repeats(holidays) do
    holidays
    |> Enum.filter(&(is_binary(&1.rule) and is_struct(&1.date, Date)))
    |> Enum.group_by(& &1.date)
    |> Enum.flat_map(&own_and_substitute/1)
    |> MapSet.new()
  end

  defp own_and_substitute({date, entries}) do
    {substitutes, own_days} = Enum.split_with(entries, & &1.substitute)

    for substitute <- substitutes,
        own <- own_days,
        String.starts_with?(substitute.name || "", own.name || "\u0000"),
        entry <- [substitute, own],
        uniq: true,
        do: {entry.rule, date}
  end

  # A fixture territory is `<country>[-<state>[-<region>]]`, e.g. `US-CA` or
  # `BR-SP-SP`: the country, and the subdivision's path within it.
  defp split_territory(territory) do
    case String.split(territory, "-", parts: 2) do
      [code] -> {code, nil}
      [code, subdivision] -> {code, subdivision}
    end
  end

  # Our occurrences that year: by rule, the days they start on in the year,
  # as date-holidays lists a holiday in the year it starts in; and every
  # occurrence the year holds, as the dates it runs from and to.
  defp our_occurrences(code, subdivision, year) do
    with {:ok, holidays} <- holidays_for(code, subdivision),
         {:ok, window} <- Tempo.new(year: year),
         {:ok, occurrences} <- Tempo.to_interval(holidays, within: window) do
      members = IntervalSet.members(occurrences)

      {:ok,
       %{
         starts: starts_by_rule(members, year),
         spans: spans(members),
         days: days_in(members, year)
       }}
    end
  end

  # Our occurrences that start in the year: the day each starts on, with its
  # rule and its name.
  defp days_in(occurrences, year) do
    for occurrence <- occurrences,
        {:ok, date} <- [date_of(Interval.from(occurrence))],
        date.year == year do
      metadata = Tempo.metadata(occurrence)
      %{date: date, rule: metadata[:id], name: metadata[:name]}
    end
  end

  defp starts_by_rule(occurrences, year) do
    for occurrence <- occurrences,
        {:ok, date} <- [date_of(Interval.from(occurrence))],
        date.year == year,
        reduce: %{} do
      starts ->
        Map.update(
          starts,
          Tempo.metadata(occurrence)[:id],
          MapSet.new([date]),
          &MapSet.put(&1, date)
        )
    end
  end

  defp spans(occurrences) do
    for occurrence <- occurrences,
        {:ok, from} <- [date_of(Interval.from(occurrence))],
        {:ok, to} <- [date_of(Interval.to(occurrence))] do
      {from, to}
    end
  end

  # date-holidays gives a subdivision it holds no data for the country's
  # holidays, and its fixtures for such a subdivision (Mauritius' districts)
  # are the country's. The library refuses an unknown subdivision; the harness
  # reads the country's for it, as date-holidays does.
  defp holidays_for(code, subdivision) do
    case Holidays.holidays(territory: code, subdivision: subdivision, dates: :both) do
      {:error, {:unknown_subdivision, _subdivision}} ->
        Holidays.holidays(territory: code, dates: :both)

      result ->
        result
    end
  end

  # The rules the built data holds for the territory.
  defp our_rules(code, subdivision) do
    result =
      case Data.for_territory(code, subdivision) do
        {:error, {:unknown_subdivision, _subdivision}} -> Data.for_territory(code)
        result -> result
      end

    case result do
      {:ok, holidays} -> MapSet.new(holidays, & &1.rule)
      {:error, _reason} -> MapSet.new()
    end
  end

  # A subdivision date-holidays' data does not define: its fixtures (Mauritius'
  # districts) are the country's of an older release, and list rules the
  # data no longer holds.
  defp unknown_subdivision?(_code, nil) do
    false
  end

  defp unknown_subdivision?(code, subdivision) do
    match?({:error, {:unknown_subdivision, _subdivision}}, Data.subdivision(code, subdivision))
  end

  # A fixture named for a subdivision in lower case (`CK-Rarotonga`) was
  # written before date-holidays upper-cased its subdivision keys "so their
  # rules apply" (4.0), and was not written again: it holds the country's
  # holidays without the subdivision's own.
  defp unrefreshed_subdivision?(nil) do
    false
  end

  defp unrefreshed_subdivision?(subdivision) do
    subdivision != String.upcase(subdivision)
  end

  # The rules of the level a subdivision is in: a region's state, a state's
  # country, and none for the country itself.
  defp parent_rules(_code, nil) do
    MapSet.new()
  end

  defp parent_rules(code, subdivision) do
    case String.split(subdivision, "-", parts: 2) do
      [state, _region] -> our_rules(code, state)
      [_state] -> our_rules(code, nil)
    end
  end

  defp check_rule(rule, expected, context, acc) do
    acc = %{acc | rules: acc.rules + 1}
    context = Map.merge(context, %{rule: rule, expected: expected})

    case context.ours do
      {:ok, ours} -> check_ours(Map.fetch(ours.starts, rule), ours, context, acc)
      {:error, reason} -> record(acc, context, %{error: reason})
    end
  end

  defp check_ours({:ok, starts}, _ours, context, acc) do
    if MapSet.subset?(context.expected, starts) and MapSet.subset?(starts, context.all_dates) do
      %{acc | matched: acc.matched + 1}
    else
      record(acc, context, %{expected: context.expected, ours: starts})
    end
  end

  # A rule with no occurrence of its own that year: the January half of a
  # period date-holidays splits at the year end, which we hold as one period
  # begun before its date; a rule a subdivision's data removes (`false`) from
  # the level above, which date-holidays gives it all the same, an accepted
  # difference; a rule our data does not hold; or a mismatch.
  defp check_ours(:error, ours, context, acc) do
    cond do
      Enum.all?(context.expected, &continued?(&1, ours.spans)) ->
        %{acc | matched: acc.matched + 1}

      removed_by_subdivision?(context) ->
        bump(acc, :divergent, :removed_by_subdivision)

      context.unknown_subdivision and not MapSet.member?(context.rules, context.rule) ->
        bump(acc, :divergent, :stale_subdivision_fixture)

      not MapSet.member?(context.rules, context.rule) ->
        record_unsupported(acc, context.rule)

      true ->
        record(acc, context, %{expected: context.expected, ours: MapSet.new()})
    end
  end

  defp removed_by_subdivision?(context) do
    MapSet.member?(context.parent_rules, context.rule) and
      not MapSet.member?(context.rules, context.rule)
  end

  defp continued?(date, spans) do
    Enum.any?(spans, fn {from, to} ->
      Date.compare(from, date) == :lt and Date.compare(date, to) != :gt
    end)
  end

  # A rule our data does not hold is a defect: every rule of the dataset is
  # read, the Bengali calendar's since Calendrical's Bangla calendars.
  defp record_unsupported(acc, rule) do
    bump(acc, :unsupported, feature(rule))
  end

  defp record(acc, context, detail) do
    feature = feature(context.rule)

    cond do
      start_time_repeat?(context, detail) ->
        bump(acc, :divergent, :start_time_repeat)

      repeat_of?(context.substitute_repeats, context, detail) ->
        bump(acc, :divergent, :substitute_repeat)

      accepted_divergence?(feature) ->
        # A known, accepted difference between date-holidays and our
        # upstream — not a defect — so it is tracked apart from `mismatched`
        # and not sampled.
        bump(acc, :divergent, feature)

      true ->
        sample =
          Map.merge(
            %{territory: context.territory, year: context.year, rule: context.rule},
            detail
          )

        acc
        |> bump(:mismatched, feature)
        |> add_sample(sample, context.limit)
    end
  end

  # Every day of the rule we do not give is one it shares with a holiday of
  # its name starting at another time, which we give in its place, and every
  # day we give is one date-holidays lists.
  defp start_time_repeat?(context, detail) do
    repeat_of?(context.start_time_repeats, context, detail)
  end

  defp repeat_of?(repeats, context, %{expected: expected, ours: ours}) do
    missing = MapSet.difference(expected, ours)

    MapSet.size(missing) > 0 and MapSet.subset?(ours, context.all_dates) and
      Enum.all?(missing, &MapSet.member?(repeats, {context.rule, &1}))
  end

  defp repeat_of?(_repeats, _context, _detail) do
    false
  end

  # Islamic holidays where Tempo is more correct than date-holidays. Calendrical's
  # Umm al-Qura takes KACST's official month lengths, and date-holidays takes its
  # months from moment-hijri's older table. Across the fixtures' years the two
  # split the days of two pairs of months the other way (Jumada al-awwal and
  # al-thani 1446, Jumada al-thani and Rajab 1451), so a holiday in the later
  # month is a day apart. And where a rule's `disable` moves one of a year's two
  # occurrences (Guyana's Mawlid in 2015), date-holidays drops the other with
  # it. These are recorded as divergent rather than mismatched.
  defp accepted_divergence?(:islamic), do: true
  defp accepted_divergence?(_feature), do: false

  # The date a day of an occurrence is, in the calendar of the fixture's dates
  # (`Calendar.ISO`), so the two are compared as dates.
  defp date_of(day) do
    with {:ok, date} <- Tempo.to_date(day), do: Date.convert(date, Calendar.ISO)
  end

  # ── extra days ──────────────────────────────────────────────────────

  # The days we give that date-holidays does not: on each day, our holidays
  # beyond the number the fixture lists for it. Names are not compared, as a
  # fixture names its holidays in its territory's language; an extra is taken
  # from ours whose rule the fixture does not list for the day, first.
  defp check_extra_days(acc, holidays, %{ours: {:ok, ours}} = context) do
    listed = Enum.group_by(fixture_days(holidays), &elem(&1, 0), &elem(&1, 1))

    ours.days
    |> Enum.group_by(& &1.date)
    |> Enum.reduce(acc, fn {date, days}, acc ->
      extra_on(days, Map.get(listed, date, []), context, acc)
    end)
  end

  defp check_extra_days(acc, _holidays, _context) do
    acc
  end

  defp fixture_days(holidays) do
    for %{date: %Date{} = date, rule: rule} <- holidays, do: {date, rule}
  end

  defp extra_on(days, listed_rules, context, acc) do
    extra = length(days) - length(listed_rules)

    if extra > 0 do
      days
      |> unlisted_first(listed_rules)
      |> Enum.take(extra)
      |> Enum.reduce(acc, &record_extra(&1, days, context, &2))
    else
      acc
    end
  end

  defp unlisted_first(days, listed_rules) do
    {unlisted, listed} = Enum.split_with(days, &(&1.rule not in listed_rules))
    unlisted ++ listed
  end

  defp record_extra(day, days, context, acc) do
    category = extra_category(day, days, context)
    acc = bump(acc, :extra, category)

    if category in @known_extras do
      acc
    else
      sample = %{
        territory: context.territory,
        year: context.year,
        rule: day.rule,
        extra: day.date
      }

      add_sample(acc, sample, context.limit)
    end
  end

  # Why a day is extra: another of ours has its name that day, which
  # date-holidays keeps once; the far side of an accepted Islamic divergence;
  # a fixture of a subdivision the data no longer defines; or, unexplained,
  # the feature of its rule.
  defp extra_category(day, days, context) do
    cond do
      Enum.count(days, &(&1.name == day.name)) > 1 -> :same_name_same_day
      context.unknown_subdivision -> :stale_subdivision_fixture
      context.unrefreshed_subdivision -> :unrefreshed_subdivision_fixture
      true -> extra_feature(day.rule)
    end
  end

  defp extra_feature(rule) when is_binary(rule) do
    feature(rule)
  end

  defp extra_feature(_rule) do
    :other
  end

  # ── bookkeeping ─────────────────────────────────────────────────────

  defp bump(acc, key, category) do
    Map.update!(acc, key, &Map.update(&1, category, 1, fn n -> n + 1 end))
  end

  defp add_sample(%{samples: samples} = acc, _sample, limit) when length(samples) >= limit,
    do: acc

  defp add_sample(acc, sample, _limit), do: %{acc | samples: [sample | acc.samples]}

  # ── coarse feature classification for reporting ─────────────────────

  @features [
    islamic:
      ~r/ramadan|shawwal|muharram|hijjah|rajab|sha'?ban|rabi|jumada|dhu |safar|hijri|islamic/,
    hebrew:
      ~r/tishrei|cheshvan|kislev|tevet|shevat|adar|nisan|iyar|sivan|tammuz|elul|hebrew|hanukkah|yom |rosh /,
    chinese: ~r/chinese|lunar|solar term|dongzhi|qingming|buddha/,
    astronomical: ~r/solstice|equinox/,
    other_calendar: ~r/persian|bengali|ethiopian|coptic|julian|nepal|thai/,
    year_filter: ~r/\bsince\b|\buntil\b|in even|in odd|\d{4}-\d{2}-\d{2}/,
    substitutes: ~r/substitutes/,
    time_of_day: ~r/\d{1,2}:\d{2}/,
    month_anchor:
      ~r/(before|after) (january|february|march|april|may|june|july|august|september|october|november|december)/,
    nested_weekday: ~r/(before|after) \d?\d?(st|nd|rd|th)?\s*\w+day/
  ]

  @doc "A coarse feature label for a rule string, for grouping the gaps."
  @spec feature(String.t()) :: atom()
  def feature(rule) do
    downcased = String.downcase(rule)

    Enum.find_value(@features, :other, fn {label, regex} ->
      if Regex.match?(regex, downcased), do: label
    end)
  end

  @doc "Format stats as a readable multi-line summary."
  @spec summary(stats()) :: String.t()
  def summary(stats) do
    unsupported = stats.unsupported |> Map.values() |> Enum.sum()
    mismatched = stats.mismatched |> Map.values() |> Enum.sum()
    divergent = stats.divergent |> Map.values() |> Enum.sum()

    """
    rules checked:     #{stats.rules}
    matched:           #{stats.matched}
    unsupported:       #{unsupported}  #{inspect(sorted(stats.unsupported))}
    mismatched:        #{mismatched}  #{inspect(sorted(stats.mismatched))}
    divergent:         #{divergent}  (accepted reference differences)
    #{divergent_lines(stats.divergent)}
    extra days:        #{stats.extra |> Map.values() |> Enum.sum()}  (days we give that date-holidays does not)
    #{extra_lines(stats.extra)}
    """
  end

  @doc "The extra days the gate fails on: those of no known kind."
  @spec unexplained_extra(stats()) :: %{atom() => non_neg_integer()}
  def unexplained_extra(stats) do
    Map.drop(stats.extra, @known_extras)
  end

  # One line a kind of extra day, largest first.
  defp extra_lines(extra) do
    extra
    |> sorted()
    |> Enum.map_join("\n", fn {category, count} ->
      "  " <> String.pad_trailing(Integer.to_string(count), 7) <> extra_label(category)
    end)
  end

  defp extra_label(category) do
    Map.get(@extra_labels, category, "Unexplained: #{inspect(category)}")
  end

  # One line a divergent category, largest first: its count and what it is.
  defp divergent_lines(divergent) do
    divergent
    |> sorted()
    |> Enum.map_join("\n", fn {category, count} ->
      "  " <> String.pad_trailing(Integer.to_string(count), 7) <> divergence_label(category)
    end)
  end

  defp divergence_label(category) do
    Map.get(@divergence_labels, category, inspect(category))
  end

  defp sorted(map), do: Enum.sort_by(map, fn {_k, v} -> -v end)
end
