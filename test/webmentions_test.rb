require "minitest/autorun"
require "minitest/reporters"
require "json"
require "ostruct"
require "time"

Minitest::Reporters.use! Minitest::Reporters::SpecReporter.new

# ---------------------------------------------------------------------------
# Minimal Jekyll stubs so we can load the library without a real Jekyll env
# ---------------------------------------------------------------------------
unless defined?(Jekyll)
  module Jekyll
    module_function

    def logger
      @logger ||= begin
        l = Object.new
        def l.info(prog, msg = nil); end
        def l.warn(prog, msg = nil); end
        def l.error(prog, msg = nil); end
        l
      end
    end

    class Generator
      def self.safe(_); end
      def self.priority(_); end
    end
  end

  module Liquid
    class Tag
      def initialize(tag_name, markup, tokens); end
    end

    class Template
      def self.register_tag(name, klass); end
    end
  end
end

require_relative "../lib/jekyll-webmentions-static/version"
require_relative "../lib/jekyll-webmentions-static/fetcher"
require_relative "../lib/jekyll/webmentions_generator"
require_relative "../lib/jekyll/webmentions_tag"

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------
SAMPLE_ITEMS = [
  {
    "type"       => "like-of",
    "wm-id"      => 1,
    "wm-target"  => "https://example.com/post-a/",
    "url"        => "https://twitter.com/alice/status/1",
    "author"     => { "name" => "Alice", "photo" => "https://example.com/alice.jpg", "url" => "https://alice.example" },
    "published"  => "2024-01-15T12:00:00Z"
  },
  {
    "type"       => "in-reply-to",
    "wm-id"      => 2,
    "wm-target"  => "https://example.com/post-a/",
    "url"        => "https://bob.example/note/1",
    "author"     => { "name" => "Bob", "photo" => nil, "url" => "https://bob.example" },
    "published"  => "2024-01-16T09:30:00Z",
    "content"    => { "text" => "Great post!", "html" => "<p>Great post!</p>" }
  },
  {
    "type"       => "repost-of",
    "wm-id"      => 3,
    "wm-target"  => "https://example.com/post-b/",
    "url"        => "https://carol.example/repost/1",
    "author"     => { "name" => "Carol", "photo" => "https://example.com/carol.jpg", "url" => "https://carol.example" },
    "published"  => "2024-01-17T14:00:00Z"
  }
].freeze

# ---------------------------------------------------------------------------
# Fetcher unit tests (no real HTTP)
# ---------------------------------------------------------------------------
class FetcherGroupingTest < Minitest::Test
  def setup
    @fetcher = Jekyll::WebmentionsStatic::Fetcher.new(
      token:       "fake-token",
      domain:      "example.com",
      site_source: Dir.pwd,
      cache:       false
    )
  end

  # Access private method for unit testing grouping logic
  def group(items)
    @fetcher.send(:group_by_target, items)
  end

  def test_version_is_defined
    refute_nil Jekyll::WebmentionsStatic::VERSION
    assert_match(/\A\d+\.\d+\.\d+\z/, Jekyll::WebmentionsStatic::VERSION)
  end

  def test_groups_items_by_wm_target
    result = group(SAMPLE_ITEMS)
    assert_equal 2, result.keys.length
    assert_includes result.keys, "https://example.com/post-a/"
    assert_includes result.keys, "https://example.com/post-b/"
  end

  def test_multiple_items_same_target_grouped_into_array
    result = group(SAMPLE_ITEMS)
    assert_equal 2, result["https://example.com/post-a/"].length
  end

  def test_single_item_still_wrapped_in_array
    result = group(SAMPLE_ITEMS)
    assert_equal 1, result["https://example.com/post-b/"].length
    assert_instance_of Array, result["https://example.com/post-b/"]
  end

  def test_different_targets_produce_separate_keys
    items = [
      { "wm-target" => "https://example.com/a/", "type" => "like-of" },
      { "wm-target" => "https://example.com/b/", "type" => "like-of" },
      { "wm-target" => "https://example.com/c/", "type" => "like-of" }
    ]
    result = group(items)
    assert_equal 3, result.keys.length
  end

  def test_empty_items_returns_empty_hash
    result = group([])
    assert_equal({}, result)
  end

  def test_nil_wm_target_is_skipped
    items = [{ "type" => "like-of", "wm-target" => nil }]
    result = group(items)
    assert_equal({}, result)
  end

  def test_missing_wm_target_key_is_skipped
    items = [{ "type" => "like-of" }]
    result = group(items)
    assert_equal({}, result)
  end

  def test_blank_wm_target_is_skipped
    items = [{ "type" => "like-of", "wm-target" => "   " }]
    result = group(items)
    assert_equal({}, result)
  end

  def test_preserves_item_data
    result = group(SAMPLE_ITEMS)
    first = result["https://example.com/post-a/"].find { |m| m["type"] == "like-of" }
    assert_equal "Alice", first.dig("author", "name")
    assert_equal 1, first["wm-id"]
  end

  def test_items_with_valid_and_invalid_targets_mixed
    items = [
      { "wm-target" => "https://example.com/valid/", "type" => "like-of" },
      { "wm-target" => nil, "type" => "like-of" },
      { "wm-target" => "https://example.com/valid/", "type" => "repost-of" }
    ]
    result = group(items)
    assert_equal 1, result.keys.length
    assert_equal 2, result["https://example.com/valid/"].length
  end
end

