# Development

## Requirements

- macOS 26 or later (Apple Silicon)
- Xcode 26 or later
- `pre-commit`

Run once per clone to install the git hooks:

```sh
make hooks
```

## Building and running

```sh
make build            # Release build into .build/Yappa.app
make br ARGS=start    # Build and run in the background
make run ARGS=status  # Run the last build
make clean            # Remove all build output
```

Local builds are signed with your `Apple Development` certificate if you have one (or set `SIGN_IDENTITY`), so macOS keeps the Accessibility permission after a rebuild. Without one, you have to grant it again each time.

## Testing and formatting

```sh
make test   # Run the test suite
make lint   # Check style and formatting
make fmt    # Format the code
```

## Contributing

Changes reach `main` through pull requests, which are squash-merged. Commit messages and pull request titles follow [Conventional Commits](https://www.conventionalcommits.org), from which versions and the changelog are generated.

See [docs/design.md](design.md) for the agreed behaviour and architecture.
