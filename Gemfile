source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "8.1.4.1"
# json 3.0 (2026-09-07) breaks Rails 8.1.3.1: ActiveSupport calls JSON.parse with two
# arguments, and reading the session cookie fails. Remove when a compatible Rails is out.
gem "json", "~> 2.21"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use postgresql as the database for Active Record
gem "pg", "~> 1.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# HAML templates instead of ERB
gem "haml-rails"
# The texts of Rails itself in Latvian and Russian, with their plural forms
gem "rails-i18n", "~> 8.1"

# Stylesheets: Sass compiled and post-processed with PostCSS through npm
gem "cssbundling-rails"

# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Build JSON APIs with ease [https://github.com/rails/jbuilder]
gem "jbuilder"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
gem "bcrypt", "~> 3.1.7"

# Proof-of-work check on the sign-in form [https://altcha.org]
gem "altcha", "~> 3.0"

# Sign-in with Google
gem "omniauth", "~> 2.1"
gem "omniauth-google-oauth2", "~> 1.2"
gem "omniauth-rails_csrf_protection", "~> 2.0"

# Rights by role: a policy for every action
gem "pundit", "~> 2.5"

# Notices of a new call on the crew's phone (CRW-04) [https://github.com/pushpad/web-push]
gem "web-push", "~> 3.1"
# web-push asks for openssl >= 3.0, which would bring openssl 4.0; the Ruby
# binding stays the one Ruby 3.4 ships and moves with Ruby. Lift this line
# when Ruby is upgraded.
gem "openssl", "~> 3.3.3"

# Reads the State Address Register file (ADD-09); since Ruby 3.4 csv is not a
# default gem and must be listed here
gem "csv", "~> 3.3"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"
# Errors of production kept in the primary database and listed at /errors.
gem "solid_errors", "~> 0.12.0"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
gem "kamal", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

group :development, :test do
  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false
  gem "rubocop-rspec", require: false
  gem "rubocop-rspec_rails", require: false
  gem "rubocop-factory_bot", require: false
  gem "haml_lint", require: false

  # Tests
  gem "rspec-rails", "~> 8.0"
  gem "factory_bot_rails"
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

group :test do
  gem "shoulda-matchers"
  gem "simplecov", require: false
  # System tests in headless Chrome, and the accessibility rules of axe-core.
  gem "capybara", "~> 3.40"
  gem "selenium-webdriver", "~> 4.54"
  gem "axe-core-rspec", "~> 4.14"
end
