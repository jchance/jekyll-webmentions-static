$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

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
# Shared helpers
# ---------------------------------------------------------------------------
require "tmpdir"
require "net/http"

FIXTURE_DIR = File.expand_path("fixtures", __dir__)

def load_fixture(name)
  JSON.parse(File.read(File.join(FIXTURE_DIR, name), encoding: "UTF-8"))
end

# Collects log lines so tests can assert on (and against) what gets logged.
class CaptureLogger
  attr_reader :lines

  def initialize
    @lines = []
  end

  %i[info warn error debug].each do |level|
    define_method(level) { |prog, msg = nil| @lines << [level, "#{prog} #{msg}"] }
  end

  def text
    @lines.map(&:last).join("\n")
  end

  def warnings
    @lines.select { |l, _| l == :warn }.map(&:last)
  end
end

def with_logger(logger)
  Jekyll.stub(:logger, logger) { yield }
end

# Fakes Net::HTTP.start: yields an object whose #request returns the queued
# responses in order (a response may also be an exception to raise).
class FakeHTTP
  attr_reader :requests, :start_args

  def initialize(responses)
    @responses  = responses.dup
    @requests   = []
    @start_args = nil
  end

  def request(req)
    @requests << req
    r = @responses.shift || raise("FakeHTTP: no response queued")
    raise r if r.is_a?(Exception)
    r
  end

  def install
    me = self
    ->(host, port, **opts, &blk) do
      me.instance_variable_set(:@start_args, [host, port, opts])
      blk.call(me)
    end
  end

  def self.json_response(body, code: "200", klass: Net::HTTPOK)
    r = klass.new("1.1", code, "x")
    str = body.is_a?(String) ? body : JSON.generate(body)
    r.define_singleton_method(:body) { str }
    r
  end

  def self.feed(children, page: 0, per_page: 100, total_pages: nil)
    paging = { "per-page" => per_page, "page" => page }
    paging["total-pages"] = total_pages if total_pages
    json_response({ "type" => "feed", "name" => "Webmentions", "children" => children, "paging" => paging })
  end

  def self.query(req)
    URI.decode_www_form(req.uri.query.to_s).to_h
  end
end

# Minimal site/document stubs --------------------------------------------------
class FakePosts
  attr_accessor :docs

  def initialize(docs)
    @docs = docs
  end
end

class FakePost
  attr_accessor :url, :data

  def initialize(url, write: true)
    @url   = url
    @data  = {}
    @write = write
  end

  def write?
    @write
  end
end

class FakePage
  attr_accessor :url, :data

  def initialize(url)
    @url  = url
    @data = {}
  end
end

class FakeSite
  attr_accessor :data, :config, :source, :posts, :documents, :pages

  def initialize(config = {})
    @data      = {}
    @config    = { "url" => "https://example.com" }.merge(config)
    @source    = Dir.pwd
    @posts     = FakePosts.new([])
    @documents = nil
    @pages     = []
  end

  # Like Jekyll: documents include posts plus other collections.
  def documents
    @documents || @posts.docs
  end
end
