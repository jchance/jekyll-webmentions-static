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

