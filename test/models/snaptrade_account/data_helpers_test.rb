# frozen_string_literal: true

require "test_helper"

class SnaptradeAccount::DataHelpersTest < ActiveSupport::TestCase
  class TestHelper
    include SnaptradeAccount::DataHelpers

    public :parse_decimal, :parse_date, :resolve_security, :extract_currency,
           :extract_security_name, :extract_exchange, :extract_country_code,
           :contract_multiplier
  end

  setup do
    @helper = TestHelper.new
  end

  # ==========================================================================
  # extract_security_name tests
  # ==========================================================================

  test "extract_security_name formats option contract with full details" do
    symbol_data = {
      option_type: "CALL",
      strike_price: 51.0,
      expiration_date: "2026-02-20",
      underlying_symbol: { symbol: "TQQQ" }
    }
    result = @helper.extract_security_name(symbol_data, "TQQQ  260220C00051000")
    assert_equal "TQQQ $51 CALL (2026-02-20)", result
  end

  test "extract_security_name formats option contract with fractional strike" do
    symbol_data = {
      option_type: "CALL",
      strike_price: 51.5,
      expiration_date: "2026-02-13",
      underlying_symbol: { symbol: "TQQQ" }
    }
    result = @helper.extract_security_name(symbol_data, "TQQQ  260213C00051500")
    assert_equal "TQQQ $51.5 CALL (2026-02-13)", result
  end

  test "extract_security_name formats ISO timestamp expiration as YYYY-MM-DD" do
    symbol_data = {
      option_type: "CALL",
      strike_price: 51.0,
      expiration_date: "2026-02-20T00:00:00Z",
      underlying_symbol: { symbol: "TQQQ" }
    }
    result = @helper.extract_security_name(symbol_data, "TQQQ  260220C00051000")
    assert_equal "TQQQ $51 CALL (2026-02-20)", result
  end

  test "extract_security_name titleizes all-caps company descriptions" do
    result = @helper.extract_security_name({ description: "APPLE INC" }, "AAPL")
    assert_equal "Apple Inc", result

    result = @helper.extract_security_name({ description: "MICROSOFT CORP" }, "MSFT")
    assert_equal "Microsoft Corp", result
  end

  test "extract_security_name preserves ticker without titleize when description is blank" do
    # Ticker longer than 4 chars should NOT be titleized to 'Googl' or 'Btcusd'
    result = @helper.extract_security_name({}, "GOOGL")
    assert_equal "GOOGL", result

    result = @helper.extract_security_name({ description: "" }, "BTCUSD")
    assert_equal "BTCUSD", result
  end

  test "extract_security_name preserves ticker without titleize when description is generic type" do
    assert_equal "IBM", @helper.extract_security_name({ description: "COMMON STOCK" }, "IBM")
    assert_equal "GOOGL", @helper.extract_security_name({ description: "Common Stock" }, "GOOGL")
    assert_equal "BTCUSD", @helper.extract_security_name({ description: "CRYPTOCURRENCY" }, "BTCUSD")
    assert_equal "SPY", @helper.extract_security_name({ description: "ETF" }, "SPY")
    assert_equal "VFIAX", @helper.extract_security_name({ description: "MUTUAL FUND" }, "VFIAX")
  end

  test "extract_security_name preserves raw OCC option ticker without titleize" do
    result = @helper.extract_security_name({}, "TQQQ  260220C00051000")
    assert_equal "TQQQ  260220C00051000", result
  end

  # ==========================================================================
  # extract_exchange tests
  # ==========================================================================

  test "extract_exchange returns string exchange directly" do
    assert_equal "NASDAQ", @helper.extract_exchange({ exchange: "NASDAQ" })
  end

  test "extract_exchange returns mic_code from hash exchange" do
    assert_equal "XNAS", @helper.extract_exchange({ exchange: { mic_code: "XNAS" } })
  end

  test "extract_exchange falls back to underlying_symbol exchange" do
    symbol_data = {
      underlying_symbol: {
        exchange: { mic_code: "XNYS" }
      }
    }
    assert_equal "XNYS", @helper.extract_exchange(symbol_data)
  end

  # ==========================================================================
  # extract_country_code tests
  # ==========================================================================

  test "extract_country_code derives country from currency code" do
    assert_equal "US", @helper.extract_country_code({ currency: "USD" })
    assert_equal "CA", @helper.extract_country_code({ currency: "CAD" })
    assert_equal "GB", @helper.extract_country_code({ currency: "GBP" })
  end

  test "extract_country_code falls back to underlying_symbol currency" do
    symbol_data = {
      underlying_symbol: {
        currency: { code: "USD" }
      }
    }
    assert_equal "US", @helper.extract_country_code(symbol_data)
  end

  test "extract_security_name formats option contract when underlying_symbol is a bare string" do
    symbol_data = {
      option_type: "CALL",
      strike_price: 51.0,
      expiration_date: "2026-02-20",
      underlying_symbol: "TQQQ"
    }
    result = @helper.extract_security_name(symbol_data, "TQQQ  260220C00051000")
    assert_equal "TQQQ $51 CALL (2026-02-20)", result
  end

  test "extract_security_name handles malformed non-hash non-string underlying_symbol gracefully" do
    symbol_data = {
      option_type: "CALL",
      strike_price: 51.0,
      expiration_date: "2026-02-20",
      underlying_symbol: 12345
    }
    result = @helper.extract_security_name(symbol_data, "TQQQ  260220C00051000")
    assert_equal "TQQQ  260220C00051000", result
  end

  test "extract_exchange handles bare string and malformed underlying_symbol without error" do
    assert_nil @helper.extract_exchange({ underlying_symbol: "TQQQ" })
    assert_nil @helper.extract_exchange({ underlying_symbol: [ "invalid" ] })
    assert_nil @helper.extract_exchange({ underlying_symbol: 123 })
  end

  test "extract_country_code handles bare string and malformed underlying_symbol without error" do
    assert_nil @helper.extract_country_code({ underlying_symbol: "TQQQ" })
    assert_nil @helper.extract_country_code({ underlying_symbol: [ "invalid" ] })
    assert_nil @helper.extract_country_code({ underlying_symbol: 123 })
  end

  # ==========================================================================
  # contract_multiplier tests
  # ==========================================================================

  test "contract_multiplier returns 1 for non-option securities and malformed input" do
    assert_equal 1, @helper.contract_multiplier({ symbol: "AAPL", description: "Apple Inc." })
    assert_equal 1, @helper.contract_multiplier({})
    assert_equal 1, @helper.contract_multiplier(nil)
    assert_equal 1, @helper.contract_multiplier("invalid")
  end

  test "contract_multiplier returns 100 for standard option contracts" do
    assert_equal 100, @helper.contract_multiplier({ option_type: "CALL", is_mini_option: false })
    assert_equal 100, @helper.contract_multiplier({ "option_type" => "PUT" })
    assert_equal 100, @helper.contract_multiplier({}, { ticker: "TQQQ  260220C00051000" })
  end

  test "contract_multiplier returns 10 for mini option contracts" do
    assert_equal 10, @helper.contract_multiplier({ option_type: "CALL", is_mini_option: true })
    assert_equal 10, @helper.contract_multiplier({ "is_mini_option" => "true" })
    assert_equal 10, @helper.contract_multiplier({}, { "ticker" => "AAPL7 260116C00200000", "is_mini_option" => true })
  end
