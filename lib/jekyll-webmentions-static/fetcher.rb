require "net/http"
require "uri"
require "json"
require "time"

module Jekyll
  module WebmentionsStatic
    class Fetcher
      ENDPOINT = "https://webmention.io/api/mentions.jf2"
      DEFAULT_TTL = 3600

      def initialize(token:, domain:, site_source:, cache: true, cache_ttl: DEFAULT_TTL)
        @token       = token
        @domain      = domain
        @site_source = site_source
        @cache       = cache
        @cache_ttl   = cache_ttl.to_i
        @cache_path  = File.join(site_source, "_webmentions_cache.json")
      end

      # Returns a hash keyed by wm-target URL → Array of mention hashes.
      def fetch_and_group
        raw = load_from_cache || fetch_from_api
        group_by_target(raw)
      end

      private

      def cache_valid?
        return false unless @cache && File.exist?(@cache_path)

        age = Time.now - File.mtime(@cache_path)
        age < @cache_ttl
      end

      def load_from_cache
        return nil unless cache_valid?

        Jekyll.logger.info "Webmentions:", "Using cached data (#{@cache_path})"
        JSON.parse(File.read(@cache_path))
      rescue JSON::ParserError => e
        Jekyll.logger.warn "Webmentions:", "Cache parse error: #{e.message} — refetching"
        nil
      end

      def fetch_from_api
        uri = URI(ENDPOINT)
        uri.query = URI.encode_www_form(
          "token"    => @token,
          "domain"   => @domain,
          "per-page" => 500
        )

        Jekyll.logger.info "Webmentions:", "Fetching from #{uri}"

        response = Net::HTTP.get_response(uri)

        unless response.is_a?(Net::HTTPSuccess)
          Jekyll.logger.warn "Webmentions:", "HTTP #{response.code} — skipping"
          return []
        end

        data = JSON.parse(response.body)
        items = data["items"] || []

        write_cache(items)
        items
      rescue SocketError, Errno::ECONNREFUSED, Errno::ETIMEDOUT, Net::OpenTimeout,
             Net::ReadTimeout, OpenSSL::SSL::SSLError => e
        Jekyll.logger.warn "Webmentions:", "Network error: #{e.message} — skipping"
        []
      rescue JSON::ParserError => e
        Jekyll.logger.warn "Webmentions:", "JSON parse error: #{e.message} — skipping"
        []
      end

      def write_cache(items)
        return unless @cache

        File.write(@cache_path, JSON.generate(items))
        Jekyll.logger.info "Webmentions:", "Cache written to #{@cache_path}"
      rescue Errno::EACCES, Errno::EROFS => e
        Jekyll.logger.warn "Webmentions:", "Could not write cache: #{e.message}"
      end

      def group_by_target(items)
        grouped = {}
        items.each do |item|
          target = item["wm-target"]
          next if target.nil? || target.strip.empty?

          (grouped[target] ||= []) << item
        end
        grouped
      end
    end
  end
end
