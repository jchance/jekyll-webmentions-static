require_relative "lib/jekyll-webmentions-static/version"

Gem::Specification.new do |spec|
  spec.name          = "jekyll-webmentions-static"
  spec.version       = Jekyll::WebmentionsStatic::VERSION
  spec.authors       = ["Jason Chance"]
  spec.email         = ["jason@jasonchance.com"]
  spec.summary       = "Fetch and render Webmention.io mentions as static HTML at Jekyll build time."
  spec.description   = <<~DESC
    jekyll-webmentions-static fetches Webmention.io mentions during Jekyll build
    and injects them as static data into site.data["webmentions"] and into page.webmentions.
    No JavaScript, no runtime API calls — pure static HTML.
  DESC
  spec.homepage      = "https://github.com/jchance/jekyll-webmentions-static"
  spec.license       = "MIT"

  spec.required_ruby_version = ">= 3.0"

  spec.files = Dir["lib/**/*", "LICENSE.txt", "README.md"]
  spec.require_paths = ["lib"]

  spec.add_dependency "jekyll", ">= 4.0"

  spec.metadata = {
    "source_code_uri"   => "https://github.com/jchance/jekyll-webmentions-static",
    "changelog_uri"     => "https://github.com/jchance/jekyll-webmentions-static/blob/master/CHANGELOG.md",
    "bug_tracker_uri"   => "https://github.com/jchance/jekyll-webmentions-static/issues",
    "rubygems_mfa_required" => "true"
  }
end