end

class SnaptradeAccount::DataHelpersResolveSecurityTest < ActiveSupport::TestCase
  class SiblingHelper
    include SnaptradeAccount::DataHelpers

    attr_reader :account

    def initialize(provider_tickers, account: Object.new)
      @provider_tickers = provider_tickers
      @account = account
    end

    public :resolve_security, :security_from_provider_sibling, :unique_ticker_match, :ticker_key

    private

      def provider_holding_tickers
        @provider_tickers
      end
  end

  setup do
    @helper = SiblingHelper.new([])
  end

  test "ticker_key ignores an exchange suffix" do
    assert_equal "EMAAR", @helper.ticker_key("EMAAR.XDFM")
    assert_equal "EMAAR", @helper.ticker_key("EMAAR")
  end

  test "ticker_key collapses Hong Kong zero padding" do
    assert_equal @helper.ticker_key("823.HK"), @helper.ticker_key("0823.HK")
  end

  test "ticker_key keeps different instruments apart" do
    refute_equal @helper.ticker_key("EMAAR"), @helper.ticker_key("EMAARX")
  end

  test "unique_ticker_match returns the single ticker sharing the normalized key" do
    assert_equal "EMAAR.XDFM", @helper.unique_ticker_match("EMAAR", [ "EMAAR.XDFM", "ENBD.DUBAI" ])
    assert_equal "823.HK", @helper.unique_ticker_match("0823.HK", [ "823.HK", "700.HK" ])
  end

  test "unique_ticker_match returns nil when no candidate matches" do
    assert_nil @helper.unique_ticker_match("EMAAR", [ "ENBD.DUBAI" ])
    assert_nil @helper.unique_ticker_match("EMAAR", [])
  end

  test "unique_ticker_match returns nil when two candidates are ambiguous" do
    assert_nil @helper.unique_ticker_match("EMAAR", [ "EMAAR.XDFM", "EMAAR.AE" ])
  end

  test "resolve_security reuses the provider-holding spelling instead of creating a second security" do
    helper = SiblingHelper.new([ "EMAAR.XDFM" ])
    looked_up = []
    sibling = Security.new(ticker: "EMAAR.XDFM")

    find_by = ->(*args, **kwargs) do
      ticker = kwargs[:ticker] || args.first[:ticker]
      looked_up << ticker
      ticker == "EMAAR" ? nil : sibling
    end

    Security.stub(:find_by, find_by) do
      assert_same sibling, helper.resolve_security("emaar", { "description" => "Emaar Properties" })
    end

    assert_equal [ "EMAAR", "EMAAR.XDFM" ], looked_up
  end

  test "resolve_security still finds an exact ticker without consulting siblings" do
    helper = SiblingHelper.new([ "EMAAR.XDFM" ])
    looked_up = []
    exact = Security.new(ticker: "EMAAR", name: "Emaar Properties")

    find_by = ->(*args, **kwargs) do
      looked_up << (kwargs[:ticker] || args.first[:ticker])
      exact
    end

    Security.stub(:find_by, find_by) do
      assert_same exact, helper.resolve_security("EMAAR", {})
    end

    assert_equal [ "EMAAR" ], looked_up
  end

  test "resolve_security creates a new security when the sibling match is ambiguous" do
    helper = SiblingHelper.new([ "EMAAR.XDFM", "EMAAR.AE" ])
    created = []

    Security.stub(:find_by, nil) do
      Security.stub(:create!, ->(*args, **kwargs) { attrs = kwargs.presence || args.first; created << attrs; attrs }) do
        helper.resolve_security("EMAAR", {})
      end
    end

    assert_equal 1, created.size
    assert_equal "EMAAR", created.first[:ticker]
  end
end
