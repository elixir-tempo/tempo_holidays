defmodule Tempo.Holidays.BuildTest do
  use ExUnit.Case, async: true

  alias Tempo.Holidays.{Build, Data, DateHolidays}

  describe "holidays_from_bundle/3" do
    setup do
      bundle = %{
        "version" => "2026-09-20",
        "holidays" => %{
          "US" => %{
            "days" => %{
              "12-25" => %{"name" => %{"en" => "Christmas Day"}},
              "4th thursday in November" => %{"name" => %{"en" => "Thanksgiving Day"}},
              # a rule Tempo.DateRule does not read yet (`if equal`) — dropped
              "2nd sunday after 05-01 if equal easter 49 then 3rd sunday after 05-01" => %{
                "name" => %{"en" => "A moved Sunday"}
              },
              # date-holidays disables an inherited holiday with `false` — dropped
              "1st monday in May" => false
            }
          }
        }
      }

      %{bundle: bundle}
    end

    test "compiles a territory's supported holidays, skipping unsupported and disabled", %{
      bundle: bundle
    } do
      names =
        bundle
        |> Build.holidays_from_bundle("US", "en")
        |> Enum.map(& &1.name)
        |> Enum.sort()

      assert names == ["Christmas Day", "Thanksgiving Day"]
    end

    test "a territory the bundle does not carry yields none", %{bundle: bundle} do
      assert Build.holidays_from_bundle(bundle, "ZZ", "en") == []
    end

    test "a territory inherits another's holidays via `_days`, overriding by rule", %{
      bundle: bundle
    } do
      # `IX` inherits `US`, adds its own `07-04`, and removes the inherited
      # Thanksgiving with `false` — as Jersey inherits Great Britain.
      bundle =
        put_in(bundle, ["holidays", "IX"], %{
          "_days" => ["US"],
          "days" => %{
            "07-04" => %{"name" => %{"en" => "Founders' Day"}},
            "4th thursday in November" => false
          }
        })

      names =
        bundle
        |> Build.holidays_from_bundle("IX", "en")
        |> Enum.map(& &1.name)
        |> Enum.sort()

      # Inherited Christmas kept, Thanksgiving removed, own Founders' Day added.
      assert names == ["Christmas Day", "Founders' Day"]
    end
  end

  # The subdivisions of the built data, as date-holidays-parser's `getRules`
  # reads them: each level inherits what its `_days` names before its own
  # days, a country's top-level `regions` are its subdivisions, and one with
  # no days of its own has the level above's holidays.
  describe "subdivisions" do
    test "a state inherits the days its `_days` names" do
      # Saint Barthélemy is a state of France whose days are the territory BL's.
      {:ok, france} = Data.for_territory(:FR)
      {:ok, saint_barthelemy} = Data.for_territory(:FR, "BL")

      refute Enum.any?(france, &(&1.rule == "08-24"))
      assert Enum.any?(saint_barthelemy, &(&1.rule == "08-24" and &1.name == "Saint Barth"))
    end

    test "a region inherits the days its `_days` names" do
      # El Hierro, a region of the Canary Islands, has the days of IC's region EH.
      {:ok, el_hierro} = Data.for_territory(:ES, "CN-EH")
      assert Enum.any?(el_hierro, &(&1.rule == "09-24"))
    end

    test "a country's top-level regions are its subdivisions" do
      assert Data.subdivision(:AD, "07") == {:ok, "07"}
    end

    test "an entry under the level above's key is merged over that entry" do
      # Appenzell Innerrhoden's `12-26` only makes Boxing Day an observance:
      # it keeps the country's name.
      {:ok, appenzell} = Data.for_territory(:CH, "AI")
      boxing_day = Enum.find(appenzell, &(&1.rule == "12-26"))

      assert {boxing_day.name, boxing_day.type} == {"Boxing Day", :observance}
    end

    test "a holiday of a type date-holidays does not know is left out" do
      # Croatia's Day of the Croatian Parliament is written `observence`, and
      # Saint Barthélemy's Mardi Gras `Observance`.
      {:ok, croatia} = Data.for_territory(:HR)
      {:ok, saint_barthelemy} = Data.for_territory(:BL)

      refute Enum.any?(croatia, &(&1.rule == "10-08"))
      refute Enum.any?(saint_barthelemy, &(&1.rule == "easter -47"))
    end

    test "a region with no days of its own has its state's holidays" do
      assert Data.for_territory(:US, "LA-NO") ==
               Data.for_territory(:US, "LA")
    end
  end

  describe "solar-term calendar" do
    test "a built solar-term rule reads to its solar term" do
      bundle = %{
        "holidays" => %{
          "CX" => %{"days" => %{"chinese 5-01 solarterm" => %{"name" => %{"en" => "Qingming"}}}}
        }
      }

      [holiday] = Build.holidays_from_bundle(bundle, "CX", "en")
      assert holiday.rule == "chinese 5-01 solarterm"
      assert Tempo.to_iso8601!(Tempo.DateRule.parse!(holiday.rule)) == "R/../P1Y/FL(qingming)eN"
    end
  end

  describe "unread_rules/1" do
    test "lists a rule Tempo.DateRule does not read, at any level, and no read, disabled or unknown-type one" do
      bundle = %{
        "holidays" => %{
          "XX" => %{
            "days" => %{
              "12-25" => %{},
              "1st monday in May" => false,
              "easter -47" => %{"type" => "Observance"}
            },
            "states" => %{
              "A" => %{
                "days" => %{
                  "2nd sunday after 05-01 if equal easter 49 then 3rd sunday after 05-01" => %{}
                }
              }
            }
          }
        }
      }

      assert Build.unread_rules(bundle) == [
               "2nd sunday after 05-01 if equal easter 49 then 3rd sunday after 05-01"
             ]
    end

    test "reads each rule with its active, disable and enable dates, as the data is compiled" do
      # Mexico's Change of Federal Government in date-holidays 4.0.1: each
      # cadence has an `active` window, which a rule read alone does not see.
      days = %{
        "12-01 every 6 years since 1934" => %{"active" => [%{"to" => "2024-10-01"}]},
        "10-01 every 6 years since 2024" => %{"active" => [%{"from" => "2024-10-01"}]},
        "05-01" => %{"active" => [%{"from" => 2020}], "disable" => ["2021-05-01"]},
        # Read alone, but its window (from after it ends) leaves it no day.
        "12-25" => %{"active" => [%{"from" => 2025, "to" => 2020}]}
      }

      left_out =
        for {rule, meta} <- days, match?([], DateHolidays.compile_day(rule, meta, "en")), do: rule

      assert Build.unread_rules(%{"holidays" => %{"MX" => %{"days" => days}}}) ==
               Enum.sort(left_out)

      assert "12-25" in left_out
      refute "05-01" in left_out
    end
  end
end
