## [Unreleased]

## [1.0.0] - 2026-12-02

### Added

- Support for Sidekiq 7 and 8

### Changed

- Corral names are always Strings: a Symbol given to `set(corral:)` or `Sidekiq::Corral.confine` is stored in the job, and returned by `Sidekiq::Corral.current`, as a String

### Removed

- Support for Ruby 2.7 and 3.0
- Support for Sidekiq 6.0 through 6.4

## [0.1.0] - 2023-07-24

### Added

- Initial release

[Unreleased]: https://github.com/molawson/sidekiq-corral/compare/v1.0.0..main
[1.0.0]: https://github.com/molawson/sidekiq-corral/compare/v0.1.0..v1.0.0
[0.1.0]: https://github.com/molawson/sidekiq-corral/commits/v0.1.0
