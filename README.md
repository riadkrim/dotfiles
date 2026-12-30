# 🚀 Dotfiles

> An opinionated macOS workstation bootstrap for shells, development runtimes, AI tools, desktop applications, and personal configuration.

## ✨ Features

- 🍺 **Automated Homebrew setup** - Installs and manages packages with better output than `brew bundle`
- 🔗 **Symlinked dotfiles** - Keeps your configurations in sync
- ⚙️ **Optional system preferences** - Provides `macos_defaults.sh` for manual macOS customization
- 🛠️ **Runtime manager** - [mise](https://mise.jdx.dev/) manages development tools
- 🎨 **Shell customization** - Bash, Zsh, and Nushell configurations with modern tooling

## 🎯 Quick Start

Requirements: macOS, Bash, Git, and an internet connection.

> [!CAUTION]
> The installer upgrades Homebrew, requires interactive confirmations, and may request administrator access. When updating an existing destination repository, accepting the update discards its local changes with `git reset --hard`.

Run this one-liner to install everything:

```bash
/bin/bash <(curl -fsSL https://raw.githubusercontent.com/riadkrim/dotfiles/main/dotfiles_installer.sh)
```

This will:
1. Clone the repository to `~/Developer/dotfiles`
2. Install Homebrew (if not present)
3. Install all configured packages and tools
4. Set up symlinks to dotfiles
5. Configure your development environment

### 📂 Custom Installation Path

Want to install somewhere else? Just specify the path:

```bash
/bin/bash <(curl -fsSL https://raw.githubusercontent.com/riadkrim/dotfiles/main/dotfiles_installer.sh) '~/my-custom-path'
```

## 📋 What Gets Installed

### Package Managers
- **Homebrew** - System utilities, applications and their required dependencies
- **mise** - Runtime version management for Node.js, Java, Python, Ruby, Rust, uv and project-specific tools

### Development Tools
- Git, Node.js, Python, Ruby, Rust
- Modern CLI tools (eza, bat, fd, ripgrep, etc.)
- Shell tooling for Bash, Zsh, and Nushell, with Starship, Carapace, Atuin, and Zoxide

### Applications

- **Development** - Ghostty, VS Code, Zed, Android Studio, DBeaver, and more
- **Productivity** - Obsidian, Notion, Zen Browser, Syncthing, LocalSend, and more
- **AI-oriented** - Claude, OpenCode, Ollama, Jan, and more
- App Store applications via `mas`
- See [`cli_install.sh`](https://github.com/riadkrim/dotfiles/blob/main/cli_install.sh) for the complete installation list

## 🔧 Manual Installation

If you prefer to review before installing:

```bash
# Clone the repository
git clone https://github.com/riadkrim/dotfiles.git ~/Developer/dotfiles

# Review the scripts
cd ~/Developer/dotfiles

# Run the installer
./cli_install.sh
```

## Read-only package audit

Run from the repository root with Python 3.9+, Homebrew and `mas` available on PATH.
The App Store-only command needs Python and `mas`.

```bash
./cli_install.sh --audit    # Homebrew and Mac App Store
./mas_installer.sh --audit  # Mac App Store only
```

The audit uses the current architecture's installer lists. It prints findings to the terminal
without starting setup, changing packages or trust, opening the App Store, or updating retry lists.
Homebrew auto-update and automatic Spotlight indexing by `mas` are disabled during inventory checks.

- Homebrew checks include aliases, explicitly requested extras, missing or disabled packages,
  broken receipts, missing app bundles, taps, trust and explicitly named package sources.
  Dependency-only installations are excluded from extras.
- App Store checks use IDs. A matching name with a different ID is flagged for review.
  With JSON-capable `mas`, the combined audit also checks installed app bundle IDs for overlap.
  Results depend on what Spotlight and Homebrew can see.
- Exit codes are `0` for no findings, `1` for differences and `2` for an incomplete inventory.
  A package can appear in more than one category. Additional packages are informational.

Run `bash tests/install_audit.sh` and `bash tests/install_report.sh` for simulated checks.

## Installation reports and retries

Full installs load one Homebrew snapshot after tap setup. A missing entry, alias or
multi-version formula falls back to a direct version check. If Python 3 or the snapshot
is unavailable, installation continues with individual checks. New Homebrew installs
are verified directly, and targeted retries skip the bulk snapshot.

Both entry points read App Store IDs once per run and check them in memory. Neither
manager reuses inventory between runs. Use `--audit` for bundle and receipt diagnostics.

`./cli_install.sh` combines Homebrew and Mac App Store results. Run `./mas_installer.sh` for the store alone.
Each run prints elapsed time, package counts, failures and the log path. Homebrew upgrades are counted
separately because an upgraded package can also appear in the installer lists. If the inventory is
unavailable, the upgrade count is shown as `unknown`.

Logs live under `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/logs/` in a private directory per run.
Review command output for personal information before sharing a log.

| Last run | Retry failed and blocked packages |
| --- | --- |
| Combined installer | `./cli_install.sh --retry` |
| App Store only | `./mas_installer.sh --retry` |

Each entry point keeps its own retry list. Retries use the current package declarations and skip
upgrades, cleanup, dotfiles and account setup. Rerun the full installer for setup errors.
An installation exits nonzero if any package failed, a prerequisite blocked an installation,
or a setup step reported an error. A retry with nothing pending exits successfully.

## 📝 Configuration

After installation, top-level entries in `~/Developer/dotfiles/home_files/` are symlinked into your home directory with a leading dot. Existing files are moved to `~/.dotfiles.old`.

- `.bashrc` → Shell configuration
- `.aliases` → Command aliases
- `.gitconfig` → Git settings
- `.config/mise/config.toml` → Global runtime versions. Projects can override these with `mise.toml` or `.tool-versions`.
- `.config` → Application configuration
- And more...

To apply the optional macOS preferences separately:

```bash
./macos_defaults.sh
```

## Recommended Extensions for VS Code-Compatible Editors

The repository recommends the extensions below through [`.vscode/extensions.json`](.vscode/extensions.json).
Open the Extensions panel and search for `@recommended` to install them in editors that support workspace recommendations.
Extension availability depends on the editor's extension registry.

These five extensions were installed in Antigravity IDE (`agy-ide`) on December 12, 2026,
as reported by `agy-ide --list-extensions --show-versions`.
The versions record that installation. Workspace recommendations use extension IDs and allow updates.

| Extension | Extension ID | Installed version | Purpose |
| --- | --- | --- | --- |
| EditorConfig | `editorconfig.editorconfig` | 0.18.2 | Apply the repository's EditorConfig settings |
| shfmt | `mkhl.shfmt` | 1.5.2 | Format shell scripts |
| ShellCheck | `timonwong.shellcheck` | 0.48.5 | Detect shell script issues |
| Git Graph (Rust) | `neophack.git-graph-rs` | 1.0.33 | Browse the Git commit graph |
| Speedy Git | `onlineeric.speedy-git-ext` | 5.26.0 | Visualize the Git commit graph |

Shell formatting uses shfmt. The workspace discourages `foxundermoon.shell-format` to avoid overlapping formatters.

## Homebrew follow-up tasks

- [ ] Find a maintained alternative to Angry IP Scanner for local network inventory on macOS.
- [ ] Find a maintained alternative to OCLint for static analysis of C, C++ and Objective-C.

For each replacement, verify Homebrew availability and Gatekeeper compatibility on Apple Silicon.

- [ ] Install dex2jar and JADX outside Homebrew using the shared mise-managed Temurin 25 JDK.
  Verify that `d2j-dex2jar`, `jadx` and `jadx-gui` work without Homebrew's OpenJDK.
- [ ] Revisit SonarScanner during the code quality review and decide whether Intel Macs still need APKTool.

## 🤝 Contributing

Feel free to fork and customize for your own use! These dotfiles are highly personalized but may serve as inspiration.

## 📄 License

[MIT License](LICENSE) - Feel free to use and modify as needed.
