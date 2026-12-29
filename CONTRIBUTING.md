# Contributing to Cadence

Thank you for your interest in contributing to Cadence.

## Development Setup

1. Clone the repository on macOS 14.0+ with Xcode Command Line Tools installed.
2. Run the Python unit tests:
   ```zsh
   python3 -m unittest discover -s tests
   ```
3. Build the macOS app and DMG installer locally:
   ```zsh
   ./scripts/build_dmg.sh
   ```

## Pull Request Guidelines

- Keep UI changes minimal and aligned with the Liquid Glass HUD design.
- Ensure all Python tests pass before opening a pull request.
- Do not commit `.dmg`, `.app`, `.zip`, or personal paths into the repository.
