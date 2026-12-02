# Homebrew

TokenFootprint is installed through its own tap, `Guldem/homebrew-tap`:

```bash
brew install --cask guldem/tap/tokenfootprint
```

`tokenfootprint.rb` in this folder is the source of the cask. The release workflow copies it to the tap with the new version and checksum, so the copy in the tap is never edited by hand.

## One-time setup

1. **Make the release downloadable.** Homebrew downloads the zip without signing in, so `Guldem/TokenFootprintBar` has to be public.
2. **Create the tap.** A public repository named exactly `Guldem/homebrew-tap`, with a README and nothing else. The workflow adds `Casks/tokenfootprint.rb`.
3. **Give the workflow access to the tap.** Create a fine-grained personal access token with *Contents: Read and write* on `Guldem/homebrew-tap` only. Add it to `Guldem/TokenFootprintBar` under *Settings → Secrets and variables → Actions* as `TAP_TOKEN`.

Without `TAP_TOKEN` the workflow still builds and publishes the release; it then skips the tap.

## Releasing a version

1. Raise `version` in `pubspec.yaml` (for example `0.2.0+2`) and commit.
2. Tag and push:

   ```bash
   git tag v0.2.0
   ```

   ```bash
   git push origin v0.2.0
   ```

The workflow in `.github/workflows/release.yml` then:

- checks that the tag matches the version in `pubspec.yaml`;
- runs the tests and builds `TokenFootprint-macos.zip`;
- creates the GitHub release with the zip;
- writes the version and checksum into the cask and pushes it to the tap.

Colleagues get the new version with `brew upgrade`.

## By hand

If the workflow is not available, the same steps from a Mac:

```bash
./tool/build_macos.sh
```

```bash
./tool/update_cask.sh 0.2.0 dist/TokenFootprint-macos.zip
```

Upload the zip to a release tagged `v0.2.0` and copy `packaging/homebrew/tokenfootprint.rb` to `Casks/tokenfootprint.rb` in the tap.

Check a cask before pushing it, from a local clone of the tap:

```bash
brew style Casks/tokenfootprint.rb
```

## Gatekeeper

The app is signed ad hoc and not notarized. Homebrew quarantines what it downloads, so macOS blocks the first launch just as with a manual download. The cask shows how to allow it.

The official `homebrew/cask` repository requires apps that pass Gatekeeper, which needs a paid Apple Developer account for Developer ID signing and notarization. Until then the own tap is the way to go.
