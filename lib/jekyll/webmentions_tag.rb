require "jekyll"

module Jekyll
  class WebmentionsTag < Liquid::Tag
    def render(context)
      page      = context["page"]
      mentions  = page["webmentions"]

      return "" if mentions.nil? || mentions.empty?

      likes    = mentions.select { |m| m["type"] == "like-of" }
      reposts  = mentions.select { |m| m["type"] == "repost-of" }
      replies  = mentions.select { |m| m["type"] == "in-reply-to" }
      bookmarks = mentions.select { |m| m["type"] == "bookmark-of" }

      html = []
      html << '<section class="webmentions" aria-label="Webmentions">'

      if likes.any? || reposts.any? || bookmarks.any?
        html << '  <div class="webmentions__counts">'
        html << "    <span class=\"webmentions__likes\">#{likes.length} #{likes.length == 1 ? "like" : "likes"}</span>" if likes.any?
        html << "    <span class=\"webmentions__reposts\">#{reposts.length} #{reposts.length == 1 ? "repost" : "reposts"}</span>" if reposts.any?
        html << "    <span class=\"webmentions__bookmarks\">#{bookmarks.length} #{bookmarks.length == 1 ? "bookmark" : "bookmarks"}</span>" if bookmarks.any?
        html << "  </div>"
      end

      if replies.any?
        html << '  <div class="webmentions__replies">'
        html << "    <h3 class=\"webmentions__replies-heading\">Replies</h3>"
        replies.each do |reply|
          author  = reply["author"] || {}
          name    = CGI.escapeHTML(author["name"].to_s.then { |n| n.empty? ? "Anonymous" : n })
          photo   = author["photo"]
          url     = CGI.escapeHTML(reply["url"].to_s)
          text    = reply.dig("content", "text").to_s
          content = CGI.escapeHTML(text.length > 300 ? "#{text[0, 300]}…" : text)
          date    = format_date(reply["published"])

          html << '    <article class="webmention__reply">'
          html << '      <header class="webmention__author">'
          if photo
            html << "        <img src=\"#{CGI.escapeHTML(photo)}\" alt=\"#{name}\" class=\"webmention__avatar\" width=\"40\" height=\"40\" loading=\"lazy\">"
          end
          if url.empty?
            html << "        <span class=\"webmention__author-name\">#{name}</span>"
          else
            html << "        <a href=\"#{url}\" class=\"webmention__author-name\" rel=\"nofollow noopener noreferrer\" target=\"_blank\">#{name}</a>"
          end
          html << "        <time class=\"webmention__date\" datetime=\"#{CGI.escapeHTML(reply["published"].to_s)}\">#{date}</time>" if date
          html << "      </header>"
          html << "      <p class=\"webmention__content\">#{content}</p>" unless content.empty?
          html << "    </article>"
        end
        html << "  </div>"
      end

      html << "</section>"
      html.join("\n")
    end

    private

    def format_date(iso_str)
      return nil if iso_str.nil? || iso_str.strip.empty?

      Time.parse(iso_str).strftime("%B %-d, %Y")
    rescue ArgumentError
      nil
    end
  end
end

Liquid::Template.register_tag("webmentions", Jekyll::WebmentionsTag)
