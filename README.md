# Actions

Build, test, sign and publish Unity, Godot and .NET projects with ready-made GitHub Actions.

[![Tests](https://github.com/grovegs/actions/actions/workflows/tests.yml/badge.svg)](https://github.com/grovegs/actions/actions/workflows/tests.yml)
[![Latest Release](https://img.shields.io/github/v/release/grovegs/actions)](https://github.com/grovegs/actions/releases/latest)

## Features

- **Multi-Engine Support**: Unity, Godot and .NET projects
- **Mobile Builds**: Android and iOS, with code signing
- **Automated Testing**: Run unit tests and validation across all platforms
- **Code Formatting**: Automatic formatting for C#, YAML, JSON, Markdown, and Shell scripts
- **Package Management**: Create NuGet packages, Unity packages, and Godot addons
- **Distribution**: Publish to Firebase, TestFlight, NuGet, GitHub Releases, and Cloudflare Pages
- **Caching**: Caches for Unity, Godot, .NET, and build dependencies
- **Version Management**: Automatic version bumping and changelog generation

## Requirements

**GitHub Runners:**

- `ubuntu-latest` - For .NET, Android, and Godot Linux builds
- `macos-latest` - Required for iOS and macOS builds
- `windows-latest` - Optional for Windows-specific builds

**Additional Requirements:**

- Secrets configured for signing (keystores, certificates, provisioning profiles)
- Unity license keys for engine-specific builds

## Installation

These actions are designed to be used directly in your GitHub workflows. No installation is required - simply reference the actions in your workflow files.

### Basic Usage

Add actions to your `.github/workflows` directory:

```yaml
name: Test

on: [push]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      - name: Setup .NET
        uses: grovegs/actions/.github/actions/setup-dotnet@v1
        with:
          global-json-file: ./global.json

      - name: Test
        uses: grovegs/actions/.github/actions/test-dotnet@v1
        with:
          project: ./MyLibrary
          configuration: Debug
```

## Quick Start

### Unity Project Example

Build a Unity project for Android:

```yaml
name: Unity Build

on:
  push:
    branches: [main]

jobs:
  build-android:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v7

      - name: Setup Android SDK
        uses: grovegs/actions/.github/actions/setup-android@v1
        with:
          java-version: 17
          android-packages: "platform-tools platforms;android-34 build-tools;34.0.0 ndk;25.1.8937393"

      - name: Setup Unity
        uses: grovegs/actions/.github/actions/setup-unity@v1
        with:
          project: ./MyGame
          unity-modules: android

      - name: Build Android
        uses: grovegs/actions/.github/actions/build-unity@v1
        with:
          project: ./MyGame
          version: 1.0.0
          platform: Android
          configuration: Release
          filename: MyGame
          unity-email: ${{ secrets.UNITY_EMAIL }}
          unity-password: ${{ secrets.UNITY_PASSWORD }}
          unity-license-key: ${{ secrets.UNITY_LICENSE_KEY }}
          android-keystore: ${{ secrets.ANDROID_KEYSTORE }}
          android-keystore-user: ${{ secrets.ANDROID_KEYSTORE_USER }}
          android-keystore-password: ${{ secrets.ANDROID_KEYSTORE_PASSWORD }}
          android-format: aab
```

### Godot Project Example

Build a Godot project for iOS:

```yaml
name: Godot Build

on:
  push:
    branches: [main]

jobs:
  build-ios:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v7

      - name: Setup .NET
        uses: grovegs/actions/.github/actions/setup-dotnet@v1
        with:
          global-json-file: ./MyGame/global.json

      - name: Setup Xcode
        uses: grovegs/actions/.github/actions/setup-xcode@v1
        with:
          xcode-version: "27.3"

      - name: Setup Godot
        uses: grovegs/actions/.github/actions/setup-godot@v1
        with:
          global-json-file: ./MyGame/global.json
          target-platforms: iOS

      - name: Build iOS
        uses: grovegs/actions/.github/actions/build-godot@v1
        with:
          project: ./MyGame
          global-json-file: ./MyGame/global.json
          version: 1.0.0
          platform: iOS
          preset: iOS
          configuration: Release
          filename: MyGame
          ios-team-id: ${{ secrets.IOS_TEAM_ID }}
          ios-certificate: ${{ secrets.IOS_CERTIFICATE }}
          ios-certificate-password: ${{ secrets.IOS_CERTIFICATE_PASSWORD }}
          ios-provisioning-profile: ${{ secrets.IOS_PROVISIONING_PROFILE }}
```

### .NET Project Example

Build and publish a NuGet package:

```yaml
name: .NET Build

on:
  push:
    branches: [main]

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      - name: Setup .NET
        uses: grovegs/actions/.github/actions/setup-dotnet@v1
        with:
          global-json-file: ./global.json

      - name: Test
        uses: grovegs/actions/.github/actions/test-dotnet@v1
        with:
          project: ./MyLibrary
          configuration: Debug

      - name: Build
        uses: grovegs/actions/.github/actions/build-dotnet@v1
        with:
          project: ./MyLibrary
          configuration: Release
          version: 1.0.0

      - name: Pack
        id: pack
        uses: grovegs/actions/.github/actions/pack-dotnet@v1
        with:
          project: ./MyLibrary
          configuration: Release
          version: 1.0.0
          name: MyLibrary

      - name: Publish to NuGet
        uses: grovegs/actions/.github/actions/publish-nuget@v1
        with:
          file: ${{ steps.pack.outputs.package }}
          api-key: ${{ secrets.NUGET_API_KEY }}
```

To publish with nuget.org trusted publishing instead of an API key, add a policy on nuget.org for the repository and workflow file, then publish from a job in that workflow file:

```yaml
publish-nuget:
  runs-on: ubuntu-latest
  permissions:
    id-token: write
  steps:
    - uses: grovegs/actions/.github/actions/publish-nuget@v1
      with:
        artifact: nuget-package
        user: ${{ secrets.NUGET_USER }}
```

## Available Actions

### Setup Actions

**setup-dotnet** - Configure .NET environment

- Inputs: `global-json-file`, `workloads`, `install-dir`
- Outputs: `dotnet-version`
- `workloads` is a space-separated list such as `ios android`. A workload stays in the SDK it was installed in, so give a self-hosted runner an `install-dir` such as `${{ runner.temp }}/dotnet`.

**setup-godot** - Install Godot engine and export templates

- Inputs: `global-json-file`, `target-platforms`, `godot-path`
- Outputs: `godot-path`, `godot-version`
- Supports: Linux, macOS

**setup-unity** - Install the Unity CLI, Unity editor and modules

- Inputs: `project`, `unity-version`, `unity-modules`, `unity-child-modules`, `unity-path`, `unity-cli-channel`, `cache`
- Installs the Unity CLI from the `stable` channel. A CLI that is already on the runner, as on a self-hosted one, is updated to the newest release on that channel
- Outputs: `unity-path`, `unity-executable`, `unity-version`
- Supports: Linux, macOS with iOS/Android modules

**setup-android** - Configure Android SDK, NDK, and Java

- Inputs: `java-version`, `java-distribution`, `android-packages`

**setup-xcode** - Select and configure Xcode version

- Inputs: `xcode-version`
- Requires: macOS runner

**setup-firebase** - Install and configure Firebase CLI

- Inputs: `version`, `skip-login`
- Outputs: `firebase-version`, `firebase-path`

### Build Actions

**build-dotnet** - Build .NET projects

- Inputs: `project`, `configuration`, `version`, `define-symbols`, `platform`, `filename`, `android-keystore`, `android-keystore-user`, `android-keystore-password`, `android-format`, `ios-certificate`, `ios-certificate-password`, `ios-provisioning-profile`, `ios-uses-non-exempt-encryption`
- Outputs: `file`
- Supports: any .NET project, Android apps (APK, AAB) with `platform: Android`, which needs the `android` workload and `setup-android`, and iOS apps (IPA) with `platform: iOS`, which needs a macOS runner with the `ios` workload
- Whether the IPA is for testers or the App Store depends on the profile. It must list the certificate and match the app's bundle id. Apps with extensions are not supported.

**build-godot** - Build Godot projects for mobile platforms

- Inputs: `project`, `global-json-file`, `version`, `platform`, `preset`, `configuration`, `filename`, `godot-path`, `define-symbols`, `android-keystore`, `android-keystore-user`, `android-keystore-password`, `android-format`, `ios-team-id`, `ios-certificate`, `ios-certificate-password`, `ios-provisioning-profile`
- Outputs: `file`
- Supports: Android (APK/AAB), iOS (IPA)

**build-unity** - Build Unity projects using Build Profiles

- Inputs: `project`, `version`, `platform`, `configuration`, `filename`, `profile-name`, `unity-email`, `unity-password`, `unity-license-key`, `unity-path`, `android-keystore`, `android-keystore-user`, `android-keystore-password`, `android-format`, `ios-team-id`, `ios-certificate`, `ios-certificate-password`, `ios-provisioning-profile`, `ios-export-method`, `ios-uses-non-exempt-encryption`, `build-method`, `cache`, `timeout`, `unity-accelerator`
- Outputs: `file`, `provenance`
- Supports: Android (APK/AAB), iOS (IPA)
- Returns the Unity license when the build ends, even when it fails or is cancelled
- Runs the build with `unity build` from the Unity CLI, version 1.0 or newer, which `setup-unity` installs. The build method is `BuildAndroid.Build` or `BuildiOS.Build`, or the one given in `build-method`
- Passes `-username`, `-password` and `-serial` to the editor, so it does not depend on a Unity CLI session on the runner
- `timeout` stops the editor and fails the build. A cancelled job stops the Unity CLI and the editor too
- `provenance` is a file the Unity CLI writes beside the build. It records the editor version, the packages, the git revision and the outcome

### Test Actions

**test-dotnet** - Run .NET unit tests

- Inputs: `project`, `configuration`

**test-godot** - Run Godot project tests

- Inputs: `project`, `godot-path`

**test-unity** - Run Unity project tests with NUnit reports

- Inputs: `project`, `test-modes`, `unity-path`, `unity-email`, `unity-password`, `unity-license-key`, `unity-accelerator`, `graphics`, `retries`, `timeout`, `cache`
- Outputs: `results-dir`
- Returns the license from `unity-license-key` when the tests end, even when they fail or are cancelled
- Runs the tests with `unity test` from the Unity CLI, version 1.0 or newer, which `setup-unity` installs
- Passes `-username`, `-password` and `-serial` to the editor, the same way `build-unity` does, so it does not depend on a Unity CLI session on the runner
- Lists the failed tests with their messages in the log and the job summary
- `retries` runs only the failed tests again, up to 10 times. A test that passes on a retry is reported as flaky in the log and the job summary, and does not fail the run. Each attempt writes its own report beside the first
- Runs a mode once more when the editor stops before it reports results, unless the log shows a compile error
- `timeout` stops the editor and fails the mode when a run takes longer
- Runs without a graphics device by default, so tests in the `Graphics` category are left out and the job summary says so. Put `[Category("Graphics")]` on a test that renders. Set `graphics: true` on a runner with a GPU to run them
- Fails when no test mode ran, and warns when a mode ran no tests
- Stops the Unity CLI and the editor when the job is cancelled
- Keeps the editor logs in `$RUNNER_TEMP/unity-test-logs`, outside `results-dir`, because an editor log can hold the license arguments

### Format Actions

**format-dotnet** - Check or fix the format of C# code using dotnet format

- Inputs: `project`, `folders`, `write`
- `folders` checks folders without a project file, such as `Assets/Project*` in a Unity project, which has no checked-in `.csproj`. It covers spacing, line endings and encoding; code style and naming need a project file.

**format-files** - Fix or check the format of YAML, JSON, Markdown, Shell scripts using Prettier

- Inputs: `files`, `ignore-path`, `write`

### Package Actions

**pack-dotnet** - Create NuGet packages

- Inputs: `project`, `configuration`, `version`, `name`, `directory-build-props`
- Outputs: `package`, `modified-files`
- A stable version that depends on a prerelease package fails (NU5104), so a stable release can't point at a dev dependency.

**pack-godot-addon** - Package Godot addons

- Inputs: `addon`, `version`, `filename`, `readme`, `license`, `skills`
- Outputs: `package`, `modified-files`
- `readme` and `license` are copied into the addon.
- `skills` is a folder of agent skills, one folder per skill. Each is written to `skills/<name>/SKILL.md` in the addon as its `SKILL.md` followed by its `godot.md`, when there is one, with a `.gdignore` beside them. The other Markdown files of the skill are copied as they are, so `SKILL.md` can link to them.

**pack-unity-package** - Package Unity packages as tarballs

- Inputs: `package`, `version`, `filename`, `readme`, `license`, `skills`
- Outputs: `package`, `modified-files`
- `readme` and `license` are copied into the package, and a `.meta` is created for each when it is missing.
- `skills` is a folder of agent skills, one folder per skill. Each is written to `Skills~/<name>/SKILL.md` in the package as its `SKILL.md` followed by its `unity.md`, when there is one. The other Markdown files of the skill are copied as they are, so `SKILL.md` can link to them. A package writes its rules once and keeps only what differs per engine in `unity.md` and `godot.md`.

### Publish Actions

**publish-firebase** - Upload to Firebase App Distribution

- Inputs: `file`, `app-id`, `credentials`, `release-notes`, `tester-groups`

**publish-testflight** - Upload to Apple TestFlight

- Inputs: `file`, `api-key`, `api-key-id`, `api-issuer-id`, `max-retries`
- Requires: macOS runner

**publish-googleplay** - Upload an AAB to a Google Play track

- Inputs: `file`, `credentials`, `track`, `status`, `user-fraction`, `release-notes`
- Outputs: `package-name`, `version-code`
- The package name is read from the AAB, so it follows the build profile or export preset.
- `credentials` is the base64 of a service account JSON key. The service account is invited in Play Console under Users and permissions with the release permissions for the app.
- `track` defaults to `internal`. `status` is `completed`, `draft`, or `inProgress` with a `user-fraction` such as `0.1` for a staged rollout.
- The first build of a new app is uploaded manually in Play Console. An app that was never published only takes `draft` releases.

**publish-nuget** - Publish to NuGet.org

- Inputs: `file` or `artifact`, `api-key` or `user`, `source`, `skip-duplicate`
- With `user` and no `api-key`, it logs in with nuget.org trusted publishing, so no long-lived key is needed. The job needs `id-token: write`, and nuget.org only accepts it from a job defined in the workflow file named by the policy, not from inside a reusable workflow.

**publish-github** - Create GitHub releases with assets

- Inputs: `title`, `version`, `changelog`, `github-token`, `assets`, `prerelease` (default `false`)
- A pre-release never becomes the latest release. Use it for `-dev` versions.

**publish-cloudflare** - Deploy a static site to Cloudflare Pages

- Inputs: `directory`, `project-name`, `branch`, `api-token`, `account-id`, `wrangler-version`
- Outputs: `deployment-url`, `alias-url`, `environment`
- Requires: Node.js and jq on the runner, and a Direct Upload Pages project

### Utility Actions

**bump-version** - Calculate the next version from Git tags and Conventional Commits

- Inputs: `version-type` (auto, major, minor, patch), `version-suffix` (such as `dev` for `1.2.0-dev`), `auto-major` (default `true`)
- Outputs: `latest-version`, `next-version`, `next-base-version`, `bump-type`
- `auto` reads the commits since the previous release: a breaking change (`feat!:` or a `BREAKING CHANGE:` footer) bumps major from 1.0.0 on and minor before it, `feat:` bumps minor, and anything else bumps patch. With `auto-major: false`, breaking changes bump minor and major is only bumped when chosen.
- Choosing a lower bump than the commits suggest logs a warning. Release commits (`chore: release version …`) are ignored.

**check-agent-skills** - Check the front matter of every `SKILL.md` under a directory

- Inputs: `path`
- A skill is skipped without any error when its front matter does not load, so the check fails on what usually breaks one: a missing or unclosed front matter, a line that is not `key: value`, a tab indent, a quoted value that does not close, an unquoted value with a colon followed by a space, a name that does not match its folder, and a missing or empty description.
- It reads the front matter line by line and is not a full YAML parser. Nested values and lists are not checked.

**check-package-skills** - Check that the agent skills copied from a Unity project's packages match the installed packages

- Inputs: `project`, `skills` (default `.claude/skills`)
- A package ships its skills in `Skills~`, and a project keeps copies where its agent loads them. The check syncs the copies again and fails when the result differs from what is checked in, or when a copy comes from a package version that `Packages/manifest.json` no longer installs.
- It needs `node` and a git checkout, and no Unity. Without `Library/PackageCache` it reads the embedded packages and compares the recorded version of every other copy with the manifest.

**check-pull-request-title** - Check that a pull request title follows Conventional Commits

- Inputs: `title`
- Squash merges use the title as the commit message, which drives `bump-version` and `generate-changelog`.

**check-unity-meta-files** - Check that every file and folder in a Unity package has a `.meta` file

- Inputs: `package`
- Unity ignores files without a `.meta` in git packages, so a missing one drops the file for every project that installs the package. Orphaned `.meta` files fail too. Hidden names, names ending in `~`, `cvs` and `*.tmp` are skipped, as Unity skips them.

**delete-stale-branches** - Delete stale remote branches

- Inputs: `github-token` (default `github.token`), `repository` (default the current one), `exclude-branches` (newline-separated patterns, default `main` and `develop`), `stale-days` (default `30`), `dry-run` (default `false`)
- Outputs: `deleted-branches`
- Deletes branches whose last commit is at least `stale-days` old. Protected branches, the default branch, excluded branches and branches with an open pull request are always kept. Run it weekly, like Dependabot.
- The job needs `contents: write` and `pull-requests: read`.

**create-tag** - Tag the current commit with a version and push the tag

- Inputs: `version` (`X.Y.Z`, or `X.Y.Z-suffix` for prereleases such as `1.2.0-dev`)
- Outputs: `tag`

**generate-changelog** - Generate structured release notes

- Inputs: `include-prereleases` (default `true`; `false` lists everything since the previous stable release)
- Outputs: `changelog-raw`, `changelog-plain`, `changelog-markdown`
- Breaking changes get their own section in the markdown changelog, and release commits are skipped.

**upload-artifact** - Upload artifacts with metadata

- Inputs: `name`, `path`, `if-no-files-found`, `retention-days`, `compression-level`, `overwrite`, `include-hidden-files`
- Outputs: `artifact-id`, `artifact-url`, `artifact-digest`

**download-artifact** - Download artifacts with metadata restoration

- Inputs: `name`, `path`, `pattern`, `merge-multiple`, `github-token`, `repository`, `run-id`
- Outputs: `download-path`

**notify-discord** - Send notifications to Discord via webhook

- Inputs: `webhook-url`, `title`, `description`, `color`

## Advanced Usage

### Complete Release Workflow

```yaml
name: Release

on:
  workflow_dispatch:
    inputs:
      version-type:
        description: Version to increment
        required: true
        default: auto
        type: choice
        options:
          - auto
          - major
          - minor
          - patch

permissions:
  contents: write

jobs:
  prepare:
    runs-on: ubuntu-latest
    outputs:
      version: ${{ steps.bump.outputs.next-version }}
      changelog: ${{ steps.changelog.outputs.changelog-markdown }}
    steps:
      - uses: actions/checkout@v7
        with:
          fetch-depth: 0

      - name: Bump Version
        id: bump
        uses: grovegs/actions/.github/actions/bump-version@v1
        with:
          version-type: ${{ inputs.version-type }}

      - name: Generate Changelog
        id: changelog
        uses: grovegs/actions/.github/actions/generate-changelog@v1

  build-unity:
    needs: prepare
    strategy:
      matrix:
        platform: [Android, iOS]
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v7

      - name: Setup
        uses: grovegs/actions/.github/actions/setup-unity@v1
        with:
          project: ./Game
          unity-modules: ${{ matrix.platform == 'Android' && 'android' || 'ios' }}

      - name: Build
        id: build
        uses: grovegs/actions/.github/actions/build-unity@v1
        with:
          project: ./Game
          platform: ${{ matrix.platform }}
          version: ${{ needs.prepare.outputs.version }}
          filename: Game
          unity-email: ${{ secrets.UNITY_EMAIL }}
          unity-password: ${{ secrets.UNITY_PASSWORD }}
          unity-license-key: ${{ secrets.UNITY_LICENSE_KEY }}
          # Signing inputs of each platform, as above

      - name: Upload Build
        uses: grovegs/actions/.github/actions/upload-artifact@v1
        with:
          name: build-${{ matrix.platform }}
          path: ${{ steps.build.outputs.file }}

  publish:
    needs: [prepare, build-unity]
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      - name: Download Artifacts
        uses: grovegs/actions/.github/actions/download-artifact@v1
        with:
          pattern: build-*
          path: ./builds
          merge-multiple: true

      - name: Create GitHub Release
        uses: grovegs/actions/.github/actions/publish-github@v1
        with:
          title: "Release v${{ needs.prepare.outputs.version }}"
          version: "v${{ needs.prepare.outputs.version }}"
          changelog: ${{ needs.prepare.outputs.changelog }}
          github-token: ${{ secrets.GITHUB_TOKEN }}
          assets: ./builds/Game.apk ./builds/Game.ipa
```

### Conditional Publishing

```yaml
- name: Publish to Firebase
  if: github.ref == 'refs/heads/develop'
  uses: grovegs/actions/.github/actions/publish-firebase@v1
  with:
    file: ${{ steps.build.outputs.file }}
    app-id: ${{ secrets.FIREBASE_APP_ID_ANDROID }}
    credentials: ${{ secrets.FIREBASE_CREDENTIALS }}

- name: Publish to TestFlight
  if: github.ref == 'refs/heads/main'
  uses: grovegs/actions/.github/actions/publish-testflight@v1
  with:
    file: ${{ steps.build.outputs.file }}
    api-key: ${{ secrets.APPLE_API_KEY }}
    api-key-id: ${{ secrets.APPLE_API_KEY_ID }}
    api-issuer-id: ${{ secrets.APPLE_API_ISSUER_ID }}
```

## Package Actions Pattern

All pack actions follow a consistent pattern:

1. **Update version** in source files (in workspace)
2. **Create package** outside workspace (`~/.nupkgs`, `~/.godot/addons`, `~/.unity/packages`)
3. **Return paths** to both package and modified files

**Outputs:**

- `package` - Path to the created package file
- `modified-files` - Newline-separated paths to modified files in workspace

**Example workflow:**

```yaml
- name: Pack Project
  id: pack
  uses: grovegs/actions/.github/actions/pack-dotnet@v1
  with:
    project: ./MyLibrary
    configuration: Release
    version: 1.0.0
    name: MyLibrary
    directory-build-props: Directory.Build.props

- name: Upload Package
  uses: actions/upload-artifact@v7
  with:
    name: nuget-package
    path: ${{ steps.pack.outputs.package }}

- name: Commit Version Changes
  if: steps.pack.outputs.modified-files != ''
  run: |
    git add ${{ steps.pack.outputs.modified-files }}
    git commit -m "chore: update version to 1.0.0"
    git push
```

## Troubleshooting

### Common Issues

**Issue: Unity build fails with licensing error**

**Solution:** Ensure you have set up the required secrets:

```yaml
UNITY_EMAIL: Your Unity account email
UNITY_PASSWORD: Your Unity account password
UNITY_LICENSE_KEY: Your Unity serial key
```

**Issue: Android build fails with keystore error**

**Solution:** Keystore must be base64 encoded:

```bash
base64 -i your-keystore.jks | pbcopy # macOS
base64 -i your-keystore.jks          # Linux
```

Then add as a secret: `ANDROID_KEYSTORE`

**Issue: iOS build fails with provisioning profile error**

**Cause:** Missing or incorrect provisioning profile configuration

**Solution:** Ensure all iOS secrets are properly configured:

```yaml
IOS_TEAM_ID: Your Apple Developer Team ID
IOS_CERTIFICATE: Base64-encoded .p12 certificate
IOS_CERTIFICATE_PASSWORD: Certificate password
IOS_PROVISIONING_PROFILE: Base64-encoded .mobileprovision file
```

**Issue: Cache not working or builds are slow**

**Solution:** Enable caching in build-unity action:

```yaml
- uses: grovegs/actions/.github/actions/build-unity@v1
  with:
    # next to your other inputs
    cache: true
```

### Getting More Help

If you encounter issues not listed here:

1. Check [existing issues](https://github.com/grovegs/actions/issues)
2. Open a [new issue](https://github.com/grovegs/actions/issues/new) with:
   - Action name and version
   - Runner OS and version
   - Complete workflow file
   - Error logs
3. Contact us at [hello@grove.gs](mailto:hello@grove.gs)

## Contributing

Contributions are welcome. Please read the [contribution guide](https://github.com/grovegs/.github/blob/main/CONTRIBUTING.md) first.

## Support

- 🐛 [Issue Tracker](https://github.com/grovegs/actions/issues) - Report bugs or request features
- 📧 [hello@grove.gs](mailto:hello@grove.gs) - Email support
- 🌐 [grove.gs](https://grove.gs) - Official website

## License

Copyright © Grove Games. This project is open source under the [MIT license](LICENSE).

[![Grove Games](https://raw.githubusercontent.com/grovegs/.github/main/images/grove-games.svg)](https://grove.gs)
