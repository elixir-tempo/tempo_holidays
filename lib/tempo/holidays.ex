defmodule Tempo.Holidays do
  @moduledoc """
  Holidays as Tempo recurrences, for any window.

  A holiday is a *recurrence*, not a date: "Christmas is the 25th of
  December", "Thanksgiving is the fourth Thursday of November". A territory's
  holidays are a recurrence set (a `t:Tempo.t/0`) — one member per holiday, each
  tagged with the holiday's metadata — and `Tempo.to_interval/2` converts
  it to the set (a `t:Tempo.t/0`) of the holidays in a window, each
  occurrence tagged the same way. Because both are Tempo values, holidays
  compose with anything else through set algebra.

  The data is the [date-holidays](https://github.com/commenthol/date-holidays)
  dataset for every territory, carrying every `:type` (public holidays through
  to observances). Fixed dates and weekday-in-month holidays are ISO 8601-2
  selections (`FL12M25DN`, `FL6M1K2IN`); Easter-relative holidays are windows
  off the computed `(easter)e` event; Islamic, Hebrew and other calendar
  holidays are recurrences in their own calendar, which a set of occurrences
  brings to the one calendar it is in; a holiday
  observed on its own date and a substitute day is a nested set of both; and a
  bridge day or a holiday moved off another is a conditional member
  (`Tempo.RecurrenceSet.keep_when/2`, `move_when/2`), resolved against the
  others when the set converts.

  Each holiday's metadata is `:id` (its date-holidays rule, unique within the
  set, where names repeat), `:name` and `:type`; a substitute day adds
  `substitute: true` where date-holidays marks its entry a substitute, and a holiday whose rule is in another calendar than the
  Gregorian adds `:calendar`, that calendar's module. The set's own metadata
  names its territory, its subdivision and the `:dates` it gives.

  The primary API is `holidays/1`. `add/3` and `remove/2` change the holidays
  it gives with holidays of your own, and the `:holidays` configuration
  changes a territory's for every request; `compile/2` reads a holiday from a
  rule in the dataset's grammar, and `day_start/2` projects the Islamic and
  Hebrew holidays whose day begins at sunset onto the evening before.

  ## Example

      {:ok, holidays} = Tempo.Holidays.holidays(territory: :AU)
      {:ok, this_year} = Tempo.to_interval(holidays, within: ~o"2026")

      {:ok, clashes} = Tempo.intersection(my_diary, holidays, metadata: :merge)

  > *"Australia's **holidays** are a set of recurrences. **This year's** are the
  > days they fall on in 2026; the diary's **clashes** are its entries that fall
  > on one, each labelled with the holiday it hit."*

  """

  alias Tempo.Holidays.{Data, Holiday, Locale, Names}
  alias Tempo.Interval
  alias Tempo.IntervalSet
  alias Tempo.RecurrenceSet

  @typedoc """
  The dates a holiday observed on another day is given on: `:substitute` the
  day it is observed on, `:gazetted` its own date, or `:both`.
  """
  @type dates :: :substitute | :gazetted | :both

  @typedoc """
  The category a holiday falls under, following
  [date-holidays](https://github.com/commenthol/date-holidays): a `:public`
  holiday is a statutory day off, `:bank` a banking holiday, `:school` a school
  holiday, `:optional` a day observed at the holder's discretion, and
  `:observance` a marked but non-statutory day.
  """
  @type holiday_type :: :public | :bank | :school | :optional | :observance

  @holiday_types [:public, :bank, :school, :optional, :observance]

  @dates [:substitute, :gazetted, :both]

  @options [:territory, :locale, :subdivision, :include, :exclude, :dates]

  @rule_options [:id, :name, :type, :metadata, :dates]

  @config_options [:add, :remove]

  # The occurrences of a set read as it is walked that `day_start/1` reads for
  # the place of its sunset holidays: more than a year's holidays anywhere.
  @lookahead 500

  @doc """
  Returns a territory's holidays as a recurrence set.

  Each member is one holiday — its recurrence, a nested set of its own date and
  its substitute days, or a conditional member for a bridge day or a holiday
  moved off another — tagged with `:id`, `:name` and `:type` metadata. The
  set's own metadata names the territory, and the subdivision when one is given.
  `Tempo.to_interval/2` converts it to the holidays in a window.

  A period date-holidays splits over the year end, because its data cannot run
  one past it, is one member: Victoria's summer school holidays run from
  December to the end of January, 31 December included.

  A selection by type never changes a holiday's date: a kept holiday that moves
  off another (Näfelser Fahrt off Maundy Thursday, an observance) carries the
  holidays it depends on when their type is left out.

  Holidays of your own change a territory's in two ways. `add/3` and
  `remove/2` change the set this function returns. `config :tempo_holidays,
  holidays:` changes a territory's holidays for every request, keyed by
  territory, or by territory and subdivision, each with an `:add` (rules, each
  a rule or `{rule, options}` with the options of `add/3`) and a `:remove`
  (ids or names). A territory's apply to its subdivisions too, and a
  subdivision's come after its territory's, each added holiday in place of
  one of its id. The configured holidays are the territory's, so a selection
  by type selects them as it does the dataset's. The configuration is read at
  each request.

      config :tempo_holidays,
        holidays: [
          AU: [add: [{"1st friday in December", name: "Company Day", type: :optional}]],
          BR: [remove: ["Election Day"]],
          "AU-VIC": [add: [{"11-02", name: "Office Closure"}]]
        ]

  ### Arguments

  * `options` is a keyword list of the options below.

  ### Options

  * `:territory` — a CLDR territory code, validated (`territory: :SA` is Saudi
    Arabia). It wins over `:locale` when both are given.

  * `:locale` — a BCP 47 locale identifier or `t:Localize.LanguageTag.t/0` whose
    territory is derived (`locale: "en-US-u-sd-usca"` selects California), and
    the language holidays are named in (`Tempo.Holidays.Names`). With
    `:territory`, it names the language alone (`territory: :US, locale: "de"`).
    The default is `Localize.get_locale/0`'s language, for the names.

  * With neither `:territory` nor `:locale`, the territory is
    `Tempo.Territory.resolve(nil)`'s: the `:default_territory` of the
    `:ex_tempo` application, and failing that the current locale's.

  * `:subdivision` — a subdivision code, the ISO 3166-2 part after the
    territory's (`"ENG"`, `"CA"`), or the whole code (`"GB-ENG"`), in place of
    a locale's `u-sd` subdivision. It names a subdivision at whichever level
    the data holds it: a state, or a region by its own code or by its path from
    its state (`"CA-LA"`, Los Angeles, where `"LA"` alone is Louisiana). See
    `Tempo.Holidays.Data.subdivision/2`.

  * `:include` — the `t:holiday_type/0` to keep, a type or a list of them. The
    default is every type.

  * `:exclude` — the `t:holiday_type/0` to leave out, a type or a list of them,
    winning over `:include`. The default is none.

  * `:dates` — the dates a holiday observed on another day is given on, when
    its own date falls on a weekend, say:

    * `:substitute` — the day it is observed on: its substitute day in place
      of its own date, so each holiday is counted once. The default.

    * `:gazetted` — its own date alone, the date its law names.

    * `:both` — its own date and its substitute day, as date-holidays gives
      them. A holiday the data moves to another day, rather than observing on
      both, is on the day it moves to.

  ### Returns

  * `{:ok, recurrence_set}` — a recurrence set (a `t:Tempo.t/0`) of the
    holidays: the territory's, with a subdivision's own in place of the ones
    it redefines. Its metadata names the territory, the subdivision when one
    is given, and the `:dates` it gives, or

  * `{:error, reason}` — `{:unknown_territory, territory}`,
    `{:invalid_locale, target}`, `{:unknown_subdivision, subdivision}`,
    `{:ambiguous_subdivision, subdivision}`, `{:invalid_holiday_type, value}`,
    `{:invalid_dates, value}`, `{:invalid_config, entry}` or
    `{:invalid_option, option}`, or

  * an error `compile/2` returns for a rule the configuration adds, or
    `Tempo.Territory.resolve/1` for the default territory.

  ### Examples

      iex> {:ok, holidays} = Tempo.Holidays.holidays(territory: :AU)
      iex> holidays |> Tempo.RecurrenceSet.members() |> Enum.map(&Tempo.metadata(&1).name) |> Enum.take(2)
      ["New Year’s Day", "Australia Day"]
      iex> Tempo.metadata(holidays)
      %{territory: "AU", dates: :substitute}

      iex> {:ok, austria} = Tempo.Holidays.holidays(locale: "de-AT")
      iex> austria |> Tempo.RecurrenceSet.members() |> Enum.map(&Tempo.metadata(&1).name) |> Enum.take(2)
      ["Neujahr", "Heilige Drei Könige"]

      iex> {:ok, banking} = Tempo.Holidays.holidays(territory: :AT, include: :bank)
      iex> banking |> Tempo.RecurrenceSet.members() |> Enum.map(&Tempo.metadata(&1).type) |> Enum.uniq()
      [:bank]

      iex> import Tempo.Sigils
      iex> {:ok, england} = Tempo.Holidays.holidays(territory: :GB, subdivision: "ENG", exclude: :observance)
      iex> {:ok, this_year} = Tempo.to_interval(england, within: ~o"2026")
      iex> Tempo.IntervalSet.count(this_year)
      8

  """
  @spec holidays(keyword()) ::
          {:ok, Tempo.t()} | {:error, {atom(), term()} | Exception.t()}
  def holidays(options \\ [])

  def holidays(options) when is_list(options) do
    with {:ok, request} <- requested(options) do
      members = selected_members(request)
      RecurrenceSet.new(members, metadata: request.metadata)
    end
  end

  def holidays(options) do
    {:error, {:invalid_option, options}}
  end

  @doc """
  Returns one holiday of a territory, by its name or id.

  A holiday is returned as `holidays/1` builds it, with its id, name and
  type in its metadata. A name can belong to more than one holiday —
  England's Christmas Day is its date and a substitute day of its own — and
  then the result is a set of every holiday of that name. A holiday decided
  against others, a bridge day or a holiday moved off another, carries the
  holidays it depends on, as `holidays/1` does when its type leaves them out.

  ### Arguments

  * `name` is a holiday's id or its name in any language the data or the
    configuration gives it (`"Christmas Day"`, `"Christtag"`). A holiday's id
    is its rule, unless `add/3` gave it another.

  * `options` is a keyword list of the options below.

  ### Options

  * `:territory` — the territory whose holiday it is, a CLDR territory code
    (`:US`, `"GB"`). It wins over `:locale` when both are given.

  * `:locale` — a BCP 47 locale identifier or `t:Localize.LanguageTag.t/0`
    whose territory is taken (`"de-AT"` is Austria, `"en-US-u-sd-usca"`
    California) and whose language the holiday is named in. The default is
    `Localize.get_locale/0`, for the name.

  * With neither `:territory` nor `:locale`, the territory is
    `Tempo.Territory.resolve(nil)`'s: the `:default_territory` of the
    `:ex_tempo` application, and failing that the current locale's.

  * The other options of `holidays/1`: `:subdivision`, `:include`,
    `:exclude` and `:dates`. `:include` and `:exclude` narrow the holidays of
    the name found.

  ### Returns

  * `{:ok, holiday}` — the holiday (a `t:Tempo.t/0`) when one holiday has
    that name or id, as it is a member of the set `holidays/1` returns, with
    its `:id`, `:name` and `:type` in its metadata, or

  * `{:ok, recurrence_set}` — a recurrence set (a `t:Tempo.t/0`) of the
    holidays when more than one has that name, with the metadata
    `holidays/1` gives its set, or

  * `{:error, {:unknown_holiday, name}}` when no holiday the request keeps
    has that name or id, or

  * `{:error, {:invalid_name, name}}` for a name that is not a string, or

  * an error `holidays/1` returns for the same options, or
    `Tempo.Territory.resolve/1` for the default territory.

  ### Examples

      iex> import Tempo.Sigils
      iex> {:ok, christmas} = Tempo.Holidays.holiday("Christmas Day", territory: :US)
      iex> Tempo.metadata(christmas).name
      "Christmas Day"
      iex> {:ok, days} = Tempo.to_interval(christmas, within: ~o"2026/2028")
      iex> Tempo.IntervalSet.map(days, &Tempo.to_iso8601!(Tempo.Interval.from(&1)))
      ["2026Y12M25D", "2027Y12M24D", "2028Y12M25D"]

      iex> {:ok, christmas} = Tempo.Holidays.holiday("Christmas Day", territory: :US, dates: :gazetted)
      iex> Tempo.to_iso8601(christmas)
      {:ok, "R/../P1Y/FL12M25DN"}

      iex> {:ok, christtag} = Tempo.Holidays.holiday("Christmas Day", locale: "de-AT")
      iex> Tempo.metadata(christtag).name
      "Christtag"

      iex> Tempo.Holidays.holiday("Christmas", territory: :US)
      {:error, {:unknown_holiday, "Christmas"}}

  """
  @spec holiday(String.t(), keyword()) ::
          {:ok, Tempo.t()} | {:error, {atom(), term()} | Exception.t()}
  def holiday(name, options \\ [])

  def holiday(name, options) when is_binary(name) and is_list(options) do
    with {:ok, request} <- requested(options) do
      members = named_members(request, name)
      holiday_of(members, name, request.metadata)
    end
  end

  def holiday(name, options) when is_binary(name) do
    {:error, {:invalid_option, options}}
  end

  def holiday(name, _options) do
    {:error, {:invalid_name, name}}
  end

  # The territory a request names by option. With neither `:territory` nor
  # `:locale`, it is Tempo's default territory; with either, the options name
  # it (`Tempo.Holidays.Locale.resolve/2`, `:territory` winning).
  defp requested_territory(options) do
    if Keyword.has_key?(options, :territory) or Keyword.has_key?(options, :locale) do
      {:ok, nil}
    else
      Tempo.Territory.resolve(nil)
    end
  end

  # The members of the holidays of a name, of the types a request keeps, each
  # carrying the holidays it is decided against: no other holiday is in its set.
  defp named_members(request, name) do
    named =
      for {holiday, _expression} = named <- request.holidays,
          holiday.type in request.types,
          named_in?(named, [name]),
          member <- holiday_member(holiday, elem(named, 1), request.holidays, [], request.dates),
          do: {holiday, member}

    without_repeats(named, request.languages)
  end

  defp holiday_of([], name, _metadata) do
    {:error, {:unknown_holiday, name}}
  end

  defp holiday_of([member], _name, _metadata) do
    {:ok, member}
  end

  defp holiday_of([_, _ | _] = members, _name, metadata) do
    RecurrenceSet.new(members, metadata: metadata)
  end

  # What a request asks for: the territory's holidays, the dataset's and the
  # configured, each beside its expression and named in the request's locale;
  # the types it keeps, the dates it gives and the metadata of its set.
  defp requested(options) do
    with :ok <- known_options(options, @options),
         {:ok, types} <- selected_types(options),
         {:ok, dates} <- selected_dates(options),
         {:ok, target} <- requested_territory(options),
         {:ok, resolved} <- Locale.resolve(target, options),
         {:ok, subdivision} <- Data.subdivision(resolved.territory, resolved.subdivision),
         {:ok, changes} <- configured_changes(resolved.territory, subdivision),
         {:ok, dataset} <- read_holidays(resolved.territory, subdivision, dates),
         {:ok, territorial} <- with_own(dataset, changes, dates),
         {:ok, locale} <- names_locale(options),
         {:ok, languages} <- Data.languages(resolved.territory, subdivision) do
      {:ok,
       %{
         holidays: in_locale(territorial, locale, languages),
         languages: languages,
         types: types,
         dates: dates,
         metadata: set_metadata(resolved.territory, subdivision, dates)
       }}
    end
  end

  # The locale a request's holiday names are read in: the `:locale` option's,
  # or the process's.
  defp names_locale(options) do
    case Keyword.fetch(options, :locale) do
      {:ok, locale} -> validated_locale(locale)
      :error -> {:ok, Localize.get_locale()}
    end
  end

  defp validated_locale(locale) do
    case Localize.validate_locale(locale) do
      {:ok, tag} -> {:ok, tag}
      {:error, _exception} -> {:error, {:invalid_locale, locale}}
    end
  end

  # Each holiday named as the locale reads it (`Tempo.Holidays.Names`), on
  # its expression's metadata too.
  defp in_locale(territorial, locale, languages) do
    Enum.map(territorial, fn {holiday, expression} ->
      name = Names.name(holiday, locale, languages)
      metadata = Map.put(Tempo.metadata(expression), :name, name)
      {%{holiday | name: name}, Tempo.put_metadata(expression, metadata)}
    end)
  end

  # A request's members: the territory's holidays, the dataset's and the
  # configured, of the types it keeps.
  defp selected_members(%{holidays: territorial, types: types, dates: dates} = request) do
    selected =
      for {holiday, expression} <- territorial,
          holiday.type in types,
          member <- holiday_member(holiday, expression, territorial, types, dates),
          do: {holiday, member}

    without_repeats(selected, request.languages)
  end

  # date-holidays gives a holiday once on a day: of the holidays of one name
  # that start on the same day, it keeps the first in its order (`ranked/2`).
  # The name is the one in the territory's own language (`repeat_name/2`), as
  # date-holidays names a territory's holidays, so a repeat is the same in
  # every locale.
  # So each holiday is dropped where one of its name ranked before it starts
  # (`Tempo.RecurrenceSet.drop_when/2`), and kept on every other day: NSW's
  # Anzac Day on a Saturday is given once, and its Monday kept. date-holidays
  # names a substitute day apart, so one is dropped only for another
  # (`matching: [:substitute]`): Kazakhstan's 21 March moved to the 23rd is
  # kept beside the 23rd's own Nauryz.
  #
  # A set is in its first member's calendar, so a holiday and those it is
  # dropped for are read in it first, as the set would read them. A member
  # decided against the set by a type (`falls_on: %{type: ...}`) can be
  # neither dropped nor judged inside another's condition, so it is left as
  # it is: the only one with a namesake, Japan's 22 September bridge, never
  # shares a day with it.
  defp without_repeats([], _languages) do
    []
  end

  defp without_repeats([{_holiday, first} | _rest] = pairs, languages) do
    ranked = Enum.with_index(pairs)

    Enum.map(ranked, fn {{_holiday, member}, _index} = pair ->
      winners = winners_of(pair, ranked, languages)
      dropped_where(member, winners, first.calendar)
    end)
  end

  defp winners_of({{holiday, _member}, index}, ranked, languages) do
    name = repeat_name(holiday, languages)

    for {{other, member}, other_index} <- ranked,
        repeat_name(other, languages) == name,
        ranked(other, other_index) < ranked(holiday, index),
        is_nil(conditional_type(member)),
        do: member
  end

  # A holiday's name in the first of the territory's languages it is named
  # in, as date-holidays names it; its name as given where it has none.
  defp repeat_name(%Holiday{names: names, name: name}, languages) do
    Enum.find_value(languages, name, &Map.get(names, &1))
  end

  # date-holidays' order of the holidays that start on one day: public before
  # bank, school, optional and observance; then a rule with no `substitutes`
  # or `and if`; then the shorter rule; then the earlier in the data.
  defp ranked(%Holiday{type: type, rule: rule}, index) do
    substitution = if Regex.match?(~r/substitutes|and if /, rule), do: 1, else: 0
    type_rank = Enum.find_index(@holiday_types, &(&1 == type))
    {type_rank, substitution, String.length(rule), index}
  end

  defp dropped_where(member, [], _calendar) do
    member
  end

  defp dropped_where(member, [_ | _] = winners, calendar) do
    if is_nil(conditional_type(member)) do
      member
      |> in_calendar(winners, calendar)
      |> dropped_member(member)
    else
      member
    end
  end

  defp in_calendar(member, winners, calendar) do
    with {:ok, member} <- Tempo.to_calendar(member, calendar),
         {:ok, winners} <- all_in_calendar(winners, calendar),
         {:ok, falls_on} <- RecurrenceSet.new(winners) do
      {:ok, member, falls_on}
    end
  end

  defp all_in_calendar(members, calendar) do
    Enum.reduce_while(members, {:ok, []}, fn member, {:ok, converted} ->
      case Tempo.to_calendar(member, calendar) do
        {:ok, in_calendar} -> {:cont, {:ok, converted ++ [in_calendar]}}
        {:error, _reason} = error -> {:halt, error}
      end
    end)
  end

  # A holiday that cannot be read in the set's calendar is given as it is.
  defp dropped_member({:ok, member, falls_on}, _original) do
    RecurrenceSet.drop_when(member,
      falls_on: falls_on,
      metadata: Tempo.metadata(member),
      matching: [:substitute]
    )
  end

  defp dropped_member({:error, _reason}, original) do
    original
  end

  defp known_options(options, known) when is_list(options) do
    case Enum.reject(options, &known_option?(&1, known)) do
      [] -> :ok
      [{option, _value} | _rest] -> {:error, {:invalid_option, option}}
      [other | _rest] -> {:error, {:invalid_option, other}}
    end
  end

  defp known_options(options, _known), do: {:error, {:invalid_option, options}}

  defp known_option?({option, _value}, known), do: option in known
  defp known_option?(_other, _known), do: false

  # The holiday types a request keeps: those its `:include` names, less those
  # its `:exclude` names.
  defp selected_types(options) do
    with {:ok, included} <- holiday_types(Keyword.get(options, :include, @holiday_types)),
         {:ok, excluded} <- holiday_types(Keyword.get(options, :exclude, [])) do
      {:ok, included -- excluded}
    end
  end

  defp holiday_types(types) when is_list(types) do
    case Enum.reject(types, &(&1 in @holiday_types)) do
      [] -> {:ok, types}
      [invalid | _rest] -> {:error, {:invalid_holiday_type, invalid}}
    end
  end

  defp holiday_types(type) when is_atom(type) do
    holiday_types([type])
  end

  defp holiday_types(other) do
    {:error, {:invalid_holiday_type, other}}
  end

  # An `:add` or `:remove` is one item or a list of them.
  defp items(items) when is_list(items) do
    items
  end

  defp items(item) do
    [item]
  end

  # The rules an `:add` names, each a rule or a rule and the options of
  # `compile/2`.
  defp added_rules([], rules) do
    {:ok, Enum.reverse(rules)}
  end

  defp added_rules([rule | rest], rules) when is_binary(rule) do
    added_rules(rest, [{rule, []} | rules])
  end

  defp added_rules([{rule, options} = added | rest], rules)
       when is_binary(rule) and is_list(options) do
    added_rules(rest, [added | rules])
  end

  defp added_rules([other | _rest], _rules) do
    {:error, {:invalid_rule, other}}
  end

  # The ids or names a `:remove` or `remove/2` names.
  defp removed_names([], names) do
    {:ok, Enum.reverse(names)}
  end

  defp removed_names([name | rest], names) when is_binary(name) do
    removed_names(rest, [name | names])
  end

  defp removed_names([other | _rest], _names) do
    {:error, {:invalid_name, other}}
  end

  # The configured changes to a territory's holidays, in the order they
  # apply: its territory's, then its subdivision's. Each is a list of ids or
  # names to leave out and a list of rules to add.
  defp configured_changes(territory, subdivision) do
    entries = Application.get_env(:tempo_holidays, :holidays, [])

    with {:ok, entries} <- configured_entries(entries, []) do
      changes =
        entries
        |> Enum.filter(&applies?(&1, territory, subdivision))
        |> Enum.sort_by(&depth/1)
        |> Enum.map(&elem(&1, 1))

      {:ok, changes}
    end
  end

  defp configured_entries([], entries) do
    {:ok, Enum.reverse(entries)}
  end

  defp configured_entries([{key, options} = entry | rest], entries)
       when is_atom(key) or is_binary(key) do
    case configured_change(options) do
      {:ok, change} -> configured_entries(rest, [{config_path(key), change} | entries])
      {:error, _reason} -> {:error, {:invalid_config, entry}}
    end
  end

  defp configured_entries([entry | _rest], _entries) do
    {:error, {:invalid_config, entry}}
  end

  defp configured_entries(entries, _entries) do
    {:error, {:invalid_config, entries}}
  end

  # A config key, `:AU` or `:"US-CA"`, as its territory and the path of its
  # subdivision.
  defp config_path(key) do
    key
    |> to_string()
    |> String.upcase()
    |> String.split("-", parts: 2)
  end

  # A territory's entry applies to it and its subdivisions; a subdivision's
  # to it and the regions within it.
  defp applies?({[territory], _options}, territory, _subdivision) do
    true
  end

  defp applies?({[territory, path], _options}, territory, subdivision)
       when is_binary(subdivision) do
    code = String.upcase(subdivision)
    code == path or String.starts_with?(code, path <> "-")
  end

  defp applies?(_entry, _territory, _subdivision) do
    false
  end

  defp depth({path, _change}) do
    length(path)
  end

  # A configured entry's `:add` names the rules it adds and its `:remove` the
  # ids or names of the holidays it leaves out.
  defp configured_change(options) do
    with :ok <- known_options(options, @config_options),
         {:ok, rules} <- added_rules(items(Keyword.get(options, :add, [])), []),
         {:ok, names} <- removed_names(items(Keyword.get(options, :remove, [])), []) do
      {:ok, {names, rules}}
    end
  end

  # The dataset's holidays with each configured change applied in turn: the
  # holidays it names left out, then its own added, each in place of a
  # holiday of its id.
  defp with_own(read, [], _dates) do
    {:ok, read}
  end

  defp with_own(read, [{names, holidays} | changes], dates) do
    with {:ok, added} <- read_added(holidays, dates, []) do
      with_own(without(read, names, added) ++ added, changes, dates)
    end
  end

  # Holidays less those of the names and of the ids of the added.
  defp without(read, names, added) do
    Enum.reject(read, &(named_in?(&1, names) or same_id?(&1, added)))
  end

  defp read_added([], _dates, added) do
    {:ok, Enum.reverse(added)}
  end

  defp read_added([{rule, options} | rest], dates, added) do
    with {:ok, holiday} <- read_own(rule, options, dates) do
      read_added(rest, dates, [holiday | added])
    end
  end

  # A configured holiday, beside the holiday it stands for.
  defp read_own(rule, options, dates) do
    with {:ok, expression} <- compiled_own(rule, options, dates) do
      %{name: name, type: type} = Tempo.metadata(expression)
      {:ok, {%Holiday{rule: rule, name: name, type: type}, expression}}
    end
  end

  # A holiday of your own, read with the `:dates` of the holidays it joins as
  # `compile/2` reads it.
  defp compiled_own(rule, options, dates) do
    if List.keymember?(options, :dates, 0) do
      {:error, {:invalid_option, :dates}}
    else
      compile(rule, [dates: dates] ++ options)
    end
  end

  # A configured name removes a holiday by its name in any language.
  defp named_in?({holiday, expression}, names) do
    named?(expression, names) or Enum.any?(Map.values(holiday.names), &(&1 in names))
  end

  defp named?(expression, names) do
    metadata = Tempo.metadata(expression)
    Map.get(metadata, :id) in names or Map.get(metadata, :name) in names
  end

  defp same_id?({_holiday, expression}, added) do
    Enum.any?(added, fn {_other, other} -> ids_match?(expression, other) end)
  end

  defp ids_match?(expression, other) do
    Map.get(Tempo.metadata(expression), :id) == Map.get(Tempo.metadata(other), :id)
  end

  defp selected_dates(options) do
    case Keyword.get(options, :dates, :substitute) do
      dates when dates in @dates -> {:ok, dates}
      other -> {:error, {:invalid_dates, other}}
    end
  end

  # A territory's holidays, each with its rule read by `Tempo.DateRule` as
  # `:dates` observes it, kept for the life of the VM: a territory, a
  # subdivision and a reading is one `:persistent_term` entry, written once.
  defp read_holidays(territory, subdivision, dates) do
    key = {__MODULE__, territory, subdivision, dates}

    case :persistent_term.get(key, nil) do
      nil -> read_and_keep(key, territory, subdivision, dates)
      read -> {:ok, read}
    end
  end

  defp read_and_keep(key, territory, subdivision, dates) do
    with {:ok, holidays} <- Data.for_territory(territory, subdivision) do
      read =
        holidays
        |> observed_entries(dates)
        |> read_each(dates)
        |> joined_year_ends()
        |> Enum.map(fn {holiday, expression} -> {holiday, tagged(expression, holiday)} end)

      :persistent_term.put(key, read)
      {:ok, read}
    end
  end

  # A substitute entry gives nothing under `:gazetted`, and under
  # `:substitute` stands in for the holidays of its own type, so a selection
  # by type keeps or drops both together.
  defp observed_entries(holidays, :gazetted) do
    Enum.reject(holidays, & &1.substitute)
  end

  defp observed_entries(holidays, _dates) do
    holidays
  end

  # Each holiday with its rule read; one that reads to no date has no member.
  defp read_each(holidays, dates) do
    for holiday <- holidays,
        {:ok, expression} <- [read(holiday, holidays, dates, [])],
        match?([_ | _], RecurrenceSet.members(expression)) do
      {holiday, expression}
    end
  end

  defp read(%Holiday{} = holiday, holidays, dates, options) do
    dated = [
      active: holiday.active,
      disable: holiday.disable,
      enable: holiday.enable,
      observed_metadata: observed_metadata(holiday)
    ]

    replacing = replaced_by(holiday, holidays, dates)

    Tempo.DateRule.parse(
      holiday.rule,
      [observed: observed(dates)] ++ dated ++ replacing ++ options
    )
  end

  # An observed day of an entry date-holidays does not mark `substitute: true`
  # is the holiday itself, named as it is, so it carries no tag of its own.
  defp observed_metadata(%Holiday{substitute_days: true}) do
    %{substitute: true}
  end

  defp observed_metadata(%Holiday{substitute_days: false}) do
    %{}
  end

  defp observed(:substitute) do
    :moved
  end

  defp observed(:gazetted) do
    :none
  end

  defp observed(:both) do
    :as_written
  end

  # Under `:substitute` the substitute entries of a holiday's type stand in
  # for it, each in its `active` windows; `Tempo.DateRule` takes those of the
  # holiday's own date.
  defp replaced_by(holiday, holidays, :substitute) do
    entries =
      for entry <- holidays, entry.substitute, entry.type == holiday.type, entry != holiday do
        {entry.rule, active: entry.active}
      end

    [replaced_by: entries]
  end

  defp replaced_by(_holiday, _holidays, _dates) do
    []
  end

  # date-holidays cannot run a period past the year end, so it writes one as
  # two dated entries under one name; they are one member here, the period
  # they describe, the 31st of December within it.
  defp joined_year_ends(read) do
    {joined, continuations} =
      Enum.map_reduce(read, [], fn {holiday, _expression} = entry, continuations ->
        case Enum.find_value(read, &continuation(entry, &1)) do
          {january, period} -> {{holiday, period}, [january | continuations]}
          nil -> {entry, continuations}
        end
      end)

    Enum.reject(joined, fn {holiday, _expression} -> holiday in continuations end)
  end

  defp continuation(
         {%Holiday{name: name, type: type} = december, december_expression},
         {%Holiday{name: name, type: type} = january, january_expression}
       )
       when december != january do
    year_end_period(single_span(december_expression), single_span(january_expression), january)
  end

  defp continuation(_december, _january) do
    nil
  end

  defp single_span(expression) do
    case Tempo.to_interval(expression) do
      {:ok, occurrences} -> one_span(IntervalSet.members(occurrences))
      {:error, _reason} -> :none
    end
  end

  defp one_span([span]) do
    {:ok, span}
  end

  defp one_span(_spans) do
    :none
  end

  # A December period that ends with the year or the day before, and a
  # January one from the 1st of the next, are the one period from the first
  # through the last.
  defp year_end_period({:ok, december}, {:ok, january}, january_holiday) do
    if year_end?(Interval.to(december), Interval.from(january)) do
      joined_period(
        Interval.new(from: Interval.from(december), to: Interval.to(january)),
        january_holiday
      )
    end
  end

  defp year_end_period(_december, _january, _january_holiday) do
    nil
  end

  defp year_end?(last, first) do
    dated_year_end?(Tempo.to_date(last), Tempo.to_date(first))
  end

  defp dated_year_end?({:ok, last}, {:ok, %Date{month: 1, day: 1} = first}) do
    Date.diff(first, last) in [1, 2]
  end

  defp dated_year_end?(_last, _first) do
    false
  end

  defp joined_period({:ok, period}, january) do
    {january, period}
  end

  defp joined_period({:error, _reason}, _january) do
    nil
  end

  # A holiday is one member: its expression, tagged with the holiday's id,
  # name and type when it was read. A conditional (a bridge, an `if is
  # holiday` move) reads the rest of the territory as it would unselected:
  # when the type it falls on is left out, it reads those holidays as its own
  # `:falls_on` set, and keeps its tags.
  defp holiday_member(holiday, expression, read, types, dates) do
    type = conditional_type(expression)

    if is_nil(type) or type in types do
      [expression]
    else
      carried_member(holiday, expression, read, type, dates)
    end
  end

  defp carried_member(holiday, expression, read, type, dates) do
    carried =
      for {other, other_expression} <- read,
          other.type == type,
          other != holiday,
          do: other_expression

    holidays = Enum.map(read, &elem(&1, 0))

    case read_falling_on(holiday, holidays, dates, carried) do
      {:ok, carrying} -> [with_tags_of(carrying, expression)]
      {:error, _reason} -> []
    end
  end

  defp with_tags_of(expression, tagged) do
    metadata = Map.merge(Tempo.metadata(expression), Tempo.metadata(tagged))
    Tempo.put_metadata(expression, metadata)
  end

  defp read_falling_on(holiday, holidays, dates, carried) do
    with {:ok, falls_on} <- RecurrenceSet.new(carried) do
      read(holiday, holidays, dates, falls_on: falls_on)
    end
  end

  # The type of the holidays a conditional is decided against.
  defp conditional_type(%Tempo{form: {:when, _member, conditions}}) do
    Enum.find_value(conditions, &condition_type/1)
  end

  defp conditional_type(_expression) do
    nil
  end

  defp condition_type({_condition, options}) do
    case Keyword.get(options, :falls_on) do
      %{type: type} -> type
      _other -> nil
    end
  end

  # A holiday of another calendar than the Gregorian says so, as a set of
  # occurrences is in one calendar: the day of an Islamic holiday beside
  # Gregorian ones is a Gregorian day, and its calendar is what is left to say
  # that its day begins at sunset (`day_start/2`).
  defp tagged(expression, %Holiday{rule: rule, name: name, type: type}) do
    tagged(expression, %{id: rule, name: name, type: type})
  end

  defp tagged(expression, tags) do
    metadata =
      expression
      |> Tempo.metadata()
      |> Map.merge(tags)
      |> Map.merge(calendar_metadata(expression))

    Tempo.put_metadata(expression, metadata)
  end

  defp calendar_metadata(%Tempo{calendar: Calendar.ISO}) do
    %{}
  end

  defp calendar_metadata(%Tempo{calendar: calendar}) do
    %{calendar: calendar}
  end

  defp set_metadata(territory, nil, dates) do
    %{territory: territory, dates: dates}
  end

  defp set_metadata(territory, subdivision, dates) do
    %{territory: territory, subdivision: subdivision, dates: dates}
  end

  @doc """
  Reads a holiday rule into the holiday it describes.

  The rule is written in the date-holidays grammar the dataset's holidays are
  written in, which Tempo reads with `Tempo.DateRule`: `"12-25"`, `"4th
  thursday in November"`, `"01-26 and if saturday, sunday then next monday"`,
  `"15 Nisan"`. The holiday is tagged as a member of `holidays/1` is, so it
  sits beside a territory's holidays as one of them.

  A rule that depends on other holidays, a bridge day (`"08-14 if 08-15 is
  holiday"`) or a holiday moved off another, is a conditional member: decided
  against the other members of a set it is in, and against none when it is
  converted alone, so alone it falls on no day.

  ### Arguments

  * `rule` is a holiday rule in the date-holidays grammar. See
    [the grammar](https://hexdocs.pm/ex_tempo/date-rule-grammar.html).

  * `options` is a keyword list of options.

  ### Options

  * `:name` — the holiday's name. The default is the rule.

  * `:type` — its `t:holiday_type/0`. The default is `:public`.

  * `:id` — its id, unique within a set of holidays. The default is the rule,
    as a dataset holiday's id is its rule.

  * `:metadata` — a map of metadata of your own, kept beside the id, name and
    type. The default is `%{}`.

  * `:dates` — the dates a holiday observed on another day is given on,
    `:substitute`, `:gazetted` or `:both`, as for `holidays/1`. The default
    is `:substitute`.

  ### Returns

  * `{:ok, holiday}` — the holiday, a `t:Tempo.t/0`: a yearly recurrence, a
    recurrence set of its date and its observed days, or a conditional
    member, tagged with `:id`, `:name`, `:type` and your own metadata, and
    with `:calendar` for a rule of another calendar than the Gregorian.

  * `{:error, exception}` — a `Tempo.ParseError` for a rule that cannot be
    read, naming where reading stopped, or another exception for a date the
    rule names that its calendar does not have (`Tempo.DateRule.parse/2`), or

  * `{:error, reason}` — `{:invalid_option, option}`, `{:invalid_id, value}`,
    `{:invalid_name, value}`, `{:invalid_holiday_type, value}`,
    `{:invalid_metadata, value}` or `{:invalid_dates, value}`.

  ### Examples

      iex> import Tempo.Sigils
      iex> {:ok, thanksgiving} = Tempo.Holidays.compile("4th thursday in November", name: "Thanksgiving Day")
      iex> Tempo.metadata(thanksgiving)
      %{id: "4th thursday in November", name: "Thanksgiving Day", type: :public}
      iex> {:ok, this_year} = Tempo.to_interval(thanksgiving, within: ~o"2026")
      iex> Tempo.IntervalSet.map(this_year, &Tempo.day/1)
      [26]

      iex> {:error, %Tempo.ParseError{}} = Tempo.Holidays.compile("12-25 on a full moon")

  """
  @spec compile(String.t(), keyword()) ::
          {:ok, Tempo.t()} | {:error, {atom(), term()} | Exception.t()}
  def compile(rule, options \\ []) do
    with :ok <- known_options(options, @rule_options),
         {:ok, dates} <- selected_dates(options),
         {:ok, expression} <- Tempo.DateRule.parse(rule, observed: observed(dates)),
         {:ok, tags} <- rule_tags(rule, options),
         {:ok, metadata} <- caller_metadata(options) do
      {:ok, tagged(expression, Map.merge(metadata, tags))}
    end
  end

  # The id, name and type a holiday of your own is tagged with.
  defp rule_tags(rule, options) do
    with {:ok, id} <- rule_id(Keyword.get(options, :id, rule)),
         {:ok, name} <- rule_name(Keyword.get(options, :name, rule)),
         {:ok, type} <- holiday_type(Keyword.get(options, :type, :public)) do
      {:ok, %{id: id, name: name, type: type}}
    end
  end

  defp rule_id(id) when is_binary(id) do
    {:ok, id}
  end

  defp rule_id(id) do
    {:error, {:invalid_id, id}}
  end

  defp rule_name(name) when is_binary(name) do
    {:ok, name}
  end

  defp rule_name(name) do
    {:error, {:invalid_name, name}}
  end

  defp holiday_type(type) when type in @holiday_types do
    {:ok, type}
  end

  defp holiday_type(type) do
    {:error, {:invalid_holiday_type, type}}
  end

  defp caller_metadata(options) do
    case Keyword.get(options, :metadata, %{}) do
      metadata when is_map(metadata) -> {:ok, metadata}
      other -> {:error, {:invalid_metadata, other}}
    end
  end

  @doc """
  Adds a holiday of your own to a set of holidays.

  The holiday is read from its rule as `compile/2` reads it, with the
  `:dates` the set was read with, and takes the place of a holiday of the
  same id. It is added whatever its type: a selection by type in `holidays/1`
  selects the territory's holidays, not yours.

  A holiday that depends on others, a bridge day or a holiday moved off
  another, is decided against the holidays in the set when the set converts:
  an added holiday that depends on the set's, and a holiday of the set that
  depends on yours. The exception is a holiday whose dependency `holidays/1`
  left out by type, which carries the holidays it depends on as they were
  read and does not see yours.

  ### Arguments

  * `holidays` is a set of holidays as `holidays/1` returns it.

  * `rule` is a holiday rule in the date-holidays grammar. See
    [the grammar](https://hexdocs.pm/ex_tempo/date-rule-grammar.html).

  * `options` is a keyword list of options.

  ### Options

  * `:name`, `:type`, `:id` and `:metadata` are as for `compile/2`. The
    holiday's dates are the set's, so `:dates` is not an option.

  ### Returns

  * `{:ok, holidays}` — the set with the holiday added, or

  * `{:error, exception}` — an exception `compile/2` returns for a rule it
    cannot read, or

  * `{:error, reason}` — `{:invalid_holidays, holidays}` for a value that is
    not a set of holidays, `{:invalid_rule, rule}` for a rule that is not a
    string, `{:invalid_option, option}`, or a reason `compile/2` returns for
    an option.

  ### Example

      iex> import Tempo.Sigils
      iex> {:ok, holidays} = Tempo.Holidays.holidays(territory: :AU, include: :public)
      iex> {:ok, holidays} = Tempo.Holidays.add(holidays, "1st friday in December", name: "Company Day")
      iex> {:ok, december} = Tempo.to_interval(holidays, within: ~o"2026-12")
      iex> Tempo.IntervalSet.map(december, &Tempo.metadata(&1).name)
      ["Company Day", "Christmas Day", "Boxing Day"]

  """
  @spec add(Tempo.t(), String.t(), keyword()) ::
          {:ok, Tempo.t()} | {:error, {atom(), term()} | Exception.t()}
  def add(holidays, rule, options \\ [])

  def add(%Tempo{form: {:all, _members}, metadata: %{dates: dates}} = holidays, rule, options)
      when is_binary(rule) and is_list(options) do
    with {:ok, holiday} <- compiled_own(rule, options, dates) do
      members = Enum.reject(RecurrenceSet.members(holidays), &ids_match?(&1, holiday))
      RecurrenceSet.new(members ++ [holiday], metadata: Tempo.metadata(holidays))
    end
  end

  def add(%Tempo{form: {:all, _members}, metadata: %{dates: _dates}}, rule, options)
      when is_list(options) do
    {:error, {:invalid_rule, rule}}
  end

  def add(%Tempo{form: {:all, _members}, metadata: %{dates: _dates}}, _rule, options) do
    {:error, {:invalid_option, options}}
  end

  def add(holidays, _rule, _options) do
    {:error, {:invalid_holidays, holidays}}
  end

  @doc """
  Removes holidays from a set of holidays by id or name.

  Names repeat where ids do not, so a name removes every holiday of that
  name. A holiday that depends on one removed, a bridge day or a holiday
  moved off another, no longer counts it, unless `holidays/1` left out the
  type it depends on and it carries those holidays as they were read.

  ### Arguments

  * `holidays` is a set of holidays as `holidays/1` returns it.

  * `names` is a holiday's id or name, or a list of them. A holiday's id is
    its rule, unless `add/3` gave it another.

  ### Returns

  * `{:ok, holidays}` — the set without the holidays named. A name no
    holiday has removes nothing, or

  * `{:error, reason}` — `{:invalid_holidays, holidays}` for a value that is
    not a set of holidays, or `{:invalid_name, name}` for an id or name that
    is not a string.

  ### Example

      iex> import Tempo.Sigils
      iex> {:ok, holidays} = Tempo.Holidays.holidays(territory: :AU, include: :public)
      iex> {:ok, holidays} = Tempo.Holidays.remove(holidays, "Boxing Day")
      iex> {:ok, december} = Tempo.to_interval(holidays, within: ~o"2026-12")
      iex> Tempo.IntervalSet.map(december, &Tempo.metadata(&1).name)
      ["Christmas Day"]

  """
  @spec remove(Tempo.t(), String.t() | [String.t()]) ::
          {:ok, Tempo.t()} | {:error, {atom(), term()} | Exception.t()}
  def remove(%Tempo{form: {:all, _members}, metadata: %{dates: _dates}} = holidays, names) do
    with {:ok, names} <- removed_names(items(names), []) do
      members = Enum.reject(RecurrenceSet.members(holidays), &named?(&1, names))
      RecurrenceSet.new(members, metadata: Tempo.metadata(holidays))
    end
  end

  def remove(holidays, _names) do
    {:error, {:invalid_holidays, holidays}}
  end

  @doc """
  Places holiday occurrences on the evening their day begins.

  A day in Tempo is just a day: an Islamic or Hebrew holiday converts to a day
  in its own calendar. That calendar's day begins at sunset, so on the
  Gregorian timeline the holiday begins the evening before. `day_start/1`
  places each occurrence of a holiday of such a calendar from the sunset its
  first day begins at to the sunset its last day ends at, through
  `Tempo.day_start/1`: the day start is the calendar's own, its boundary and
  its place (Jerusalem for a Hebrew holiday, Mecca for an Umm al-Qura one),
  so nothing but the occurrences is given. A set of occurrences is in one
  calendar, so a holiday is told by the `:calendar` its metadata carries, the
  calendar its rule is in, and an occurrence that carries none by the calendar
  its own day is in.

  A set is of one frame, so every other occurrence becomes the civil day it
  is in the zone of the sunset holidays' place. Where no holiday's day begins
  at sunset, as for a set of Gregorian holidays alone, every occurrence is
  left as it is.

  ### Arguments

  * `occurrences` is a set (a `t:Tempo.t/0`) of holiday occurrences, as
    `Tempo.to_interval/2` converts the set `holidays/1` returns.

  ### Returns

  * `{:ok, interval_set}` — the occurrences, each placed one a datetime
    interval and each other one a day in the place's zone, keeping their
    metadata. A lazy set stays lazy, its first #{@lookahead} occurrences read
    for its sunset holidays' place.

  * `{:error, {:invalid_occurrences, occurrences}}` for a value that is not a
    set of occurrences, or the error `Tempo.day_start/1` returns for an
    occurrence it cannot place.

  ### Example

      iex> import Tempo.Sigils
      iex> {:ok, holidays} = Tempo.Holidays.holidays(territory: :SA, include: :public)
      iex> {:ok, this_year} = Tempo.to_interval(holidays, within: ~o"2026")
      iex> {:ok, evenings} = Tempo.Holidays.day_start(this_year)
      iex> eid = Enum.find(Tempo.IntervalSet.members(evenings), &(Tempo.metadata(&1).name =~ "Eid al-Fitr"))
      iex> {:ok, begins} = Tempo.to_elixir(Tempo.Interval.from(eid))
      iex> begins = DateTime.convert!(begins, Calendar.ISO)
      iex> {DateTime.to_date(begins), DateTime.to_time(begins), begins.time_zone}
      {~D[2026-03-18], ~T[18:31:01], "Asia/Riyadh"}

  """
  @spec day_start(Tempo.t()) :: {:ok, Tempo.t()} | {:error, term()}
  def day_start(%Tempo{} = occurrences) do
    metadata = Tempo.metadata(occurrences)

    if Tempo.bounded?(occurrences) do
      place_members(IntervalSet.members(occurrences), metadata)
    else
      place_stream(occurrences, metadata)
    end
  end

  def day_start(occurrences), do: {:error, {:invalid_occurrences, occurrences}}

  defp place_members(members, metadata) do
    zone = sunset_zone(members)

    if is_nil(zone) do
      IntervalSet.new(members, metadata: metadata)
    else
      with {:ok, placed} <- each_placed(members, zone) do
        IntervalSet.new(placed, metadata: metadata)
      end
    end
  end

  defp each_placed(members, zone) do
    members
    |> Enum.reduce_while({:ok, []}, fn member, {:ok, done} ->
      case placed(member, zone) do
        {:ok, placed} -> {:cont, {:ok, [placed | done]}}
        {:error, _} = error -> {:halt, error}
      end
    end)
    |> reversed()
  end

  defp reversed({:ok, placed}), do: {:ok, Enum.reverse(placed)}
  defp reversed(error), do: error

  # A set read as it is walked is placed as it is walked: the place of its
  # sunset holidays is read from its first occurrences, and an occurrence that
  # cannot be placed raises its error then, as a walk does.
  defp place_stream(occurrences, metadata) do
    zone =
      occurrences
      |> IntervalSet.walk()
      |> Enum.take(@lookahead)
      |> sunset_zone()

    if is_nil(zone) do
      {:ok, occurrences}
    else
      placed =
        occurrences
        |> IntervalSet.walk()
        |> Stream.map(&placed!(&1, zone))

      {:ok, IntervalSet.from_stream(placed, metadata: metadata)}
    end
  end

  defp placed!(occurrence, zone) do
    case placed(occurrence, zone) do
      {:ok, placed} -> placed
      {:error, exception} -> raise exception
    end
  end

  # An occurrence of a holiday whose day begins at sunset is placed in its
  # holiday's own calendar; any other is the civil day it is in the zone.
  defp placed(occurrence, zone) do
    calendar = holiday_calendar(occurrence)

    if sunset_calendar?(calendar) do
      with {:ok, own} <- Tempo.to_calendar(occurrence, calendar),
           {:ok, placed} <- Tempo.day_start(own) do
        {:ok, Tempo.put_metadata(placed, Tempo.metadata(occurrence))}
      end
    else
      as_day_in(occurrence, zone)
    end
  end

  defp as_day_in(occurrence, zone) do
    if Tempo.zoned?(occurrence) do
      {:ok, occurrence}
    else
      Tempo.in_zone(occurrence, zone)
    end
  end

  # The zone of the place the first sunset holiday among occurrences begins
  # its days at: the zone civil days beside them are days in (decision 41).
  defp sunset_zone(occurrences) do
    Enum.find_value(occurrences, fn occurrence ->
      calendar = holiday_calendar(occurrence)

      if sunset_calendar?(calendar) do
        calendar.time_zone()
      end
    end)
  end

  # The calendar that says how an occurrence's day begins: the one its
  # holiday's rule is in, which the occurrence carries as `:calendar`, or else
  # the calendar the day itself is in. A set of occurrences is in one calendar,
  # so the day of an Islamic holiday beside Gregorian ones is a Gregorian day.
  defp holiday_calendar(%Tempo{calendar: calendar} = interval) do
    Map.get(Tempo.metadata(interval), :calendar, calendar)
  end

  # A calendar whose day begins at sunset is one that bounds its days
  # (Calendrical's `day_bounds/1`, decision 91 of Tempo): the calendar says.
  defp sunset_calendar?(calendar) when is_atom(calendar) do
    Code.ensure_loaded?(calendar) and function_exported?(calendar, :day_bounds, 1) and
      function_exported?(calendar, :time_zone, 0)
  end

  defp sunset_calendar?(_calendar), do: false
end