# ---------------------------------------------------------------------------
# Fetcher HTTP / caching tests (stub Net::HTTP)
# ---------------------------------------------------------------------------
class FetcherHTTPTest < Minitest::Test
  def make_fetcher(cache: false, site_source: Dir.pwd)
    Jekyll::WebmentionsStatic::Fetcher.new(
      token:       "test-token",
      domain:      "example.com",
      site_source: site_source,
      cache:       cache,
      cache_ttl:   3600
    )
  end

  def stub_http_success(items)
    body = JSON.generate({ "items" => items })
    response = Net::HTTPSuccess.new("1.1", "200", "OK")
    response.define_singleton_method(:body) { body }
    Net::HTTP.stub(:get_response, response) { yield }
  end

  def stub_http_error(code = "500")
    response = Net::HTTPServerError.new("1.1", code, "Error")
    Net::HTTP.stub(:get_response, response) { yield }
  end

  def test_fetch_returns_grouped_hash_on_success
    fetcher = make_fetcher
    stub_http_success(SAMPLE_ITEMS) do
      result = fetcher.fetch_and_group
      assert_instance_of Hash, result
      assert result.key?("https://example.com/post-a/")
    end
  end

  def test_http_error_returns_empty_hash
    fetcher = make_fetcher
    stub_http_error do
      result = fetcher.fetch_and_group
      assert_equal({}, result)
    end
  end

  def test_network_exception_returns_empty_hash
    fetcher = make_fetcher
    Net::HTTP.stub(:get_response, ->(_) { raise SocketError, "failed to connect" }) do
      result = fetcher.fetch_and_group
      assert_equal({}, result)
    end
  end
end

# ---------------------------------------------------------------------------
# Generator tests (stubbed fetcher)
# ---------------------------------------------------------------------------

# Minimal site/post stubs
class FakeSite
  attr_accessor :data, :config, :source, :posts

  def initialize(config = {})
    @data   = {}
    @config = { "url" => "https://example.com" }.merge(config)
    @source = Dir.pwd
    @posts  = FakePosts.new([])
  end
end

class FakePosts
  attr_accessor :docs

  def initialize(docs)
    @docs = docs
  end
end

class FakePost
  attr_accessor :url, :data

  def initialize(url)
    @url  = url
    @data = {}
  end
end

class GeneratorTest < Minitest::Test
  def generator
    Jekyll::WebmentionsGenerator.new
  end

  def site_with_token(token_in_config: nil, url: "https://example.com")
    cfg = { "url" => url }
    cfg["webmentions"] = { "token" => token_in_config } if token_in_config
    FakeSite.new(cfg)
  end

  def stub_fetcher(grouped)
    fake = Object.new
    fake.define_singleton_method(:fetch_and_group) { grouped }
    Jekyll::WebmentionsStatic::Fetcher.stub(:new, fake) { yield }
  end

  def with_env_token(token)
    old = ENV["WEBMENTION_TOKEN"]
    ENV["WEBMENTION_TOKEN"] = token
    yield
  ensure
    ENV["WEBMENTION_TOKEN"] = old
  end

  def test_skips_when_no_token
    site = site_with_token
    ENV.delete("WEBMENTION_TOKEN")
    generator.generate(site)
    assert_nil site.data["webmentions"]
  end

  def test_sets_site_data_webmentions_from_env_token
    site = site_with_token
    mentions = { "https://example.com/post-a/" => SAMPLE_ITEMS.first(2) }
    with_env_token("env-token") do
      stub_fetcher(mentions) do
        generator.generate(site)
      end
    end
    assert_equal mentions, site.data["webmentions"]
  end

  def test_config_token_used_when_no_env_token
    site = site_with_token(token_in_config: "cfg-token")
    mentions = { "https://example.com/post-a/" => SAMPLE_ITEMS.first(1) }
    ENV.delete("WEBMENTION_TOKEN")
    stub_fetcher(mentions) do
      generator.generate(site)
    end
    assert_equal mentions, site.data["webmentions"]
  end

  def test_env_token_takes_precedence_over_config
    # Both set — generator should use env; we just verify it proceeds without error
    site = site_with_token(token_in_config: "cfg-token")
    mentions = {}
    with_env_token("env-token") do
      stub_fetcher(mentions) do
        generator.generate(site)
      end
    end
    refute_nil site.data["webmentions"]
  end

  def test_injects_webmentions_into_matching_posts
    post = FakePost.new("/post-a/")
    site = site_with_token(token_in_config: "tok")
    site.posts = FakePosts.new([post])
    mentions = { "https://example.com/post-a/" => SAMPLE_ITEMS.first(2) }
    ENV.delete("WEBMENTION_TOKEN")
    stub_fetcher(mentions) do
      generator.generate(site)
    end
    assert_equal SAMPLE_ITEMS.first(2), post.data["webmentions"]
  end

  def test_non_matching_posts_have_no_webmentions
    post = FakePost.new("/other-post/")
    site = site_with_token(token_in_config: "tok")
    site.posts = FakePosts.new([post])
    mentions = { "https://example.com/post-a/" => SAMPLE_ITEMS.first(2) }
    ENV.delete("WEBMENTION_TOKEN")
    stub_fetcher(mentions) do
      generator.generate(site)
    end
    assert_nil post.data["webmentions"]
  end

  def test_skips_when_site_url_blank
    cfg = { "webmentions" => { "token" => "tok" } }
    site = FakeSite.new(cfg.merge("url" => ""))
    ENV.delete("WEBMENTION_TOKEN")
    generator.generate(site)
    assert_nil site.data["webmentions"]
  end

  def test_empty_webmentions_sets_empty_hash
    site = site_with_token(token_in_config: "tok")
    ENV.delete("WEBMENTION_TOKEN")
    stub_fetcher({}) do
      generator.generate(site)
    end
    assert_equal({}, site.data["webmentions"])
  end
end
