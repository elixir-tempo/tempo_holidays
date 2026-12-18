defmodule Tempo.Holidays.ConformanceTest do
  # Holds `Tempo.Holidays.holidays/1` to date-holidays' own output: for each
  # territory and year of its fixtures, the days our occurrences of each rule
  # start on must hold the fixture's dates for that rule and lie among the
  # fixture's dates that year (see `Tempo.Holidays.Conformance`), and on each
  # day we must give no more holidays than the fixture lists. The gate is zero
  # unsupported and zero mismatched rules, and no extra day of an unexplained
  # kind, across the whole corpus.
  #
  # One bucket holds *accepted* non-defects, excluded from the gate:
  #
  #   * `divergent` — the Islamic holidays where Tempo is more correct than
  #     date-holidays, whose moment-hijri table differs from KACST's official
  #     Umm al-Qura months, which Calendrical uses, and which drops a year's
  #     other occurrence of a holiday when its data moves one; a rule a region's data removes with
  #     `false` which its fixture lists all the same (Timaru, Buller: their
  #     fixtures give the state's holidays, not the region's); and a fixture
  #     for a subdivision the data does not define (Mauritius' districts),
  #     generated from an older release. Excluded from `mismatched`.

  use ExUnit.Case, async: false

  alias Tempo.Holidays.{Conformance, Fixtures}

  @moduletag :conformance
  # The full corpus is ~171k rule-checks, run a fixture to a task across
  # the schedulers (about 4 s on ten cores); this is an opt-in exhaustive
  # test, so let it run to completion.
  @moduletag timeout: :infinity

  test "our computed dates match date-holidays across the full corpus" do
    stats = Conformance.run(Fixtures.all())
    IO.puts("\n" <> Conformance.summary(stats))

    unsupported = stats.unsupported |> Map.values() |> Enum.sum()
    mismatched = stats.mismatched |> Map.values() |> Enum.sum()

    assert mismatched == 0,
           "#{mismatched} rules compute the wrong dates: #{inspect(stats.mismatched)}"

    assert unsupported == 0,
           "#{unsupported} rules are not yet supported: #{inspect(stats.unsupported)}"

    unexplained = Conformance.unexplained_extra(stats)

    assert map_size(unexplained) == 0,
           "we give days date-holidays does not: #{inspect(unexplained)}, samples #{inspect(stats.samples)}"
  end
end
