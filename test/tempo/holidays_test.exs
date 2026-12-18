defmodule Tempo.HolidaysTest do
  use ExUnit.Case, async: true

  import Tempo.Sigils

  alias Tempo.Holidays
  alias Tempo.Holidays.{Data, Holiday}
  alias Tempo.IntervalSet
  alias Tempo.RecurrenceSet

  # All the dates a named holiday occupies in a materialised set. A substituted
  # holiday keeps its actual date *and* adds the observed one, so a name maps to
  # one or more dates.
  defp dates_of(occurrences, name) do
    for interval <- IntervalSet.members(occurrences),
        Tempo.metadata(interval)[:name] == name,
        do: Tempo.Interval.from(interval)
  end

  defp occurrence_names(occurrences),
    do: occurrences |> IntervalSet.members() |> Enum.map(&Tempo.metadata(&1)[:name])

  defp member_names(holidays),
    do: holidays |> RecurrenceSet.members() |> Enum.map(&Tempo.metadata(&1)[:name])

  # A territory's holidays in a window, as a reader asks for them: the holiday
  # set `Tempo.Holidays.holidays/1` returns, converted over the window.
  defp holidays_in(target, window, options \\ [])

  defp holidays_in(%Tempo{} = holidays, window, _options),
    do: Tempo.to_interval(holidays, within: window)

  defp holidays_in(territory, window, options) do
    with {:ok, holidays} <- Holidays.holidays([territory: territory] ++ options) do
      Tempo.to_interval(holidays, within: window)
    end
  end

  # The single interval a one-holiday set converts to that year, placed by
  # its calendar's day start.
  defp single_interval(holidays, year) do
    {:ok, occurrences} = holidays_in(holidays, year)
    {:ok, placed} = Holidays.day_start(occurrences)
    [interval] = IntervalSet.members(placed)
    interval
  end

  defp utc_iso(instant) do
    instant
    |> DateTime.convert!(Calendar.ISO)
    |> DateTime.shift_zone!("Etc/UTC")
  end

  # A recurrence set of hand-written holidays, each member tagged as
  # `Tempo.Holidays.holidays/1` tags one.
  defp holiday_set(holidays) do
    holidays
    |> Enum.map(fn {rule_string, name, type} ->
      recurrence = read!(rule_string)
      metadata = %{id: rule_string, name: name, type: type}
      Tempo.put_metadata(recurrence, Map.merge(Tempo.metadata(recurrence), metadata))
    end)
    |> RecurrenceSet.new!()
  end

  # A rule read as `Tempo.Holidays.holidays/1` reads one, with the options of
  # `Tempo.DateRule.parse/2`.
  defp read!(rule_string, options \\ []) do
    Tempo.DateRule.parse!(rule_string, options)
  end

  # A rule's occurrences that start in a Gregorian year, in its own calendar.
  defp materialise(expression, year) do
    {:ok, starting_in(expression, year)}
  end

  # A recurrence set of public holidays on the given days, beside a member
  # that is decided by them.
  defp public_days_with(days, member) do
    public = for day <- days, do: Tempo.put_metadata(day, %{type: :public})
    RecurrenceSet.new!(public ++ [member])
  end

  # The days of the month a set's occurrences in 2026 fall on.
  defp days_in_2026(set) do
    {:ok, occurrences} = Tempo.to_interval(set, within: ~o"2026")
    IntervalSet.map(occurrences, &Tempo.day/1)
  end

  defp holiday_set(rule_string, name), do: holiday_set([{rule_string, name, :public}])

  # A territory's holidays with their prepared rules, to compare a member with
  # the concrete computation of its rule.
  defp territory_holidays(territory, subdivision \\ nil) do
    {:ok, holidays} = Data.for_territory(territory, subdivision)
    holidays
  end

  # The member of a holiday set that is the holiday: its id is the rule.
  defp member_of(holidays, %Holiday{rule: rule}),
    do: Enum.find(RecurrenceSet.members(holidays), &(Tempo.metadata(&1)[:id] == rule))

  # The Gregorian ISO dates a rule materialises to that year — useful for a
  # calendar (Vietnamese) whose in-calendar value carries a shared CLDR tag.
  defp gregorian_dates(rule_string, year) do
    rule_string
    |> read!()
    |> starting_in(year)
    |> greg_dates()
  end

  # The sorted Gregorian ISO dates a list of intervals falls on.
  defp greg_dates(intervals) do
    intervals
    |> Enum.map(fn interval ->
      {:ok, date} = Tempo.to_date(Tempo.Interval.from(interval))
      {:ok, iso} = Date.convert(date, Calendar.ISO)
      Date.to_iso8601(iso)
    end)
    |> Enum.sort()
  end

  # The occurrences of a recurrence that start in `year`: the window keeps
  # every occurrence that overlaps it, and a holiday belongs to the year it
  # starts in, as date-holidays counts it.
  defp starting_in(recurrence, year) do
    {:ok, set} = Tempo.to_interval(recurrence, within: year)
    target = Tempo.year(year)

    Enum.filter(IntervalSet.members(set), fn interval ->
      {:ok, date} = Tempo.to_date(Tempo.Interval.from(interval))
      {:ok, iso} = Date.convert(date, Calendar.ISO)
      iso.year == target
    end)
  end

  # The Gregorian dates a recurrence's occurrences start on in `year`.
  defp recurrence_dates(recurrence, year), do: greg_dates(starting_in(recurrence, year))

  # The sorted `from..to` Gregorian spans of a list of intervals — so a
  # multi-day holiday is compared by its whole extent, not just its start.
  defp material_spans(intervals) do
    intervals
    |> Enum.map(fn interval ->
      "#{greg(Tempo.Interval.from(interval))}..#{greg(Tempo.Interval.to(interval))}"
    end)
    |> Enum.sort()
  end

  defp greg(%Tempo{} = tempo) do
    {:ok, date} = Tempo.to_date(tempo)
    {:ok, iso} = Date.convert(date, Calendar.ISO)
    Date.to_iso8601(iso)
  end

  defp greg(other), do: inspect(other)

  # The Gregorian date an occurrence starts on.
  defp greg_date(interval) do
    {:ok, date} =
      interval
      |> Tempo.Interval.from()
      |> Tempo.to_date()

    Date.convert!(date, Calendar.ISO)
  end

  doctest Tempo.Holidays
  doctest Tempo.Holidays.Data
  doctest Tempo.Holidays.Names

  describe "holidays/1" do
    test "returns the AU holidays as a recurrence set, one member per holiday" do
      assert {:ok, %Tempo{} = holidays} = Holidays.holidays(territory: :AU)

      assert "New Year’s Day" in member_names(holidays)
      assert "Christmas Day" in member_names(holidays)
      assert length(RecurrenceSet.members(holidays)) == length(territory_holidays(:AU))

      assert Enum.all?(
               RecurrenceSet.members(holidays),
               &match?(%{id: id, name: _, type: _} when is_binary(id), Tempo.metadata(&1))
             )

      assert Tempo.metadata(holidays) == %{territory: "AU", dates: :substitute}
    end

    test "an unknown territory is an error, not a crash" do
      assert {:error, {:unknown_territory, "ZZ"}} = Holidays.holidays(territory: :ZZ)
    end

    test "a territory code string is accepted, case-insensitively" do
      assert {:ok, holidays} = Holidays.holidays(territory: "au")
      assert "New Year’s Day" in member_names(holidays)
    end

    test ":territory wins over :locale, which names the language alone" do
      {:ok, us} = Holidays.holidays(territory: :US, locale: "de-AT")

      assert Tempo.metadata(us) == %{territory: "US", dates: :substitute}
    end

    test "with neither :territory nor :locale, the territory is the current locale's" do
      Localize.put_locale("en-AU")
      assert Holidays.holidays() == Holidays.holidays(territory: :AU)

      Localize.put_locale("de-AT")
      {:ok, austria} = Holidays.holidays()

      assert Tempo.metadata(austria) == %{territory: "AT", dates: :substitute}
      assert "Neujahr" in member_names(austria)
    end

    test "options that are not a keyword list are an error, not a crash" do
      assert {:error, {:invalid_option, 123}} = Holidays.holidays(123)
      assert {:error, {:invalid_option, :AU}} = Holidays.holidays(:AU)
      assert {:error, {:invalid_option, :territory}} = Holidays.holidays([:territory])
      assert {:error, {:unknown_territory, "123"}} = Holidays.holidays(territory: 123)
    end
  end

  describe "selecting holiday types (:include / :exclude)" do
    defp member_types(holidays),
      do:
        holidays |> RecurrenceSet.members() |> Enum.map(&Tempo.metadata(&1)[:type]) |> Enum.uniq()

    test "every type is kept by default" do
      {:ok, holidays} = Holidays.holidays(territory: :GB)
      assert length(RecurrenceSet.members(holidays)) == length(territory_holidays(:GB))
    end

    test "include keeps the types it names, a type or a list" do
      {:ok, bank} = Holidays.holidays(territory: :AT, include: :bank)
      assert member_types(bank) == [:bank]

      {:ok, public_and_bank} = Holidays.holidays(territory: :DE, include: [:public, :bank])
      assert Enum.sort(member_types(public_and_bank)) -- [:bank, :public] == []
    end

    test "exclude wins over include" do
      {:ok, holidays} =
        Holidays.holidays(territory: :US, include: [:public, :observance], exclude: :observance)

      assert member_types(holidays) == [:public]
    end

    test "an empty include selects nothing" do
      {:ok, holidays} = Holidays.holidays(territory: :AU, include: [])
      assert RecurrenceSet.members(holidays) == []
    end

    test "a selection's occurrences are of the kept types alone" do
      {:ok, occurrences} = holidays_in(:US, ~o"2026", exclude: :observance)
      types = occurrences |> IntervalSet.members() |> Enum.map(&Tempo.metadata(&1)[:type])

      refute :observance in types
      assert ~o"2026Y7M3D" in dates_of(occurrences, "Independence Day")
    end

    test "a selection never changes a date: Näfelser Fahrt still moves off Maundy Thursday" do
      name = "Näfelser Fahrt"
      {:ok, public} = holidays_in(:CH, ~o"2026", subdivision: "GL", include: :public)

      assert dates_of(public, name) == [~o"2026Y4M9D"]
      assert dates_of(public, "Maundy Thursday") == []
    end

    test "an unknown type is an error, not a crash" do
      # Holidays are added and removed by `add/3` and `remove/2`; `:include`
      # and `:exclude` name types alone.
      for selection <- [
            [include: :holiday],
            [exclude: [:public, :festive]],
            [include: nil],
            [include: "public"],
            [include: [:public, {"12-24", name: "Christmas Eve"}]],
            [exclude: ["Election Day"]]
          ] do
        assert {:error, {:invalid_holiday_type, _}} =
                 Holidays.holidays([territory: :AU] ++ selection)

        assert {:error, {:invalid_holiday_type, _}} =
                 holidays_in(:AU, ~o"2026", selection)
      end
    end
  end

  describe "holidays/1 members" do
    # A multi-day holiday keeps its span (a window of its days from the day its
    # recurrence selects) alongside its name.
    for {territory, name, rule, span} <- [
          {:CX, "Chinese New Year", "chinese 01-0-01 P2D", "2026-02-17..2026-02-18"},
          {:SA, "End of Ramadan (Eid al-Fitr)", "30 Ramadan P4D", "2026-03-19..2026-03-22"},
          {:KR, "Korean New Year", "1 day before korean 01-0-01 P3D", "2026-02-16..2026-02-18"}
        ] do
      test "#{territory} #{name} keeps its multi-day span and its name" do
        {:ok, holidays} = Holidays.holidays(territory: unquote(territory))
        holiday = Enum.find(territory_holidays(unquote(territory)), &(&1.rule == unquote(rule)))

        member = member_of(holidays, holiday)
        occurrences = starting_in(RecurrenceSet.new!([member]), ~o"2026")

        assert material_spans(occurrences) == [unquote(span)]
        assert Enum.all?(occurrences, &(Tempo.metadata(&1)[:name] == unquote(name)))
      end
    end

    test "a holiday with observed days is one nested member, the observed ones marked" do
      {:ok, holidays} = Holidays.holidays(territory: :AU)

      christmas =
        Enum.find(
          RecurrenceSet.members(holidays),
          &(Tempo.metadata(&1)[:name] == "Christmas Day")
        )

      assert Enum.any?(RecurrenceSet.members(christmas), &Tempo.metadata(&1)[:substitute])
    end

    test "a bridge day is a conditional member kept by the public holidays either side" do
      {:ok, holidays} = Holidays.holidays(territory: :JP)
      id = "09-22 if 09-21 and 09-23 is public holiday"
      bridge = Enum.find(territory_holidays(:JP), &(&1.rule == id))

      assert %Tempo{form: {:when, base, [keep: _condition]}} = member_of(holidays, bridge)
      assert Tempo.to_iso8601!(base) == "R/../P1Y/FL9M22DN"
    end

    test "every conditional rule in the data is a conditional member" do
      for {territory, subdivision, id} <- [
            {:JP, nil, "09-22 if 09-21 and 09-23 is public holiday"},
            {:CH, "GL", "Thursday after 04-02 if is observance holiday then next Thursday"},
            {:NF, nil,
             "Monday after 2nd saturday in June since 2022-09-09 if is public holiday then next monday"},
            {:NZ, "OTA",
             "03-23 if Tuesday,Wednesday,Thursday then previous Monday if Friday,Saturday,Sunday then next Monday if is public holiday then next Monday"}
          ] do
        {:ok, holidays} = Holidays.holidays(territory: territory, subdivision: subdivision)

        holiday = Enum.find(territory_holidays(territory, subdivision), &(&1.rule == id))

        assert match?(%Tempo{form: {:when, _base, _conditions}}, member_of(holidays, holiday)),
               "#{territory} #{subdivision}: #{id}"
      end
    end
  end

  describe "compile/2" do
    test "a rule is a holiday tagged as a dataset member is" do
      {:ok, thanksgiving} = Holidays.compile("4th thursday in November", name: "Thanksgiving Day")

      assert Tempo.metadata(thanksgiving) ==
               %{id: "4th thursday in November", name: "Thanksgiving Day", type: :public}

      assert days_in_2026(thanksgiving) == [26]
    end

    test "a holiday's id, type and metadata of your own" do
      {:ok, company_day} =
        Holidays.compile("1st friday in December",
          id: "company-day",
          name: "Company Day",
          type: :optional,
          metadata: %{office: "Sydney"}
        )

      assert Tempo.metadata(company_day) ==
               %{id: "company-day", name: "Company Day", type: :optional, office: "Sydney"}
    end

    test "the id, name and type are the holiday's own over metadata of the same keys" do
      {:ok, christmas} =
        Holidays.compile("12-25", name: "Christmas Day", metadata: %{name: "Xmas"})

      assert Tempo.metadata(christmas).name == "Christmas Day"
    end

    test "a holiday observed on a substitute day is given on the days :dates says" do
      # Australia Day 2025 falls on a Sunday, observed on Monday the 27th.
      rule = "01-26 and if saturday,sunday then next monday"

      dates =
        for reading <- [:substitute, :gazetted, :both] do
          {:ok, australia_day} = Holidays.compile(rule, dates: reading)
          recurrence_dates(australia_day, ~o"2025")
        end

      assert dates == [["2025-01-27"], ["2025-01-26"], ["2025-01-26", "2025-01-27"]]
    end

    test "a rule of another calendar carries its calendar" do
      {:ok, passover} = Holidays.compile("15 Nisan", name: "Passover")
      assert Tempo.metadata(passover).calendar == Calendrical.Hebrew
      assert recurrence_dates(passover, ~o"2026") == ["2026-04-02"]
    end

    test "a bridge day is decided against the holidays of a set it is in" do
      {:ok, bridge} = Holidays.compile("08-14 if 08-15 is holiday", name: "Bridge Day")
      {:ok, assumption} = Holidays.compile("08-15", name: "Assumption Day")

      assert days_in_2026(bridge) == []
      assert days_in_2026(RecurrenceSet.new!([assumption, bridge])) == [14, 15]
    end

    test "invalid input is an error" do
      assert {:error, %Tempo.ParseError{}} = Holidays.compile("12-25 on a full moon")
      assert {:error, %Tempo.ParseError{}} = Holidays.compile("")
      assert {:error, %Tempo.ParseError{}} = Holidays.compile(nil)
      assert Holidays.compile("12-25", region: :AU) == {:error, {:invalid_option, :region}}
      assert Holidays.compile("12-25", :public) == {:error, {:invalid_option, :public}}
      assert Holidays.compile("12-25", type: :day) == {:error, {:invalid_holiday_type, :day}}
      assert Holidays.compile("12-25", name: :christmas) == {:error, {:invalid_name, :christmas}}
      assert Holidays.compile("12-25", id: 1) == {:error, {:invalid_id, 1}}
      assert Holidays.compile("12-25", dates: :observed) == {:error, {:invalid_dates, :observed}}

      assert Holidays.compile("12-25", metadata: [office: "Sydney"]) ==
               {:error, {:invalid_metadata, [office: "Sydney"]}}
    end
  end

  describe "add/3" do
    test "adds a holiday read from a rule" do
      {:ok, all} = holidays_in(:AU, ~o"2026")
      {:ok, holidays} = Holidays.holidays(territory: :AU)
      {:ok, holidays} = Holidays.add(holidays, "1st friday in December", name: "Company Day")
      {:ok, australia} = holidays_in(holidays, ~o"2026")

      assert dates_of(australia, "Company Day") == [~o"2026Y12M4D"]
      assert IntervalSet.count(australia) == IntervalSet.count(all) + 1
      assert Tempo.metadata(holidays) == %{territory: "AU", dates: :substitute}
    end

    test "an added holiday is kept whatever the types the set was selected by" do
      {:ok, public} = Holidays.holidays(territory: :AU, include: :public)

      {:ok, holidays} =
        Holidays.add(public, "1st friday in December", name: "Company Day", type: :optional)

      {:ok, australia} = holidays_in(holidays, ~o"2026")
      assert dates_of(australia, "Company Day") == [~o"2026Y12M4D"]
    end

    test "a holiday is read with the :dates the set was read with" do
      # 10 October 2026 is a Saturday.
      ten_ten = "10-10 and if saturday,sunday then next monday"

      dates =
        for reading <- [:substitute, :gazetted] do
          {:ok, holidays} = Holidays.holidays(territory: :AU, dates: reading)
          {:ok, holidays} = Holidays.add(holidays, ten_ten, name: "Ten Ten Day")
          {:ok, australia} = holidays_in(holidays, ~o"2026")
          dates_of(australia, "Ten Ten Day")
        end

      assert dates == [[~o"2026Y10M12D"], [~o"2026Y10M10D"]]
    end

    test "an added holiday with a holiday's id replaces it" do
      id = "01-01 and if saturday,sunday then next monday"
      {:ok, holidays} = Holidays.holidays(territory: :AU)
      {:ok, holidays} = Holidays.add(holidays, "01-02", id: id, name: "New Year’s Day")
      {:ok, australia} = holidays_in(holidays, ~o"2026")

      assert dates_of(australia, "New Year’s Day") == [~o"2026Y1M2D"]
    end

    test "an added bridge day is decided against the holidays in the set" do
      bridge = "12-24 if 12-25 is holiday"

      {:ok, all} = Holidays.holidays(territory: :AU)
      {:ok, all} = Holidays.add(all, bridge, name: "Christmas Bridge")
      {:ok, optional} = Holidays.holidays(territory: :AU, include: :optional)
      {:ok, optional} = Holidays.add(optional, bridge, name: "Christmas Bridge")

      {:ok, with_christmas} = holidays_in(all, ~o"2026")
      {:ok, without_christmas} = holidays_in(optional, ~o"2026")

      assert dates_of(with_christmas, "Christmas Bridge") == [~o"2026Y12M24D"]
      assert dates_of(without_christmas, "Christmas Bridge") == []
    end

    test "a holiday of the set that moves off another moves off an added one" do
      # Norfolk Island's King's Birthday moves to the next Monday when it falls
      # on a public holiday.
      {:ok, holidays} = Holidays.holidays(territory: :NF)
      {:ok, before} = holidays_in(holidays, ~o"2026")
      {:ok, holidays} = Holidays.add(holidays, "06-15", name: "Office Day")
      {:ok, norfolk} = holidays_in(holidays, ~o"2026")

      assert dates_of(before, "King’s Birthday") == [~o"2026Y6M15D"]
      assert dates_of(norfolk, "King’s Birthday") == [~o"2026Y6M22D"]
    end

    test "invalid input is an error, not a crash" do
      {:ok, holidays} = Holidays.holidays(territory: :AU)

      assert Holidays.add(holidays, 42) == {:error, {:invalid_rule, 42}}
      assert Holidays.add(holidays, nil) == {:error, {:invalid_rule, nil}}
      assert Holidays.add(holidays, "12-24", :public) == {:error, {:invalid_option, :public}}
      assert Holidays.add(holidays, "12-24", dates: :both) == {:error, {:invalid_option, :dates}}

      assert Holidays.add(holidays, "12-24", type: :day) ==
               {:error, {:invalid_holiday_type, :day}}

      assert {:error, %Tempo.ParseError{}} = Holidays.add(holidays, "12-24 on a full moon")
      assert Holidays.add(~o"2026", "12-24") == {:error, {:invalid_holidays, ~o"2026"}}
      assert Holidays.add(nil, "12-24") == {:error, {:invalid_holidays, nil}}
    end
  end

  describe "remove/2" do
    test "removes the holidays of a name" do
      {:ok, holidays} = Holidays.holidays(territory: :BR, include: [:public, :bank])
      {:ok, all} = holidays_in(holidays, ~o"2026")
      {:ok, anbima} = Holidays.remove(holidays, "Election Day")
      {:ok, anbima} = holidays_in(anbima, ~o"2026")

      assert length(dates_of(all, "Election Day")) == 2
      assert dates_of(anbima, "Election Day") == []
      assert IntervalSet.count(anbima) == IntervalSet.count(all) - 2
    end

    test "removes a holiday by its id, and a list of ids or names" do
      {:ok, holidays} = Holidays.holidays(territory: :AU)
      {:ok, no_anzac} = Holidays.remove(holidays, "04-25")
      {:ok, neither} = Holidays.remove(holidays, ["04-25", "Boxing Day"])

      {:ok, no_anzac} = holidays_in(no_anzac, ~o"2026")
      {:ok, neither} = holidays_in(neither, ~o"2026")

      assert dates_of(no_anzac, "Anzac Day") == []
      assert dates_of(neither, "Anzac Day") == []
      assert dates_of(neither, "Boxing Day") == []
    end

    test "a name no holiday has removes nothing" do
      {:ok, holidays} = Holidays.holidays(territory: :AU)
      assert Holidays.remove(holidays, "Company Day") == {:ok, holidays}
    end

    test "removes a holiday added to the set" do
      {:ok, holidays} = Holidays.holidays(territory: :AU)
      {:ok, added} = Holidays.add(holidays, "1st friday in December", name: "Company Day")
      {:ok, removed} = Holidays.remove(added, "Company Day")

      assert removed == holidays
    end

    test "a bridge day no longer counts a holiday removed" do
      # Japan's Citizens' Holiday is the 22nd of September when the 21st and
      # the 23rd are public holidays, as they are in 2026.
      {:ok, holidays} = Holidays.holidays(territory: :JP)
      {:ok, before} = holidays_in(holidays, ~o"2026")
      {:ok, holidays} = Holidays.remove(holidays, "Respect-for-the-Aged Day")
      {:ok, japan} = holidays_in(holidays, ~o"2026")

      assert dates_of(before, "Citizens’ Holiday") == [~o"2026Y9M22D"]
      assert dates_of(japan, "Citizens’ Holiday") == []
    end

    test "invalid input is an error, not a crash" do
      {:ok, holidays} = Holidays.holidays(territory: :AU)

      assert Holidays.remove(holidays, 42) == {:error, {:invalid_name, 42}}
      assert Holidays.remove(holidays, [:public]) == {:error, {:invalid_name, :public}}

      assert Holidays.remove(holidays, [{"12-26", []}]) ==
               {:error, {:invalid_name, {"12-26", []}}}

      assert Holidays.remove(~o"2026", "Boxing Day") == {:error, {:invalid_holidays, ~o"2026"}}
      assert Holidays.remove(nil, "Boxing Day") == {:error, {:invalid_holidays, nil}}
    end
  end

  # date-holidays gives a holiday once on a day: of the holidays of one name,
  # in the territory's own language, that start on the same day, the first in
  # its order.
  describe "repeated holidays" do
    test "a holiday two rules give on one day is given once, and its observed day kept" do
      {:ok, weekday} = holidays_in(:AU, ~o"2028", subdivision: "NSW")
      {:ok, saturday} = holidays_in(:AU, ~o"2020", subdivision: "NSW")

      assert dates_of(weekday, "Anzac Day") == [~o"2028Y4M25D"]
      assert dates_of(saturday, "Anzac Day") == [~o"2020Y4M25D", ~o"2020Y4M27D"]
    end

    test "a repeat is the same name in the territory's own language" do
      # Swiss German names both of Switzerland's 26 December rules
      # Stephanstag; Neuchâtel names them in French, Saint-Etienne and
      # Lendemain de Noël.
      {:ok, switzerland} = holidays_in(:CH, ~o"2022-12")
      {:ok, neuchatel} = holidays_in(:CH, ~o"2022-12", subdivision: "NE")

      assert dates_of(switzerland, "Boxing Day") == [~o"2022Y12M26D"]
      assert dates_of(neuchatel, "Boxing Day") == [~o"2022Y12M26D", ~o"2022Y12M26D"]
    end

    test "a holiday decided against the others by type is kept as it is" do
      # Japan's 22 September bridge shares its name with three other rules.
      {:ok, japan} = holidays_in(:JP, ~o"2019")

      assert dates_of(japan, "Citizens’ Holiday") == [~o"2019Y4M30D", ~o"2019Y5M2D"]
    end
  end

  describe "holiday/2" do
    test "one holiday of the name is the holiday itself, on its substitute day when observed" do
      {:ok, christmas} = Holidays.holiday("Christmas Day", territory: :US)
      {:ok, days} = holidays_in(christmas, ~o"2026/2030")

      assert Tempo.metadata(christmas) == %{
               id: "12-25 and if sunday then next monday if saturday then previous friday",
               name: "Christmas Day",
               type: :public
             }

      # Every occurrence carries the holiday's name, the substitute day of 2027
      # among them.
      assert dates_of(days, "Christmas Day") == [
               ~o"2026Y12M25D",
               ~o"2027Y12M24D",
               ~o"2028Y12M25D",
               ~o"2029Y12M25D",
               ~o"2030Y12M25D"
             ]

      assert Tempo.metadata(days) == Tempo.metadata(christmas)

      {:ok, us} = Holidays.holidays(territory: :US)
      assert christmas in RecurrenceSet.members(us)
    end

    test "several holidays of the name are a set of them" do
      {:ok, citizens} = Holidays.holiday("Citizens’ Holiday", territory: :JP)

      assert Tempo.metadata(citizens) == %{territory: "JP", dates: :substitute}
      assert length(RecurrenceSet.members(citizens)) == 4
      assert Enum.uniq(member_names(citizens)) == ["Citizens’ Holiday"]
    end

    test "every holiday of the name, a substitute day of its own among them" do
      {:ok, christmas} = Holidays.holiday("Christmas Day", territory: :GB, subdivision: "ENG")
      {:ok, england} = holidays_in(:GB, ~o"2020/2028", subdivision: "ENG")
      {:ok, days} = holidays_in(christmas, ~o"2020/2028")

      assert length(RecurrenceSet.members(christmas)) == 2

      assert Tempo.metadata(christmas) == %{
               subdivision: "ENG",
               territory: "GB",
               dates: :substitute
             }

      assert dates_of(days, "Christmas Day") == dates_of(england, "Christmas Day")
      assert ~o"2027Y12M27D" in dates_of(days, "Christmas Day")
    end

    test "a bridge day carries the holidays it is decided against" do
      {:ok, citizens} = Holidays.holiday("Citizens’ Holiday", territory: :JP)
      {:ok, in_2026} = holidays_in(citizens, ~o"2026")
      {:ok, in_2025} = holidays_in(citizens, ~o"2025")

      assert dates_of(in_2026, "Citizens’ Holiday") == [~o"2026Y9M22D"]
      assert dates_of(in_2025, "Citizens’ Holiday") == []
    end

    test "a holiday moved off another still moves" do
      {:ok, fahrt} = Holidays.holiday("Näfelser Fahrt", territory: :CH, subdivision: "GL")
      {:ok, glarus} = holidays_in(:CH, ~o"2021", subdivision: "GL")
      {:ok, days} = holidays_in(fahrt, ~o"2021")

      assert Tempo.metadata(fahrt).name == "Näfelser Fahrt"
      assert dates_of(days, "Näfelser Fahrt") == [~o"2021Y4M8D"]
      assert dates_of(days, "Näfelser Fahrt") == dates_of(glarus, "Näfelser Fahrt")
    end

    test "a name in any language finds the holiday, named in the request's locale" do
      {:ok, english} = Holidays.holiday("Christmas Day", territory: :AT, locale: "de-AT")
      {:ok, german} = Holidays.holiday("Christtag", territory: :AT, locale: "de-AT")

      assert Tempo.metadata(english).name == "Christtag"
      assert english == german
    end

    test "a holiday by its id" do
      {:ok, anzac} = Holidays.holiday("04-25", territory: :AU)
      assert Tempo.metadata(anzac).name == "Anzac Day"
    end

    test ":territory names the territory" do
      {:ok, anzac} = Holidays.holiday("Anzac Day", territory: :AU)
      assert Tempo.metadata(anzac) == %{id: "04-25", name: "Anzac Day", type: :public}
    end

    test ":locale names the territory and the language" do
      {:ok, christtag} = Holidays.holiday("Christmas Day", locale: "de-AT")

      assert christtag ==
               Holidays.holiday("Christmas Day", territory: :AT, locale: "de-AT") |> elem(1)

      assert Tempo.metadata(christtag).name == "Christtag"
    end

    test ":territory wins over :locale, which names the language alone" do
      {:ok, us} = Holidays.holiday("Christmas Day", territory: :US)
      {:ok, both} = Holidays.holiday("Christmas Day", territory: :US, locale: "de-AT")

      assert Tempo.metadata(both).id == Tempo.metadata(us).id
      refute Tempo.metadata(both).id == "12-25"
    end

    test "with neither, the territory is the current locale's" do
      Localize.put_locale("en-AU")
      assert Holidays.holiday("Anzac Day") == Holidays.holiday("Anzac Day", territory: :AU)

      Localize.put_locale("en-US")
      assert Holidays.holiday("Anzac Day") == {:error, {:unknown_holiday, "Anzac Day"}}

      assert Holidays.holiday("Christmas Day") ==
               Holidays.holiday("Christmas Day", territory: :US)
    end

    test ":include and :exclude narrow the holidays of the name" do
      assert {:ok, _christmas} =
               Holidays.holiday("Christmas Day", territory: :AU, include: :public)

      assert Holidays.holiday("Christmas Day", territory: :AU, include: :bank) ==
               {:error, {:unknown_holiday, "Christmas Day"}}

      assert Holidays.holiday("Christmas Day", territory: :AU, exclude: :public) ==
               {:error, {:unknown_holiday, "Christmas Day"}}
    end

    test "invalid input is an error, not a crash" do
      assert Holidays.holiday("Company Day", territory: :AU) ==
               {:error, {:unknown_holiday, "Company Day"}}

      assert Holidays.holiday("", territory: :AU) == {:error, {:unknown_holiday, ""}}
      assert Holidays.holiday(42, territory: :AU) == {:error, {:invalid_name, 42}}
      assert Holidays.holiday(nil, territory: :AU) == {:error, {:invalid_name, nil}}
      assert Holidays.holiday(:"", territory: :AU) == {:error, {:invalid_name, :""}}

      assert Holidays.holiday("Christmas Day", territory: :ZZ) ==
               {:error, {:unknown_territory, "ZZ"}}

      assert Holidays.holiday("Christmas Day", territory: :AU, bogus: true) ==
               {:error, {:invalid_option, :bogus}}

      assert Holidays.holiday("Christmas Day", territory: :AU, include: :holiday) ==
               {:error, {:invalid_holiday_type, :holiday}}

      assert Holidays.holiday("Christmas Day", :AU) == {:error, {:invalid_option, :AU}}
      assert Holidays.holiday(:AU, "Christmas Day") == {:error, {:invalid_name, :AU}}
    end
  end

  describe "holidays in a window" do
    test "every AU holiday in 2026" do
      assert {:ok, holidays} = holidays_in(:AU, ~o"2026")

      assert ~o"2026Y1M1D" in dates_of(holidays, "New Year’s Day")
      assert ~o"2026Y1M26D" in dates_of(holidays, "Australia Day")
      assert ~o"2026Y4M3D" in dates_of(holidays, "Good Friday")
      assert ~o"2026Y4M25D" in dates_of(holidays, "Anzac Day")
      assert ~o"2026Y12M25D" in dates_of(holidays, "Christmas Day")
      # Boxing Day 2026 is Saturday the 26th, observed on Monday the 28th.
      assert dates_of(holidays, "Boxing Day") == [~o"2026Y12M28D"]
    end

    test "returns the holidays earliest first, each tagged with its holiday" do
      {:ok, holidays} = holidays_in(:AU, ~o"2026")
      names = occurrence_names(holidays)

      assert hd(names) == "New Year’s Day"
      assert "Boxing Day" in names
      assert Tempo.metadata(holidays) == %{territory: "AU", dates: :substitute}

      new_year = Enum.find(territory_holidays(:AU), &(&1.name == "New Year’s Day"))
      assert Tempo.metadata(IntervalSet.first(holidays))[:id] == new_year.rule
    end

    test "converts over any window, not only a year" do
      # A July-to-June financial year crosses the year end: it holds Christmas
      # 2026 and New Year's Day 2027.
      {:ok, holidays} = holidays_in(:AU, ~o"2026-07/2027-07")

      assert ~o"2026Y12M25D" in dates_of(holidays, "Christmas Day")
      assert ~o"2027Y1M1D" in dates_of(holidays, "New Year’s Day")
      refute ~o"2026Y1M1D" in dates_of(holidays, "New Year’s Day")
    end

    test "a diary's clashes with the holidays are labelled with the holiday hit" do
      {:ok, holidays} = Holidays.holidays(territory: :AU)
      {:ok, diary} = IntervalSet.new([Tempo.to_interval!(~o"2026-12-25T10/2026-12-25T11")])

      {:ok, clashes} = Tempo.intersection(diary, holidays, metadata: :merge)
      assert occurrence_names(clashes) == ["Christmas Day"]
    end

    test "the same recurrences give another year's dates" do
      # Easter moves year to year: in 2027 Easter Sunday is 28 March, so Good
      # Friday is the 26th and Easter Monday the 29th.
      {:ok, holidays} = holidays_in(:AU, ~o"2027")

      assert ~o"2027Y3M26D" in dates_of(holidays, "Good Friday")
      assert ~o"2027Y3M29D" in dates_of(holidays, "Easter Monday")
    end

    test "an unknown territory is an error, not a crash" do
      assert {:error, {:unknown_territory, "ZZ"}} = holidays_in(:ZZ, ~o"2026")
    end
  end

  describe "a period split over the year end" do
    test "is one member: Victoria's summer school holidays run through 31 December" do
      # date-holidays cannot run a period past the year end, so it writes the
      # summer holidays as two entries, the December one ending on the 30th.
      {:ok, school} = holidays_in(:AU, ~o"2026", subdivision: "VIC", include: :school)

      assert [summer] =
               for(
                 term <- IntervalSet.members(school),
                 Tempo.metadata(term).name == "Term 4 holidays",
                 do: term
               )

      assert Tempo.Interval.from(summer) == ~o"2026Y12M19D"
      assert Tempo.Interval.to(summer) == ~o"2027Y1M27D"
    end

    test "is in the window of each year it overlaps" do
      {:ok, school} = holidays_in(:AU, ~o"2027", subdivision: "VIC", include: :school)
      assert dates_of(school, "Term 4 holidays") == [~o"2026Y12M19D", ~o"2027Y12M18D"]
    end

    test "a dated period keeps its length" do
      {:ok, school} = holidays_in(:AU, ~o"2026", subdivision: "VIC", include: :school)
      assert dates_of(school, "Term 3 holidays") == [~o"2026Y9M19D"]

      assert Enum.all?(IntervalSet.members(school), fn term ->
               Tempo.metadata(term).name != "Term 3 holidays" or Tempo.exactly?(term, ~o"P16D")
             end)
    end

    test "same-name holidays on neighbouring days stay separate" do
      # Only a period split over the year end is joined: two day rules that share
      # a name, as Eid al-Fitr's first and second days do, stay two occurrences.
      holidays = holiday_set([{"12-25", "Festival", :school}, {"12-26", "Festival", :school}])

      assert {:ok, occurrences} = holidays_in(holidays, ~o"2026")
      assert length(IntervalSet.members(occurrences)) == 2
    end

    test "adjacent holidays with different names stay separate" do
      {:ok, holidays} = holidays_in(:AU, ~o"2026")

      assert "Christmas Day" in occurrence_names(holidays)
      assert "Boxing Day" in occurrence_names(holidays)
    end
  end

  describe "observed-date substitution" do
    test "a holiday on a Sunday is observed the following Monday" do
      # Australia Day 2025 falls on Sunday the 26th, so it is observed on Monday
      # the 27th.
      {:ok, holidays} = holidays_in(:AU, ~o"2025")
      assert dates_of(holidays, "Australia Day") == [~o"2025Y1M27D"]
    end

    test "a holiday on a Saturday is observed the following Monday" do
      # New Year's Day 2028 falls on Saturday the 1st; Monday the 3rd observed.
      {:ok, holidays} = holidays_in(:AU, ~o"2028")
      assert dates_of(holidays, "New Year’s Day") == [~o"2028Y1M3D"]
    end

    test "a weekday holiday is not shifted" do
      # 26 January 2026 is a Monday — no substitution, one date only.
      {:ok, holidays} = holidays_in(:AU, ~o"2026")
      assert dates_of(holidays, "Australia Day") == [~o"2026Y1M26D"]
    end

    test "a holiday carrying no substitution rule keeps its own date" do
      # Anzac Day 2026 falls on a Saturday, and its rule names no substitute day.
      assert gregorian_dates("04-25", ~o"2026") == ["2026-04-25"]
    end
  end

  describe "dates: the day a holiday is observed on" do
    test "England's 2026 holidays count Boxing Day once, on the day it is observed" do
      for {dates, count, boxing_day} <- [
            {:substitute, 8, [~o"2026Y12M28D"]},
            {:gazetted, 8, [~o"2026Y12M26D"]},
            {:both, 9, [~o"2026Y12M26D", ~o"2026Y12M28D"]}
          ] do
        {:ok, england} =
          holidays_in(:GB, ~o"2026", subdivision: "ENG", exclude: :observance, dates: dates)

        assert {dates, IntervalSet.count(england)} == {dates, count}
        assert {dates, dates_of(england, "Boxing Day")} == {dates, boxing_day}
      end
    end

    test "an and-if holiday is on its substitute day in place of its own date" do
      # Christmas 2021 falls on a Saturday, and Australia observes it on Monday
      # the 27th as well.
      {:ok, substitute} = holidays_in(:AU, ~o"2021")
      {:ok, gazetted} = holidays_in(:AU, ~o"2021", dates: :gazetted)
      {:ok, both} = holidays_in(:AU, ~o"2021", dates: :both)

      assert dates_of(substitute, "Christmas Day") == [~o"2021Y12M27D"]
      assert dates_of(gazetted, "Christmas Day") == [~o"2021Y12M25D"]
      assert dates_of(both, "Christmas Day") == [~o"2021Y12M25D", ~o"2021Y12M27D"]
    end

    test "a substitute entry takes the holiday's own date in the years it is in force" do
      # Japan's Constitution Day falls on Sunday 3 May 2026 and is
      # observed on Wednesday the 6th, as it has been since 2007. In 1970, before
      # Japan observed substitute days, the Sunday was the holiday.
      {:ok, japan_2026} = holidays_in(:JP, ~o"2026")
      {:ok, japan_1970} = holidays_in(:JP, ~o"1970")

      assert dates_of(japan_2026, "Constitution Day") == [~o"2026Y5M6D"]
      assert dates_of(japan_1970, "Constitution Day") == [~o"1970Y5M3D"]
    end

    test "a replaced holiday is not on the weekdays its substitute entries take, in their years" do
      # Japan's two substitute entries for Constitution Day, the Monday after a
      # Sunday from 1973 and the Wednesday since 2007, both take the Sunday.
      {:ok, japan} = Holidays.holidays(territory: :JP)
      constitution = Enum.find(territory_holidays(:JP), &(&1.rule == "05-03"))

      assert Tempo.to_iso8601!(member_of(japan, constitution)) ==
               "{R/{../1972Y}/P1Y/FL5M3DN,R/{1973Y/..}/P1Y/FL5M3D{1..6}KN}"
    end

    test "a substitute day for one named year is an extra day beside its holiday" do
      # Children's Day and Buddha's Birthday share Monday 5 May 2025; the
      # substitute day, Tuesday the 6th, is a day off beside them.
      {:ok, korea} = holidays_in(:KR, ~o"2025")
      assert dates_of(korea, "Children’s Day") == [~o"2025Y5M5D", ~o"2025Y5M6D"]
    end

    test "a moved holiday is on its own date only when gazetted dates are asked for" do
      # The Northern Territory moves Christmas off a Saturday to the Monday.
      {:ok, moved} = holidays_in(:AU, ~o"2021", subdivision: "NT")
      {:ok, both} = holidays_in(:AU, ~o"2021", subdivision: "NT", dates: :both)
      {:ok, gazetted} = holidays_in(:AU, ~o"2021", subdivision: "NT", dates: :gazetted)

      assert dates_of(moved, "Christmas Day") == [~o"2021Y12M27D"]
      assert dates_of(both, "Christmas Day") == [~o"2021Y12M27D"]
      assert dates_of(gazetted, "Christmas Day") == [~o"2021Y12M25D"]
    end

    test "an unknown dates value is an error" do
      assert {:error, {:invalid_dates, :observed}} =
               Holidays.holidays(territory: :GB, dates: :observed)
    end
  end

  describe "US federal holidays" do
    test "projects the 2026 federal holidays" do
      # date-holidays carries all types, so the US set includes observances
      # (Valentine's Day, Tax Day, …) alongside the federal public holidays
      # asserted here. It spells Labor "Labour"; Juneteenth is honoured through
      # its `since 2021` filter.
      assert {:ok, holidays} = holidays_in(:US, ~o"2026")

      assert ~o"2026Y1M1D" in dates_of(holidays, "New Year’s Day")
      assert ~o"2026Y6M19D" in dates_of(holidays, "Juneteenth")
      assert ~o"2026Y1M19D" in dates_of(holidays, "Martin Luther King Jr. Day")
      assert ~o"2026Y2M16D" in dates_of(holidays, "Washington’s Birthday")
      assert ~o"2026Y5M25D" in dates_of(holidays, "Memorial Day")
      # 4 July 2026 is a Saturday, so Friday the 3rd is observed alongside it.
      assert ~o"2026Y7M3D" in dates_of(holidays, "Independence Day")
      # The test process's locale is `en`, which is `en-US`: the dataset's
      # American name.
      assert ~o"2026Y9M7D" in dates_of(holidays, "Labor Day")
      assert ~o"2026Y10M12D" in dates_of(holidays, "Columbus Day")
      assert ~o"2026Y11M11D" in dates_of(holidays, "Veterans Day")
      assert ~o"2026Y11M26D" in dates_of(holidays, "Thanksgiving Day")
      assert ~o"2026Y12M25D" in dates_of(holidays, "Christmas Day")
    end

    test "Memorial Day is the last Monday in May" do
      {:ok, holidays} = holidays_in(:US, ~o"2026")
      assert dates_of(holidays, "Memorial Day") == [~o"2026Y5M25D"]
    end

    test "a Saturday holiday is observed the prior Friday" do
      # Independence Day 2026 is Saturday 4 July; the US observes it on Friday
      # the 3rd — the opposite direction to the AU weekend rule.
      {:ok, holidays} = holidays_in(:US, ~o"2026")
      assert dates_of(holidays, "Independence Day") == [~o"2026Y7M3D"]
    end

    test "a Sunday holiday is observed the next Monday" do
      # New Year's Day 2023 is Sunday 1 January, observed on Monday the 2nd; both
      # days are separate occurrences when both are asked for.
      {:ok, holidays} = holidays_in(:US, ~o"2023")
      assert dates_of(holidays, "New Year’s Day") == [~o"2023Y1M2D"]

      {:ok, both} = holidays_in(:US, ~o"2023", dates: :both)
      assert dates_of(both, "New Year’s Day") == [~o"2023Y1M1D", ~o"2023Y1M2D"]
    end
  end

  describe "relative-weekday holidays" do
    test "the weekday before a date — US Memorial Day (monday before 06-01)" do
      rule = read!("monday before 06-01")

      assert {:ok, [interval]} = materialise(rule, ~o"2026")
      assert Tempo.Interval.from(interval) == ~o"2026Y5M25D"

      # Re-projects: the last Monday of May 2027 is the 31st.
      assert {:ok, [interval_2027]} = materialise(rule, ~o"2027")
      assert Tempo.Interval.from(interval_2027) == ~o"2027Y5M31D"
    end

    test "the weekday after a date (friday after 11-11)" do
      rule = read!("friday after 11-11")

      assert {:ok, [interval]} = materialise(rule, ~o"2026")
      assert Tempo.Interval.from(interval) == ~o"2026Y11M13D"
    end
  end

  describe "Islamic (Hijri) holidays" do
    test "materialise in the Islamic calendar, not Gregorian" do
      # Islamic New Year — 1 Muharram. Projected onto the Gregorian year
      # 2025, which holds 1 Muharram of the Hijri year 1447.
      rule = read!("1 Muharram")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.Interval.from(interval) == ~o"1447Y1M1D[u-ca=islamic-umalqura]"
    end

    test "a P<n>D span covers that many days, crossing months in-calendar" do
      # Eid al-Fitr — "30 Ramadan P4D" runs from 30 Ramadan into Shawwal.
      # 30 Ramadan 1447 falls in the Gregorian year 2026.
      rule = read!("30 Ramadan P4D")

      assert {:ok, [interval]} = materialise(rule, ~o"2026")
      assert Tempo.Interval.from(interval) == ~o"1447Y9M30D[u-ca=islamic-umalqura]"
      assert Tempo.Interval.to(interval) == ~o"1447Y10M3D[u-ca=islamic-umalqura]"
    end

    test "a lunar date can fall twice in one Gregorian year" do
      # 30 Ramadan (Eid al-Fitr's eve) fell in both Hijri 1420 and 1421
      # within the Gregorian year 2000 — the recurrence yields both.
      rule = read!("30 Ramadan P4D")

      assert {:ok, [first, second]} = materialise(rule, ~o"2000")
      assert Tempo.Interval.from(first) == ~o"1420Y9M30D[u-ca=islamic-umalqura]"
      assert Tempo.Interval.to(first) == ~o"1420Y10M3D[u-ca=islamic-umalqura]"
      assert Tempo.Interval.from(second) == ~o"1421Y9M30D[u-ca=islamic-umalqura]"
      assert Tempo.Interval.to(second) == ~o"1421Y10M3D[u-ca=islamic-umalqura]"
    end
  end

  describe "occurrence-level metadata gates (active / disable / enable)" do
    test "a disable+enable pair moves a real holiday — GB Spring bank holiday, 2022 Jubilee" do
      # In 2022 the Spring bank holiday was moved off the last-Monday-of-May
      # (30 May) to Thursday 2 June for the Platinum Jubilee, expressed in the
      # data as disable 2022-05-30 + enable 2022-06-02.
      {:ok, holidays} = holidays_in(:GB, ~o"2022")

      assert ~o"2022Y6M2D" in dates_of(holidays, "Spring bank holiday")
      refute ~o"2022Y5M30D" in dates_of(holidays, "Spring bank holiday")

      # A year the move does not touch keeps the computed last Monday of May.
      {:ok, holidays_2021} = holidays_in(:GB, ~o"2021")
      assert ~o"2021Y5M31D" in dates_of(holidays_2021, "Spring bank holiday")
    end

    test "a disabled occurrence is dropped — GB Early May bank holiday, 2020" do
      # The 2020 Early May bank holiday was disabled (moved to VE Day, 8 May).
      {:ok, holidays_2020} = holidays_in(:GB, ~o"2020")
      refute ~o"2020Y5M4D" in dates_of(holidays_2020, "Early May bank holiday")

      {:ok, holidays_2021} = holidays_in(:GB, ~o"2021")
      assert ~o"2021Y5M3D" in dates_of(holidays_2021, "Early May bank holiday")
    end

    test "an active window gates a rule to its years" do
      rule = read!("03-20", active: [{~D[2010-01-01], nil}])

      assert {:ok, []} = materialise(rule, ~o"2009")
      assert {:ok, [interval]} = materialise(rule, ~o"2010")
      assert Tempo.Interval.from(interval) == ~o"2010Y3M20D"
    end

    test "a disable+enable pair moves a hand-built occurrence, leaving other years alone" do
      rule = read!("03-20", disable: [~D[2010-03-20]], enable: [~D[2010-03-22]])

      assert {:ok, [moved]} = materialise(rule, ~o"2010")
      assert Tempo.Interval.from(moved) == ~o"2010Y3M22D"

      assert {:ok, [untouched]} = materialise(rule, ~o"2011")
      assert Tempo.Interval.from(untouched) == ~o"2011Y3M20D"
    end
  end

  describe "Hebrew calendar holidays" do
    test "materialise in the Hebrew calendar, not Gregorian" do
      # Rosh Hashanah — 1 Tishrei. Projected onto Gregorian 2025, which holds
      # 1 Tishrei of the Hebrew year 5786.
      rule = read!("1 Tishrei")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.equal?(Tempo.Interval.from(interval), ~o"5786Y1M1D[u-ca=hebrew]")
    end

    test "Adar II carries Purim in both leap and non-leap years" do
      # date-holidays writes Purim as "14 AdarII", the Adar before Nisan:
      # traditional month 6, which is Adar, the 6th month of an ordinary year,
      # and Adar II, the 7th month of a leap year.
      rule = read!("14 AdarII")

      # 2025 → Hebrew 5785, an ordinary year.
      assert {:ok, [ordinary]} = materialise(rule, ~o"2025")
      assert Tempo.equal?(Tempo.Interval.from(ordinary), ~o"5785Y6M14D[u-ca=hebrew]")

      # 2024 → Hebrew 5784, a leap year; month 7 is Adar II.
      assert {:ok, [leap]} = materialise(rule, ~o"2024")
      assert Tempo.equal?(Tempo.Interval.from(leap), ~o"5784Y7M14D[u-ca=hebrew]")
    end

    test "a month after Adar is the same month in ordinary and leap years" do
      # Passover — 15 Nisan, the 7th month of the ordinary year 5786 (2026)
      # and the 8th of the leap year 5787 (2027)
      rule = read!("15 Nisan")

      assert {:ok, [ordinary]} = materialise(rule, ~o"2026")
      assert Tempo.equal?(Tempo.Interval.from(ordinary), ~o"5786Y7M15D[u-ca=hebrew]")

      assert {:ok, [leap]} = materialise(rule, ~o"2027")
      assert Tempo.equal?(Tempo.Interval.from(leap), ~o"5787Y8M15D[u-ca=hebrew]")
    end

    test "Adar is Adar I in a leap year, as date-holidays reads it" do
      rule = read!("14 Adar")

      # 2027 holds Adar I of the leap year 5787; 2026 holds Adar of the
      # ordinary year 5786, the month that holds Purim.
      assert {:ok, [adar_i]} = materialise(rule, ~o"2027")
      assert Tempo.equal?(Tempo.Interval.from(adar_i), ~o"5787Y6M14D[u-ca=hebrew]")

      assert {:ok, [adar]} = materialise(rule, ~o"2026")
      assert Tempo.equal?(Tempo.Interval.from(adar), ~o"5786Y6M14D[u-ca=hebrew]")
    end
  end

  describe "Julian calendar holidays" do
    test "a Julian fixed date is returned in the Julian calendar" do
      # Orthodox Christmas — julian 12-25 — the Julian date whose Gregorian
      # projection (7 January this century) falls in the requested year.
      rule = read!("julian 12-25")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.Interval.from(interval) == ~o"2024Y12M25D[u-ca=julian]"

      assert {:ok, ~o"2025Y1M7D"} =
               Tempo.to_calendar(Tempo.Interval.from(interval), Calendrical.Gregorian)
    end

    test "a P<n>D span covers that many days" do
      rule = read!("julian 12-25 P2D")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.Interval.from(interval) == ~o"2024Y12M25D[u-ca=julian]"
      assert Tempo.Interval.to(interval) == ~o"2024Y12M26D[u-ca=julian]"
    end
  end

  describe "lunisolar calendar holidays (Chinese, Korean)" do
    test "Chinese New Year is returned in the Chinese calendar" do
      rule = read!("chinese 01-0-01")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.equal?(Tempo.Interval.from(interval), ~o"4662Y1M1D[u-ca=chinese]")
    end

    test "the traditional month is resolved past an intercalary month" do
      # Mid-Autumn is traditional month 8; the Chinese year 4662 carries a leap
      # month 6, so the ordinal month of the returned date is 9.
      rule = read!("chinese 08-0-15")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.equal?(Tempo.Interval.from(interval), ~o"4662Y9M15D[u-ca=chinese]")
    end

    test "day 0 is the eve — the last day of the previous month" do
      rule = read!("chinese 01-0-00")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.equal?(Tempo.Interval.from(interval), ~o"4661Y12M29D[u-ca=chinese]")
    end

    test "Korean Seollal is returned in the Korean (dangi) calendar with its span" do
      rule = read!("korean 01-0-01 P3D")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.equal?(Tempo.Interval.from(interval), ~o"4358Y1M1D[u-ca=dangi]")
      assert Tempo.equal?(Tempo.Interval.to(interval), ~o"4358Y1M3D[u-ca=dangi]")
    end
  end

  describe "Chinese solar-term holidays" do
    test "Qingming is the day the sun reaches 15° ecliptic longitude, in China time" do
      rule = read!("chinese 5-01 solarterm")

      # Qingming is 4 April in 2025, 5 April in 2023: a day of the Gregorian
      # year the sun reaches the term in.
      assert {:ok, [y2025]} = materialise(rule, ~o"2025")
      assert Tempo.Interval.from(y2025) == ~o"2025Y4M4D"

      assert {:ok, [y2023]} = materialise(rule, ~o"2023")
      assert Tempo.Interval.from(y2023) == ~o"2023Y4M5D"
    end
  end

  describe "equinox and solstice holidays" do
    test "Japan's Vernal Equinox Day is the March equinox in JST" do
      rule = read!("march equinox in +09:00")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.Interval.from(interval) == ~o"2025Y3M20D"
    end

    test "Japan's Autumnal Equinox Day is the September equinox in JST" do
      rule = read!("september equinox in +09:00")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.Interval.from(interval) == ~o"2025Y9M23D"
    end

    test "a solstice with no timezone is computed in GMT" do
      rule = read!("december solstice")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.Interval.from(interval) == ~o"2025Y12M21D"
    end

    test "a numeric-offset timezone HH:MM survives time-stripping" do
      # The `:00` of `+09:00` is the offset's minutes, not a clock time.
      rule = read!("march equinox in +09:00")

      assert Tempo.to_iso8601!(rule) == "R/../P1Y/FL(march-equinox@+09:00)eN"
    end

    test "a named IANA timezone resolves the civil date via the tz database" do
      # Chile's June solstice, observed in Santiago (UTC−4 in June).
      rule = read!("june solstice in America/Santiago")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.Interval.from(interval) == ~o"2025Y6M20D"
    end
  end

  describe "grammar extensions" do
    test "an Easter-relative rule carries a P<n>D span" do
      rule = read!("easter 47 P4D")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      # Easter 2025 is 20 April; +47 days is 6 June, spanning four days.
      assert Tempo.Interval.from(interval) == ~o"2025Y6M6D"
      assert Tempo.Interval.to(interval) == ~o"2025Y6M9D"
    end

    test "a calendar span tolerates a full duration suffix (P3DT0H0M)" do
      with_time = read!("1 Shawwal P3DT0H0M")
      plain = read!("1 Shawwal P3D")

      assert Tempo.to_iso8601!(with_time) == Tempo.to_iso8601!(plain)
      assert [interval] = material_spans(starting_in(with_time, ~o"2026"))
      assert interval == "2026-03-20..2026-03-22"
    end

    test "a weekday after the Nth weekday after a fixed date" do
      # The Thursday after the first Sunday on or after 1 September.
      rule = read!("thursday after 1st sunday after 09-01")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.Interval.from(interval) == ~o"2025Y9M11D"
    end

    test "an Nth weekday in month overflows into the next month when the month is short" do
      # October 2027 has only four Mondays, so the "5th monday in October"
      # (an NZ-MBH anniversary) overflows to 1 November.
      rule = read!("5th monday in October")

      assert {:ok, [interval]} = materialise(rule, ~o"2027")
      assert Tempo.Interval.from(interval) == ~o"2027Y11M1D"

      # The recurrence expresses the same count from the 1st declaratively —
      # overflowing in a four-Monday October, inside October 2029 (five Mondays).
      assert recurrence_dates(rule, ~o"2027") == ["2027-11-01"]
      assert recurrence_dates(rule, ~o"2029") == ["2029-10-29"]
    end

    test "a date-precise `prior to` gates by the occurrence date, not just the year" do
      # Norfolk Island's holiday moved on 2022-09-09; the prior-to window keeps
      # the June occurrence in 2022 (before the cutoff) but not in 2023.
      rule = read!("Monday after 2nd saturday in June prior to 2022-09-09")

      assert {:ok, [interval]} = materialise(rule, ~o"2022")
      assert Tempo.Interval.from(interval) == ~o"2022Y6M13D"
      assert {:ok, []} = materialise(rule, ~o"2023")
    end

    test "the 'and' chaining a since-condition to a bare if is a shift, not an add" do
      # `since 2022 and if sunday …` chains the year condition to a bare `if`
      # (move), unlike the additive `and if`. 28 April 2024 is a Sunday.
      chained = read!("04-28 since 2022 and if sunday then next monday")
      assert {:ok, [interval]} = materialise(chained, ~o"2024")
      assert Tempo.Interval.from(interval) == ~o"2024Y4M29D"

      # A genuine additive `and if` keeps the original and adds the observed:
      # 2 March 2025 is a Sunday.
      additive = read!("03-02 and if sunday then next monday")
      assert recurrence_dates(additive, ~o"2025") == ["2025-03-02", "2025-03-03"]
    end

    test "clause modes are per-clause: a shift clause then an additive one" do
      # Tonga: the bare `if …` moves the holiday; the later `and if …` adds.
      rule =
        read!(
          "06-04 if thursday,friday,saturday,sunday then next monday and if tuesday then previous monday"
        )

      # 4 June 2028 is a Sunday: the shift clause fires and moves it to Monday
      # the 5th, dropping the 4th (not an add).
      assert {:ok, [interval]} = materialise(rule, ~o"2028")
      assert Tempo.Interval.from(interval) == ~o"2028Y6M5D"

      # 4 June 2030 is a Tuesday: the additive clause keeps it and adds the
      # Monday before.
      assert recurrence_dates(rule, ~o"2030") == ["2030-06-03", "2030-06-04"]
    end
  end

  describe "year-boundary substitution" do
    test "an observed date crossing the year boundary is attributed to its own year" do
      # US New Year: 1 Jan observed the previous Friday when it is a Saturday.
      rule = read!("01-01 and if saturday then previous friday if sunday then next monday")

      # 1 Jan 2028 is a Saturday; its observed 31 Dec 2027 belongs to 2027.
      {:ok, ivs_2027} = materialise(rule, ~o"2027")

      assert ivs_2027 |> Enum.map(&Tempo.Interval.from/1) |> MapSet.new() ==
               MapSet.new([~o"2027Y1M1D", ~o"2027Y12M31D"])

      # 2028 keeps only its own 1 January — the 31 Dec 2027 observance is not
      # attributed here.
      {:ok, ivs_2028} = materialise(rule, ~o"2028")
      assert Enum.map(ivs_2028, &Tempo.Interval.from/1) == [~o"2028Y1M1D"]
    end
  end

  describe "day_start/1 (a day is just a day until placed)" do
    test "an Islamic holiday runs sunset to sunset at Mecca, on Riyadh's clock" do
      interval = single_interval(holiday_set("1 Shawwal", "Eid al-Fitr"), ~o"2025")
      {:ok, own} = Tempo.day_start(~o"1446Y10M1D[u-ca=islamic-umalqura]")

      assert Tempo.Interval.from(interval) == Tempo.Interval.from(own)
      assert Tempo.Interval.to(interval) == Tempo.Interval.to(own)

      {:ok, {from, to}} = Tempo.Interval.instants(interval)
      assert {from.time_zone, to.time_zone} == {"Asia/Riyadh", "Asia/Riyadh"}
      assert DateTime.to_date(DateTime.convert!(from, Calendar.ISO)) == ~D[2025-03-29]
    end

    test "a Hebrew holiday runs sunset to sunset at Jerusalem, as Calendrical bounds it" do
      passover = single_interval(holiday_set("15 Nisan", "Pesach"), ~o"2026")
      {:ok, nisan_15} = Date.convert(~D[2026-04-02], Calendrical.Hebrew)
      {:ok, {start, stop}} = Calendrical.Hebrew.day_bounds(nisan_15)
      {:ok, {from, to}} = Tempo.Interval.instants(passover)

      assert {utc_iso(from), utc_iso(to)} ==
               {DateTime.truncate(start, :second), DateTime.truncate(stop, :second)}

      assert from.time_zone == "Asia/Jerusalem"
    end

    test "every Hebrew holiday of a year is placed, none left a whole day" do
      {:ok, holidays} = Holidays.holidays(territory: :IL)
      {:ok, in_2026} = Tempo.to_interval(holidays, within: ~o"2026")
      {:ok, placed} = Holidays.day_start(in_2026)

      hebrew =
        placed
        |> IntervalSet.members()
        |> Enum.filter(&(Tempo.metadata(&1)[:calendar] == Calendrical.Hebrew))

      assert [_ | _] = hebrew

      for holiday <- hebrew do
        assert {:ok, {%DateTime{time_zone: "Asia/Jerusalem"} = from, _to}} =
                 Tempo.Interval.instants(holiday)

        refute DateTime.to_time(from) == ~T[00:00:00]
      end
    end

    test "a Gregorian-calendar holiday is untouched" do
      interval = single_interval(holiday_set("12-25", "Christmas"), ~o"2025")

      assert Tempo.Interval.from(interval) == ~o"2025Y12M25D"
    end

    test "a holiday of a sunset calendar is told by its rule's calendar, the civil days beside it in its place's zone" do
      # A set of occurrences is in one calendar, so Eid al-Fitr beside the
      # Gregorian Founding Day is a Gregorian day. Its rule's calendar, which
      # each member carries, is what says its day begins the evening before.
      {:ok, holidays} = Holidays.holidays(territory: :SA, include: :public)

      eid_member =
        holidays
        |> RecurrenceSet.members()
        |> Enum.find(&(Tempo.metadata(&1).name =~ "Eid al-Fitr"))

      assert Tempo.metadata(eid_member).calendar == Calendrical.Islamic.UmmAlQura

      {:ok, in_2026} = Tempo.to_interval(holidays, within: ~o"2026")
      occurrences = IntervalSet.members(in_2026)
      eid = Enum.find(occurrences, &(Tempo.metadata(&1).name =~ "Eid al-Fitr"))
      founding_day = Enum.find(occurrences, &(Tempo.metadata(&1).name =~ "Founding"))

      assert Tempo.Interval.from(eid).calendar == Calendar.ISO
      refute Map.has_key?(Tempo.metadata(founding_day), :calendar)

      {:ok, evenings} = Holidays.day_start(in_2026)
      placed = IntervalSet.members(evenings)
      eid_evening = Enum.find(placed, &(Tempo.metadata(&1).name =~ "Eid al-Fitr"))

      {:ok, {begins, _ends}} = Tempo.Interval.instants(eid_evening)
      begins = DateTime.convert!(begins, Calendar.ISO)

      assert {DateTime.to_date(begins), begins.time_zone} ==
               {Date.add(greg_date(eid), -1), "Asia/Riyadh"}

      # A Gregorian holiday is the day it is, in Riyadh.
      founding_evening = Enum.find(placed, &(Tempo.metadata(&1).name =~ "Founding"))
      assert {:ok, in_riyadh} = Tempo.in_zone(founding_day, "Asia/Riyadh")
      assert founding_evening == in_riyadh
    end

    test "an occurrence that carries no calendar is told by the calendar its day is in" do
      {:ok, day} = Tempo.to_interval(~o"1447Y10M1D[u-ca=islamic-umalqura]")
      {:ok, set} = IntervalSet.new([day])
      {:ok, evenings} = Holidays.day_start(set)
      [evening] = IntervalSet.members(evenings)

      {:ok, {begins, _ends}} = Tempo.Interval.instants(evening)
      assert begins.time_zone == "Asia/Riyadh"
    end

    test "a lazy set stays lazy, its place read from its first occurrences" do
      {:ok, holidays} = Holidays.holidays(territory: :SA, include: :public)
      {:ok, from_2026} = Tempo.select(~o"2026/..", holidays)
      {:ok, evenings} = Holidays.day_start(from_2026)

      refute Tempo.bounded?(evenings)
      assert [founding_day, eid | _rest] = evenings |> IntervalSet.walk() |> Enum.take(3)

      {:ok, {begins, _ends}} = Tempo.Interval.instants(eid)
      begins = DateTime.convert!(begins, Calendar.ISO)

      assert {DateTime.to_date(begins), DateTime.to_time(begins), begins.time_zone} ==
               {~D[2026-03-18], ~T[18:31:01], "Asia/Riyadh"}

      assert Tempo.zoned?(founding_day)
    end

    test "a lazy set of no sunset holidays is left as it is" do
      {:ok, holidays} = Holidays.holidays(territory: :AU)
      {:ok, from_2026} = Tempo.select(~o"2026/..", holidays)

      assert Holidays.day_start(from_2026) == {:ok, from_2026}
    end

    test "a value that is not occurrences is an error" do
      assert {:error, {:invalid_occurrences, :nope}} = Holidays.day_start(:nope)
    end
  end

  describe "Islamic day-count rollover (date-holidays encoding)" do
    test "a 30th day in a 29-day month rolls into the next month, labelled truly" do
      # date-holidays encodes Saudi Eid al-Fitr as "30 Ramadan P4D". When Ramadan
      # has 29 days (1436), the 30th day counting from its start is 1 Shawwal —
      # Eid itself — so the occurrence is labelled 1 Shawwal, not a fictional
      # "30 Ramadan", and it is no longer dropped.
      rule = read!("30 Ramadan P4D")

      assert {:ok, [interval]} = materialise(rule, ~o"2015")
      assert Tempo.Interval.from(interval) == ~o"1436Y10M1D[u-ca=islamic-umalqura]"
      assert gregorian_dates("30 Ramadan P4D", ~o"2015") == ["2015-07-17"]
    end

    test "30 Safar in a 29-day Safar rolls to 1 Rabi al-awwal" do
      # Iran encodes an end-of-Safar observance as "30 Safar"; Safar 1437 has 29
      # days, so it rolls to 1 Rabi al-awwal.
      rule = read!("30 Safar")

      assert {:ok, [interval]} = materialise(rule, ~o"2015")
      assert Tempo.Interval.from(interval) == ~o"1437Y3M1D[u-ca=islamic-umalqura]"
      assert gregorian_dates("30 Safar", ~o"2015") == ["2015-12-12"]
    end

    test "a valid day is unaffected — 1 Muharram is unchanged" do
      # The rollover path only moves out-of-range days; a valid day resolves
      # exactly as the direct in-calendar mapping did.
      rule = read!("1 Muharram")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert Tempo.Interval.from(interval) == ~o"1447Y1M1D[u-ca=islamic-umalqura]"
    end
  end

  describe "Vietnamese lunisolar holidays" do
    test "Tết is the first day of the first lunar month" do
      # Vietnamese New Year 2025 is 29 January (a day before Chinese New Year's
      # 29th too, but the meridian can split them in other years).
      assert gregorian_dates("vietnamese 1-0-1", ~o"2025") == ["2025-01-29"]
    end

    test "a 12th-month holiday falls in the Gregorian year it lands in" do
      # Ông Táo (Kitchen Guardians, the 23rd of the 12th lunar month) belongs to
      # the Gregorian year it falls in — 22 January 2025, before Tết — not the
      # 12th month of the lunar year that begins in 2025.
      assert gregorian_dates("vietnamese 12-0-23", ~o"2025") == ["2025-01-22"]

      # Re-projects: a year later it is 10 February 2026.
      assert gregorian_dates("vietnamese 12-0-23", ~o"2026") == ["2026-02-10"]
    end

    test "a day-offset span starts before its anchor (Tết eve)" do
      # "1 day before vietnamese 1-0-1 P5D" is Tết eve, five days from the 28th.
      rule = read!("1 day before vietnamese 1-0-1 P5D")

      assert {:ok, [interval]} = materialise(rule, ~o"2025")
      assert gregorian_dates("1 day before vietnamese 1-0-1 P5D", ~o"2025") == ["2025-01-28"]

      # The span runs five days — 28 January through 1 February.
      {:ok, to} = Tempo.to_date(Tempo.Interval.to(interval))
      {:ok, to_iso} = Date.convert(to, Calendar.ISO)
      assert Date.to_iso8601(to_iso) == "2025-02-01"
    end

    test "a year the Vietnamese and Chinese calendars split lands on the Vietnamese day" do
      # Vietnam's meridian (UTC+7) starts some months a day — or, with a
      # different leap month, a month — before China's (UTC+8).
      assert gregorian_dates("vietnamese 1-0-1", ~o"2007") == ["2007-02-17"]
      assert gregorian_dates("chinese 01-0-01", ~o"2007") == ["2007-02-18"]
      assert gregorian_dates("vietnamese 1-0-1", ~o"1985") == ["1985-01-21"]
      assert gregorian_dates("vietnamese 3-0-10", ~o"2037") == ["2037-04-24"]
    end

    test "a Vietnamese date is a recurrence in the Vietnamese calendar" do
      # Calendrical.Vietnamese reports the CLDR type `:chinese`, which names the
      # Chinese calendar, so it is named by Calendrical's own identifier.
      rule = read!("vietnamese 1-0-1")
      recurrence = rule
      assert Tempo.to_iso8601!(recurrence) =~ "[u-ca=vietnamese]"

      {:ok, tet} = Tempo.to_interval(recurrence, within: ~o"2007")
      assert Tempo.relation(tet, ~o"2007-02-17") == :equals
    end
  end

  describe "inter-holiday conditionals (bridge / if-holiday)" do
    test "a bridge reads to a conditional member kept by the days either side" do
      rule = read!("09-22 if 09-21 and 09-23 is public holiday")

      assert %Tempo{form: {:when, base, [keep: condition]}} = rule
      assert Tempo.to_iso8601!(base) == "R/../P1Y/FL9M22DN"
      assert condition[:at] == [~o"P-1D", ~o"P1D"]
      assert condition[:falls_on] == %{type: :public}
    end

    test "a bridge is kept only when every condition date is a holiday of the type" do
      bridge = read!("09-22 if 09-21 and 09-23 is public holiday")
      flanked = public_days_with([~o"2026-09-21", ~o"2026-09-23"], bridge)
      unflanked = public_days_with([~o"2026-09-21"], bridge)

      # Both flanks present — the day stays; a missing flank — it is dropped.
      assert days_in_2026(flanked) == [21, 22, 23]
      assert days_in_2026(unflanked) == [21]
    end

    test "Japan's Citizens' Holiday bridges 22 September only when 21 and 23 are holidays" do
      # 2026: Respect-for-the-Aged Day (the 21st, 3rd Monday) and the Autumnal
      # Equinox (the 23rd) flank the 22nd, so the Citizens' Holiday falls between
      # them — date-holidays' bridge.
      {:ok, holidays_2026} = holidays_in(:JP, ~o"2026")
      assert ~o"2026Y9M22D" in dates_of(holidays_2026, "Citizens’ Holiday")

      # 2025: Respect-for-the-Aged Day is the 15th, so the 22nd is not flanked
      # and the bridge does not occur.
      {:ok, holidays_2025} = holidays_in(:JP, ~o"2025")
      assert dates_of(holidays_2025, "Citizens’ Holiday") == []
    end

    test "Glarus moves its Thursday off Maundy Thursday to the next Thursday" do
      # date-holidays names Näfelser Fahrt in German and French only, so an
      # English reader sees it in Glarus' own language.
      name = "Näfelser Fahrt"

      {:ok, holidays_2026} = holidays_in(:CH, ~o"2026", subdivision: "GL")
      assert ~o"2026Y4M2D" in dates_of(holidays_2026, "Maundy Thursday")
      assert dates_of(holidays_2026, name) == [~o"2026Y4M9D"]

      {:ok, holidays_2023} = holidays_in(:CH, ~o"2023", subdivision: "GL")
      assert dates_of(holidays_2023, name) == [~o"2023Y4M13D"]

      {:ok, holidays_2025} = holidays_in(:CH, ~o"2025", subdivision: "GL")
      assert dates_of(holidays_2025, name) == [~o"2025Y4M3D"]
    end

    test "Otago's anniversary day moves off Easter Monday to the next Monday" do
      {:ok, holidays_2008} = holidays_in(:NZ, ~o"2008", subdivision: "OTA")
      assert ~o"2008Y3M24D" in dates_of(holidays_2008, "Easter Monday")
      assert dates_of(holidays_2008, "Provincial anniversary day") == [~o"2008Y3M31D"]

      {:ok, holidays_2026} = holidays_in(:NZ, ~o"2026", subdivision: "OTA")
      assert dates_of(holidays_2026, "Provincial anniversary day") == [~o"2026Y3M23D"]
    end

    test "an if-holiday move is read alongside earlier substitution clauses" do
      rule =
        read!(
          "03-23 if Tuesday,Wednesday,Thursday then previous Monday if Friday,Saturday,Sunday then next Monday if is public holiday then next Monday"
        )

      # The date on the Monday it keeps and its two observed days, moved off a
      # public holiday as one member.
      assert %Tempo{form: {:when, observed, [move: move]}} = rule
      assert length(RecurrenceSet.members(observed)) == 3
      assert move[:falls_on] == %{type: :public}
    end

    test "an if-holiday occurrence moves when it coincides and stays when it does not" do
      # A fixed 15 June (a Monday in 2026) with a "next monday" if-holiday move:
      # on another public holiday, a Monday moving to "next monday" steps a
      # whole week, to the 22nd; on none, it stays.
      move = read!("06-15 if is public holiday then next monday")

      assert days_in_2026(public_days_with([~o"2026-06-15"], move)) == [15, 22]
      assert days_in_2026(public_days_with([], move)) == [15]
    end

    test "a plain rule is no conditional" do
      refute match?(%Tempo{form: {:when, _base, _conditions}}, read!("12-25"))
    end
  end

  describe "locale and subdivision resolution" do
    test "a locale with a subdivision loads the state's holidays" do
      {:ok, national} = Holidays.holidays(territory: :US)
      {:ok, california} = Holidays.holidays(locale: "en-US-u-sd-usca")

      refute "Presidents’ Day" in member_names(national)
      assert "Presidents’ Day" in member_names(california)
    end

    test "the subdivision option selects a state — NSW carries King's Birthday" do
      {:ok, nsw} = holidays_in(:AU, ~o"2026", subdivision: "NSW")
      assert "King’s Birthday" in occurrence_names(nsw)
      assert Tempo.metadata(nsw) == %{territory: "AU", subdivision: "NSW", dates: :substitute}
    end

    test "a subdivision is found at whichever level the data holds it" do
      for {territory, code, subdivision} <- [
            {:GB, "ENG", "ENG"},
            {:GB, "gb-eng", "ENG"},
            {:GB, :eng, "ENG"},
            {:US, "LA", "LA"},
            {:US, "CA-LA", "CA-LA"},
            {:DE, "A", "BY-A"},
            {:NZ, "timaru", "CAN-TIMARU"},
            {:NZ, "CAN-Timaru", "CAN-TIMARU"}
          ] do
        {:ok, holidays} = Holidays.holidays(territory: territory, subdivision: code)

        assert Tempo.metadata(holidays) ==
                 %{
                   territory: Atom.to_string(territory),
                   subdivision: subdivision,
                   dates: :substitute
                 }
      end
    end

    test "England's holidays are England's, not the United Kingdom's" do
      {:ok, england} = holidays_in(:GB, ~o"2026", subdivision: "ENG")
      {:ok, scotland} = holidays_in(:GB, ~o"2026", subdivision: "SCT")

      refute "St Andrew’s Day" in occurrence_names(england)
      assert "St Andrew’s Day" in occurrence_names(scotland)
    end

    test "an unknown subdivision is an error, not the country's holidays" do
      for code <- ["ZZ", "", :"", "CA-ZZ", %{}, 12] do
        assert {:error, {:unknown_subdivision, ^code}} =
                 Holidays.holidays(territory: :US, subdivision: code)
      end
    end

    test "a region code two states share is ambiguous; its path names it" do
      assert {:error, {:ambiguous_subdivision, "CH"}} =
               Holidays.holidays(territory: :CL, subdivision: "CH")

      assert {:ok, _holidays} = Holidays.holidays(territory: :CL, subdivision: "NU-CH")
    end

    test "an option holidays/1 does not take is an error" do
      assert {:error, {:invalid_option, :division}} =
               Holidays.holidays(territory: :GB, division: "ENG")

      assert {:error, {:invalid_option, :day_start}} =
               Holidays.holidays(territory: :SA, day_start: :sunset)

      assert {:error, {:invalid_option, :not_options}} = Holidays.holidays(:not_options)
    end
  end
end
