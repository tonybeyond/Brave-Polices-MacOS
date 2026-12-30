# Brave Origin — Free on macOS via Managed Policies

Reproduce the [Brave Origin](https://support.brave.app/hc/en-us/articles/38561489788173-What-is-Brave-Origin) experience on macOS **for free**, using native managed preferences — no MDM, no purchase required.

> **Brave Origin** is a stripped-down version of Brave that disables all revenue-generating and telemetry features. It is officially free on Linux only, and a one-time $60 purchase on macOS/Windows. This repo achieves the same result using macOS policy files.

---

## What gets disabled

| Feature | Policy key |
|---|---|
| Leo (AI Chat) | `BraveAIChatEnabled` → false |
| News | `BraveNewsDisabled` → true |
| Playlist | `BravePlaylistEnabled` → false |
| Rewards + Brave Ads | `BraveRewardsDisabled` → true |
| Speedreader | `BraveSpeedreaderEnabled` → false |
| P3A analytics | `BraveP3AEnabled` → false |
| Daily usage ping | `BraveStatsPingEnabled` → false |
| Crash logs / diagnostic reports | `MetricsReportingEnabled` → false |
| Email aliases | `EmailAliasesEnabled` → false |
| Talk | `BraveTalkDisabled` → true |
| Tor | `TorDisabled` → true |
| VPN | `BraveVPNDisabled` → true |
| Wallet + Web3 domains | `BraveWalletDisabled` → true |
| Wayback Machine | `BraveWaybackMachineEnabled` → false |
| Web Discovery Project | `BraveWebDiscoveryEnabled` → false |

## Extra privacy settings

These are not part of Brave Origin, but the script enforces them too:

| Setting | Policy key |
|---|---|
| Redirect Google AMP pages to the original site | `BraveDeAmpEnabled` → true |
| Skip known tracking redirects (debouncing) | `BraveDebouncingEnabled` → true |
| Limit fingerprinting based on language preferences | `BraveReduceLanguageEnabled` → true |
| Stop WebRTC from exposing your IP address outside a proxy | `WebRtcIPHandling` → `disable_non_proxied_udp` |

> **Video calls:** the WebRTC setting can degrade or block calls in Meet, Teams, Discord and similar sites. To opt out, remove the `WebRtcIPHandling` line from the script before running it. If you already ran it, also delete the key:
>
> ```bash
> sudo plutil -remove WebRtcIPHandling "/Library/Managed Preferences/com.brave.Browser.plist"
> sudo killall cfprefsd
> ```
>
> Then restart Brave.

## What is preserved

- ✅ Brave Sync
- ✅ Chrome extension support (Chrome Web Store)
- ✅ Brave Shields (adblock, fingerprinting protection, HTTPS upgrade)
- ✅ Automatic browser updates

---

## Quick start

```bash
git clone https://github.com/tonybeyond/Brave-Polices-MacOS.git
cd Brave-Polices-MacOS
chmod +x brave-policies-apply.sh
sudo ./brave-policies-apply.sh
```

Then open `brave://policy` in Brave — all keys should appear with status **OK**.

---

## How it works

macOS supports machine-level managed preferences at `/Library/Managed Preferences/`. Chromium-based browsers (including Brave) read policy files from this directory at startup, applying them with **Mandatory** priority — they override any user-facing settings and survive browser updates.

The script:
1. Adds all policy keys to a copy of the policy file with `plutil` (other keys already in the file are kept)
2. Sets correct ownership (`root:wheel`) and permissions (`644`), then replaces the file in one step
3. Reads every key back and stops with an error if one is wrong
4. Restarts `cfprefsd`, the macOS preferences cache, so Brave sees the new values
5. If Brave is running, asks it to quit and reopens it. It is never force-killed: if it does not quit within about 30 seconds, you are asked to restart it yourself

Use `--no-restart` to leave Brave alone. The policies then apply the next time it starts.

### Persistence caveat

On macOS Ventura and later, `/Library/Managed Preferences/` may be cleared on reboot without an active MDM enrollment. If policies disappear after a restart, set up the script as a **LaunchDaemon**:

```bash
sudo install -d -o root -g wheel -m 755 "/Library/Application Support/BravePolicies"
sudo install -o root -g wheel -m 755 brave-policies-apply.sh "/Library/Application Support/BravePolicies/"
sudo install -o root -g wheel -m 644 com.brave.policies.plist /Library/LaunchDaemons/
sudo launchctl bootstrap system /Library/LaunchDaemons/com.brave.policies.plist
```

The LaunchDaemon runs the installed copy of `brave-policies-apply.sh` at every boot, without touching Brave itself. The script must stay in a folder only root can write to, because it runs as root.

### Uninstall

```bash
sudo launchctl bootout system/com.brave.policies
sudo rm /Library/LaunchDaemons/com.brave.policies.plist
sudo rm -r "/Library/Application Support/BravePolicies"
sudo rm "/Library/Managed Preferences/com.brave.Browser.plist"
```

The first three commands only apply if you installed the LaunchDaemon. The last one removes **every** managed Brave policy, including any you added yourself. Restart your Mac, then check `brave://policy`.

---

## Manual check (no policy available)

Brave has no policy for this setting. It is off by default, so just check it in `brave://settings/privacy`:

| Setting | Value |
|---|---|
| Use Google services for push messaging | **OFF** (default) |

---

## Files

```
.
├── brave-policies-apply.sh       # Main script — apply/update all policies
├── com.brave.policies.plist      # LaunchDaemon for boot persistence
└── README.md
```

---

## Limitations

Unlike the paid Brave Origin standalone build, this approach **disables** features at runtime but does not **remove** them from the binary. The code is still present — only execution is blocked. For everyday use, the difference is purely theoretical.

---

## Compatibility

Tested on macOS Sonoma 14.x and Sequoia 15.x with Brave stable channel.  
Requires `sudo` for writing to `/Library/Managed Preferences/`.

---

## License

MIT
