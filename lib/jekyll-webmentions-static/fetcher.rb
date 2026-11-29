require "net/http"
require "openssl"
require "uri"
require "json"
require "time"
require_relative "version"

module Jekyll
  module WebmentionsStatic
    class Fetcher
      ENDPOINT    = "https://webmention.io/api/mentions.jf2".freeze
      DEFAULT_TTL = 3600
      PER_PAGE    = 100
      MAX_PAGES   = 100 # safety cap: 10,000 mentions
      TIMEOUT     = 10  # seconds, for both connect and read

      class FetchError < StandardError; end

      def initialize(token:, domain:, site_source:, cache: true, cache_ttl: DEFAULT_TTL)
        @token       = token
        @domain      = domain
        @site_source = site_source
        @cache       = cache
        @cache_ttl   = cache_ttl.to_i
        @cache_path  = File.join(site_source, "_webmentions_cache.json")
      end

      # Returns a hash keyed by wm-target URL → Array of mention hashes.
      # Never raises: on any failure it falls back to the cache (even a stale
      # one) and then to an empty result.
      def fetch_and_group
        items = load_fresh_cache || fetch_from_api || load_stale_cache || []
        group_by_target(items)
      rescue StandardError => e
        Jekyll.logger.warn "Webmentions:", "Unexpected error (#{e.class}): #{e.message} — skipping"
        {}
      end

      private

      # -- cache ------------------------------------------------------------

      def cache_fresh?
        return false unless @cache && File.exist?(@cache_path)

        Time.now - File.mtime(@cache_path) < @cache_ttl
      end

      def load_fresh_cache
        return nil unless cache_fresh?

        items = read_cache
        Jekyll.logger.info "Webmentions:", "Using cached data (#{@cache_path})" if items
        items
      end

      def load_stale_cache
        return nil unless @cache

        items = read_cache
        Jekyll.logger.warn "Webmentions:", "Using stale cache (#{@cache_path}) because the fetch failed" if items
        items
      end

      # Returns the cached items, or nil when there is no usable cache. A cache
      # written for another domain (or in the old bare-array format) is ignored.
      def read_cache
        return nil unless @cache && File.exist?(@cache_path)

        data = JSON.parse(File.read(@cache_path, encoding: "UTF-8"))
        return nil unless data.is_a?(Hash) && data["domain"] == @domain && data["items"].is_a?(Array)

        data["items"]
      rescue JSON::ParserError, SystemCallError => e
        Jekyll.logger.warn "Webmentions:", "Ignoring unreadable cache: #{e.message}"
        nil
      end

      def write_cache(items)
        return unless @cache

        File.write(@cache_path, JSON.generate("domain" => @domain, "fetched_at" => Time.now.utc.iso8601, "items" => items))
        Jekyll.logger.info "Webmentions:", "Cache written to #{@cache_path}"
      rescue SystemCallError => e
        Jekyll.logger.warn "Webmentions:", "Could not write cache: #{e.message}"
      end

      # -- API --------------------------------------------------------------

      # Returns all items, or nil if anything went wrong (so a partial result
      # never replaces a good cache).
      def fetch_from_api
        Jekyll.logger.info "Webmentions:", "Fetching mentions for #{@domain} from webmention.io"

        items = []
        MAX_PAGES.times do |page|
          children, total_pages = fetch_page(page)
          items.concat(children)

          break if children.empty?
          if total_pages
            break if page + 1 >= total_pages
          elsif children.length < PER_PAGE
            break
          end

          if page + 1 >= MAX_PAGES
            Jekyll.logger.warn "Webmentions:", "Stopped at the #{MAX_PAGES}-page limit; results are truncated"
          end
        end

        write_cache(items)
        items
      rescue FetchError, JSON::ParserError, SystemCallError, SocketError, IOError, Timeout::Error,
             OpenSSL::SSL::SSLError, Net::ProtocolError, URI::InvalidURIError => e
        Jekyll.logger.warn "Webmentions:", "#{e.class}: #{e.message} — skipping"
        nil
      rescue StandardError => e
        Jekyll.logger.warn "Webmentions:", "Unexpected #{e.class}: #{e.message} — skipping"
        nil
      end

      def fetch_page(page)
        uri = URI(ENDPOINT)
        uri.query = URI.encode_www_form("domain" => @domain, "per-page" => PER_PAGE, "page" => page)

        request = Net::HTTP::Get.new(uri)
        request["Authorization"] = "Bearer #{@token}"
        request["Accept"]        = "application/json"
        request["User-Agent"]    = "jekyll-webmentions-static/#{VERSION}"

        response = Net::HTTP.start(uri.host, uri.port, use_ssl: true,
                                   open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
          http.request(request)
        end

        raise FetchError, "HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

        parse_feed(JSON.parse(response.body.to_s))
      end

      # jf2 feeds are {"type":"feed","children":[...],"paging":{...}}. "items"
      # is accepted as a fallback for the older JSON-shaped responses.
      def parse_feed(data)
        raise FetchError, "unexpected response shape" unless data.is_a?(Hash)

        children = data["children"] || data["items"] || []
        raise FetchError, "unexpected response shape" unless children.is_a?(Array)

        total_pages = data.dig("paging", "total-pages") if data["paging"].is_a?(Hash)
        total_pages = nil unless total_pages.is_a?(Integer) && total_pages.positive?

        [children.select { |c| c.is_a?(Hash) }, total_pages]
      end

      # -- grouping ---------------------------------------------------------

      def group_by_target(items)
        grouped = {}
        items.each do |item|
          next unless item.is_a?(Hash)

          target = item["wm-target"]
          next if target.nil? || target.to_s.strip.empty?

          (grouped[target] ||= []) << item
        end
        grouped
      end
    end
  end
end
