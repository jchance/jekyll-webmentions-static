require "uri"

module Jekyll
  module WebmentionsStatic
    # URL helpers shared by the generator and the Liquid tag.
    module UrlHelpers
      module_function

      # Returns the URL string only when it is an absolute http(s) URL with a
      # host; otherwise nil. Everything rendered into an href or src goes
      # through this, because HTML-escaping alone does not stop `javascript:`.
      def safe_http_url(value)
        str = value.to_s.strip
        return nil if str.empty?

        uri = URI.parse(str)
        return nil unless %w[http https].include?(uri.scheme.to_s.downcase)
        return nil if uri.host.to_s.empty?

        str
      rescue URI::InvalidURIError
        nil
      end

      # Host of a URL or bare domain ("https://www.example.com/blog" and
      # "example.com/blog" both give "www.example.com"). nil when blank.
      def host_of(value)
        str = value.to_s.strip
        return nil if str.empty?

        str = "https://#{str}" unless str.match?(%r{\A[a-z][a-z0-9+.-]*://}i)
        host = URI.parse(str).host.to_s.downcase
        host.empty? ? nil : host
      rescue URI::InvalidURIError
        nil
      end

      # A comparison key that ignores scheme, "www.", a trailing slash, a
      # trailing "index.html" and the fragment, so that
      # "http://www.example.com/post/" matches "https://example.com/post".
      def normalize(value)
        str = value.to_s.strip
        return nil if str.empty?

        uri  = URI.parse(str.match?(%r{\A[a-z][a-z0-9+.-]*://}i) ? str : "https://#{str}")
        host = uri.host.to_s.downcase.sub(/\Awww\./, "")
        return str.downcase.sub(%r{/+\z}, "") if host.empty?

        default = (uri.scheme == "http" && uri.port == 80) || (uri.scheme == "https" && uri.port == 443)
        host   += ":#{uri.port}" if uri.port && !default
        path    = uri.path.to_s.sub(%r{/index\.html?\z}i, "").sub(%r{/+\z}, "")
        key     = "#{host}#{path}"
        key    += "?#{uri.query}" if uri.query
        key
      rescue URI::InvalidURIError
        str.downcase.sub(%r{\A[a-z][a-z0-9+.-]*://}, "").sub(%r{/+\z}, "")
      end
    end
  end
end
