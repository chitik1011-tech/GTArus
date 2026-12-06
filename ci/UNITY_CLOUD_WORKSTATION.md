# GTArus cloud development and build options

Checked: 2026-12-06

## Decision

Keep development and license-free validation on GitHub Actions. Do not make a cloud desktop a prerequisite for source migration.

There is currently no verified, permanently free cloud workstation that provides all three of:
- a supported interactive Unity 6 Editor desktop,
- enough memory and graphics support for this project,
- a supported Unity Personal activation path for a disposable remote machine.

## Options checked

### GitHub Codespaces

GitHub Free personal accounts include 120 core-hours and 15 GB-month storage per month (equivalent to 60 hours on a 2-core Codespace). This is useful for editing source and running scripts from the Android browser.

It is not a dependable Unity Editor workstation:
- Codespaces is a container-based development environment, not a supported Unity workstation.
- Unity 6.3's supported Linux Editor environment is Ubuntu 22.04/24.04 x86_64 with a GNOME desktop on X11 or Wayland and a supported GPU driver.
- Unity's system requirements state that the Editor is supported on workstation/laptop form factors without emulation, containers, or compatibility layers.
- The free Codespaces quota is limited and stops when the quota is exhausted.

Use Codespaces for Git operations, code review, Python asset preparation and repository maintenance only. Do not claim that it can run the supported Unity Editor GUI.

### GitHub-hosted Actions runners

This is the preferred build environment. The existing workflow stages the original GLB and OSM content, then runs Unity EditMode tests and the Android ARM64 build with GameCI when Unity Personal license secrets are present.

The license-free job added to this workflow parses every C# source file and validates local Assembly Definition references and declared package dependencies before the licensed jobs. It does not replace Unity compilation or EditMode tests.

### Unity headless Docker Editor

Unity's newer official headless Docker workflow is not a free Personal-license workaround:
- It is documented for Unity 6.7 or later, not this Unity 6.3 project.
- Container activation requires a Unity Licensing Server floating license.
- The documented workflow uses a self-hosted Linux x86_64 runner; it is not a free hosted desktop.
- Headless mode cannot open Editor windows or perform GPU graphics tests.

Do not migrate this project to that path unless the Unity version and a legitimate floating-license server are available.

## Practical path without a PC

1. Continue C# gameplay migration and repository maintenance from GitHub.
2. Run license-free syntax/assembly checks and asset preparation on hosted Actions.
3. Keep Unity EditMode and ARM64 APK jobs gated on the real Unity Personal license.
4. Never substitute the legacy libGDX APK for a Unity build.

## Official references

- GitHub Codespaces included usage: https://docs.github.com/en/codespaces/troubleshooting/troubleshooting-included-usage
- GitHub Codespaces billing and free quota: https://docs.github.com/en/billing/concepts/product-billing/github-codespaces
- Unity 6.3 Editor system requirements: https://docs.unity.com/en-us/engine/6000.3/manual/get-started/install-and-upgrade/getting-started-installing-unity/system-requirements
- Unity headless Editor in Docker: https://docs.unity.com/en-us/engine/6000.7/manual/building-and-publishing/docker
- Unity Docker on GitHub Actions: https://docs.unity.com/en-us/engine/6000.7/manual/building-and-publishing/docker/github-actions
- GameCI Personal activation: https://game.ci/docs/github/activation/
