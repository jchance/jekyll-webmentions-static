require_relative "test_helper"

class FetcherApiTest < Minitest::Test
  TOKEN = "s3cr3t-token-value".freeze

  def setup
    @dir = Dir.mktmpdir("wm-test")
  end

  def teardown
    FileUtils.remove_entry(@dir)
  end

  def fetcher(cache: false, ttl: 3600, domain: "example.com")
    Jekyll::WebmentionsStatic::Fetcher.new(
      token: TOKEN, domain: domain, site_source: @dir, cache: cache, cache_ttl: ttl
    )
  end

  def run_fetch(responses, **opts)
    http = FakeHTTP.new(responses)
    logger = CaptureLogger.new
    result = nil
    with_logger(logger) do
      Net::HTTP.stub(:start, http.install) { result = fetcher(**opts).fetch_and_group }
    end
    [result, http, logger]
  end

  def children
    @children ||= load_fixture("mentions_jf2.json")["children"]
  end

  def cache_path
    File.join(@dir, "_webmentions_cache.json")
  end

  # 1. jf2 shape ------------------------------------------------------------
  def test_reads_children_from_a_real_jf2_feed
    data = load_fixture("mentions_jf2.json")
    assert_equal "feed", data["type"]
    assert_nil data["items"]
    data["paging"]["total-pages"] = 1 # the fixture is one page of a larger real feed
    feed = FakeHTTP.json_response(data)
    result, = run_fetch([feed])
    assert_equal ["https://indieweb.org/"], result.keys
    assert_equal 5, result["https://indieweb.org/"].length
  end

  def test_items_key_still_works_as_fallback
    resp = FakeHTTP.json_response({ "items" => children.first(2) })
    result, = run_fetch([resp])
    assert_equal 2, result["https://indieweb.org/"].length
  end

  # 4. token ----------------------------------------------------------------
  def test_token_is_sent_as_bearer_header_not_in_url
    _, http, logger = run_fetch([FakeHTTP.feed(children.first(1))])
    req = http.requests.first
    assert_equal "Bearer #{TOKEN}", req["Authorization"]
    refute_includes req.uri.to_s, TOKEN
    refute_includes req.uri.query.to_s, "token"
    refute_includes logger.text, TOKEN
  end

  def test_token_is_not_logged_on_failure
    _, _, logger = run_fetch([FakeHTTP.json_response({}, code: "403", klass: Net::HTTPForbidden)])
    refute_includes logger.text, TOKEN
  end

  def test_domain_is_sent_as_given
    _, http, = run_fetch([FakeHTTP.feed([])])
    assert_equal "example.com", FakeHTTP.query(http.requests.first)["domain"]
  end

  # 5. pagination -----------------------------------------------------------
  def test_does_not_request_per_page_500
    _, http, = run_fetch([FakeHTTP.feed([])])
    assert_equal "100", FakeHTTP.query(http.requests.first)["per-page"]
    assert_equal "0", FakeHTTP.query(http.requests.first)["page"]
  end

  def test_pages_until_total_pages_reached
    full = Array.new(100) { |i| { "wm-id" => i, "wm-target" => "https://example.com/a/" } }
    r1 = FakeHTTP.feed(full, page: 0, total_pages: 2)
    r2 = FakeHTTP.feed(full.first(10), page: 1, total_pages: 2)
    result, http, = run_fetch([r1, r2])
    assert_equal %w[0 1], http.requests.map { |r| FakeHTTP.query(r)["page"] }
    assert_equal 110, result["https://example.com/a/"].length
  end

  def test_pages_until_short_page_when_no_paging_info
    full = Array.new(100) { |i| { "wm-id" => i, "wm-target" => "https://example.com/a/" } }
    r1 = FakeHTTP.feed(full)
    r2 = FakeHTTP.feed(full.first(3), page: 1)
    result, http, = run_fetch([r1, r2])
    assert_equal 2, http.requests.length
    assert_equal 103, result["https://example.com/a/"].length
  end

  def test_stops_on_empty_page
    full = Array.new(100) { |i| { "wm-id" => i, "wm-target" => "https://example.com/a/" } }
    _, http, = run_fetch([FakeHTTP.feed(full), FakeHTTP.feed([], page: 1)])
    assert_equal 2, http.requests.length
  end

  def test_safety_cap_stops_runaway_paging
    full = Array.new(100) { |i| { "wm-id" => i, "wm-target" => "https://example.com/a/" } }
    cap = Jekyll::WebmentionsStatic::Fetcher::MAX_PAGES
    responses = Array.new(cap + 5) { |i| FakeHTTP.feed(full, page: i, total_pages: 999_999) }
    _, http, logger = run_fetch(responses)
    assert_equal cap, http.requests.length
    assert logger.warnings.any? { |w| w =~ /page limit|truncat/i }
  end

  # 6. failure handling -----------------------------------------------------
  def test_uses_timeouts_with_net_http_start
    _, http, = run_fetch([FakeHTTP.feed([])])
    host, port, opts = http.start_args
    assert_equal "webmention.io", host
    assert_equal 443, port
    assert_equal true, opts[:use_ssl]
    assert_equal 10, opts[:open_timeout]
    assert_equal 10, opts[:read_timeout]
  end

  def test_http_error_returns_empty_hash
    result, = run_fetch([FakeHTTP.json_response({}, code: "500", klass: Net::HTTPServerError)])
    assert_equal({}, result)
  end

  def test_network_errors_never_raise
    [SocketError, Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNRESET, OpenSSL::SSL::SSLError,
     EOFError, Timeout::Error, IOError].each do |err|
      result, = run_fetch([err.new("boom")])
      assert_equal({}, result, "#{err} should yield an empty result")
    end
  end

  def test_malformed_json_never_raises
    result, = run_fetch([FakeHTTP.json_response("<html>nope")])
    assert_equal({}, result)
  end

  def test_unexpected_json_shape_never_raises
    result, = run_fetch([FakeHTTP.json_response([1, 2, 3])])
    assert_equal({}, result)
  end

  def test_falls_back_to_stale_cache_on_failure
    File.write(cache_path, JSON.generate("domain" => "example.com", "items" => children))
    old = Time.now - 10_000
    File.utime(old, old, cache_path)
    result, _, logger = run_fetch([SocketError.new("down")], cache: true, ttl: 60)
    assert_equal 5, result["https://indieweb.org/"].length
    assert_match(/stale cache/i, logger.text)
  end

  def test_falls_back_to_stale_cache_on_http_error
    File.write(cache_path, JSON.generate("domain" => "example.com", "items" => children))
    old = Time.now - 10_000
    File.utime(old, old, cache_path)
    result, = run_fetch([FakeHTTP.json_response({}, code: "503", klass: Net::HTTPServiceUnavailable)],
                        cache: true, ttl: 60)
    assert_equal 5, result["https://indieweb.org/"].length
  end

  def test_partial_paging_failure_does_not_overwrite_cache
    full = Array.new(100) { |i| { "wm-id" => i, "wm-target" => "https://example.com/a/" } }
    File.write(cache_path, JSON.generate("domain" => "example.com", "items" => children))
    old = Time.now - 10_000
    File.utime(old, old, cache_path)
    result, = run_fetch([FakeHTTP.feed(full, total_pages: 2), SocketError.new("x")], cache: true, ttl: 60)
    assert_equal ["https://indieweb.org/"], result.keys
    assert_equal 5, JSON.parse(File.read(cache_path))["items"].length
  end

  # caching + 9. domain-aware cache -----------------------------------------
  def test_fresh_cache_is_used_without_network
    File.write(cache_path, JSON.generate("domain" => "example.com", "items" => children))
    result, http, = run_fetch([], cache: true)
    assert_empty http.requests
    assert_equal 5, result["https://indieweb.org/"].length
  end

  def test_successful_fetch_writes_cache_with_domain
    run_fetch([FakeHTTP.feed(children)], cache: true)
    data = JSON.parse(File.read(cache_path))
    assert_equal "example.com", data["domain"]
    assert_equal 5, data["items"].length
    refute_includes File.read(cache_path), TOKEN
  end

  def test_cache_for_another_domain_is_ignored
    File.write(cache_path, JSON.generate("domain" => "other.org", "items" => children))
    result, http, = run_fetch([FakeHTTP.feed(children.first(1))], cache: true)
    assert_equal 1, http.requests.length
    assert_equal 1, result["https://indieweb.org/"].length
  end

  def test_cache_for_another_domain_is_not_used_as_stale_fallback
    File.write(cache_path, JSON.generate("domain" => "other.org", "items" => children))
    result, = run_fetch([SocketError.new("down")], cache: true)
    assert_equal({}, result)
  end

  def test_legacy_array_cache_is_ignored
    File.write(cache_path, JSON.generate(children))
    _, http, = run_fetch([FakeHTTP.feed(children.first(1))], cache: true)
    assert_equal 1, http.requests.length
  end

  def test_corrupt_cache_is_ignored
    File.write(cache_path, "{not json")
    result, http, = run_fetch([FakeHTTP.feed(children.first(1))], cache: true)
    assert_equal 1, http.requests.length
    assert_equal 1, result["https://indieweb.org/"].length
  end
end
