# iBaal Reso

**iOS Resolution Changer** — a rebranded build of the original `67` project.

> **Original project / upstream source:** https://github.com/raad67/67  
> **Original releases:** https://github.com/raad67/67/releases

This repository contains the iBaal Reso-branded source based on the upstream project above. The app's resolution-changing functionality is derived from that project; this README does not claim iBaal Reso is the original author or upstream project.

## Branding

- App name: **iBaal Reso**
- Bundle identifier: `ibaal.reso27`
- Contact: [WhatsApp 085359220642](https://wa.me/6285359220642)

## Features

- Read device resolution
- Set a custom resolution
- iPhone and iPad resolution presets
- Back up the original display configuration
- Restore the original display configuration

## Build with GitHub Actions

1. Upload the contents of this repository to your GitHub repository's `main` branch.
2. Make sure `.github/workflows/build-unsigned-ipa.yml` is present in the repository.
3. Open the **Actions** tab.
4. Select **Build iBaal Reso IPA** and run the workflow, or push a commit to `main`.
5. When the run completes, download the `iBaal-Reso-unsigned-ipa` artifact.
6. Sign the unsigned IPA with a compatible signing tool before installing it on an iPhone.

## Usage

1. Open **iBaal Reso**.
2. Import your Airlift pairing file.
3. Read the device resolution.
4. Choose a preset or enter a custom resolution.
5. Apply the change and follow the app's instructions.

## Disclaimer

Use at your own risk. Changing display configuration can affect device usability. Keep a backup of the original display configuration before applying changes.

## Upstream attribution

The upstream source code and original project belong to their respective author(s):

- **Project:** [raad67/67](https://github.com/raad67/67)
- **Original author profile:** [@15iwx on X](https://x.com/15iwx?s=11)

Please review the upstream repository's license and terms before redistributing modified source code. This rebranding does not transfer ownership of the upstream code.
