# Contributing to jekyll-webmentions-static

Thanks for your interest in contributing!

## Reporting bugs

Please [open an issue](https://github.com/jchance/jekyll-webmentions-static/issues) and include:
- Ruby and Jekyll versions (`ruby -v`, `bundle exec jekyll -v`)
- Your `_config.yml` webmentions block (redact your token)
- The full error output or unexpected behaviour you observed

## Pull requests

1. Fork the repository and create a feature branch.
2. Run the test suite before and after your changes:
   ```
   bundle exec ruby -Ilib test/webmentions_test.rb
   ```
3. Add tests for any new behaviour.
4. Open a pull request with a clear description of what changed and why.

## Code style

- Follow the existing style (no Rubocop config is enforced, but aim for idiomatic Ruby).
- Keep public interfaces minimal — this is a small, focused plugin.

## License

By submitting a pull request you agree that your contribution will be licensed under the [MIT License](LICENSE.txt).
