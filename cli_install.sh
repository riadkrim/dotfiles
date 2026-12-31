#!/usr/bin/env bash
# ~/.cli_install.sh
# cspell:disable
#
# Install CLI tools, applications using Homebrew
# Install dotfiles and symlinks

# Include required libraries
source ./mas_installer.sh || exit 1

if [[ $# == 1 && $1 == --audit ]]; then
	audit_mode=true
else
	report_start cli_install.sh "$@" || exit $?

	# A store-only retry should not require Homebrew or touch its packages.
	if $retrying && ! grep -q '^brew ' "$run_dir/selected"; then
		install_store_apps
		report_finish
		exit $?
	fi

	### ENVIRONMENT DETECTION ###
	txt_attr_name=$(txt_attr "$FG_COLOR_LIGHT_GREEN")
	print_title "Environment: $txt_attr_name $ENV_OS_NAME $ENV_OS_VERSION ($ENV_OS_BUILD_VERSION) | $ENV_ARCH_NAME""$reset_all\n"

	### INSTALL ###
	echo
	print_title "Install and/or update Homebrew:\n"

	brew_export_shell_environment

	if ! command -v brew &>/dev/null; then
		if $retrying || ! installer=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/master/install.sh) ||
			! /bin/bash -c "$installer" || ! brew_export_shell_environment || ! command -v brew &>/dev/null; then
			report_error "Homebrew unavailable. Run the full installer."
			# Preserve the previous retry list if bootstrap fails.
			preserve_retry=true
			report_finish
			exit 1
		fi
	elif ! $retrying; then
		if run_logged brew update; then
			updated=unknown
			before_ok=false
			brew list --versions > "$run_dir/before" 2>> "$log_file" && before_ok=true
			run_logged brew upgrade || report_error "Homebrew upgrade failed"
			if $before_ok && brew list --versions > "$run_dir/after" 2>> "$log_file"; then
				updated=$(awk 'FILENAME == ARGV[1] {old[$1]=$2; next}
					$1 in old && old[$1] != $2 {n++} END {print n+0}' "$run_dir/before" "$run_dir/after")
			fi
		else
			report_error "Homebrew update failed. Upgrade skipped."
		fi
	fi

fi

### NOGO APPS/TOOLS & WHY ###
# "android-file-transfer"   // Using alternative: OpenMTP / AndroidFileSync
# "angry-ip-scanner"        // Homebrew disabled this cask on 2026-09-01 after a Gatekeeper check failed.
# "arc"                     // Using alternative: Zen
# "asdf"                    // Using alternative: mise
# "atom"                    // Using alternative: VSCode
# "bluesnooze"              // Using alternative: vorssaint
# "blobsaver"               // Deprecated: saving blobs is obsolete on modern iOS & disabled in Homebrew
# "brackets"                // Using alternative: VSCode
# "brave-browser"           // Using alternative: Zen
# "cakebrew"                // Using alternative: applite
# "cheatsheet"              // Using alternative: Keyclu
# "cmux"                    // Using alternatives: Ghostty, Rex, and herdr
# "dash3"                   // No more available in repo
# "diff-so-fancy"           // Using alternative: git-delta
# "dozer"                   // Using alternative: Hidden Bar via Homebrew
# "flux"                    // Using alternative: Night Shift built into macOS 10.12.4+ (Sierra +)
# "gemini-cli"              // Using alternative: antigravity-cli
# "google-chrome"           // Using alternative: Zen
# "impactor"                // Disabled: Discontinued upstream
# "jd-gui"                  // Unidentified developer (signature), no permission
# "keepingyouawake"         // Using alternative: vorssaint
# "logseq"                  // Using alternative: Obsidian
# "macdown"                 // Using alternative: macdown-3000
# "monitorcontrol"          // Using alternative: vorssaint
# "neofetch"                // Using alternative: fastfetch (neofetch discontinued upstream)
# "oclint"                  // Homebrew disabled this cask on 2026-09-01 after a Gatekeeper check failed.
# "openssh"                 // OpenSSH does not support 'UseKeychain' option introduced in macOS 10.12.2+
#                           // To use this version, add "IgnoreUnknown UseKeychain" in config file before using it.
# "opera"                   // Using alternative: Zen
# "quicklookapk"            // Disabled: Discontinued upstream
# "realm-studio"            // Deprecated legacy software since acquisition by MongoDB
# "rectangle"               // Using alternative: Window tiling built into macOS 15+ (Sequoia +)
# "slack"                   // Installed via mas
# "swiftlint"               // Requires Xcode App
# "tftpserver"              // No more available in repo
# "the-unarchiver"          // Using mas
# "vagrant"                 // On demand
# "vagrant-manager"         // Runs with Vagrant

installation_section "Register Brew Taps:\n"
taps=(
	"can1357/tap"
	"nolight132/tap"
	"openai/tools"
	"santosh7017/androidfilesync"
	"xykong/tap"
)
package_group tap taps[@]

# Retry lists are small. Avoid a full inventory scan for targeted repairs.
brew_inventory=()
if ! $audit_mode && ! $retrying; then
	load_brew_inventory
fi

installation_section "Install Shells:\n"
shells=(
	"bash"
	"bash-completion@2"
	"bash-preexec"							# Bash pre-execution hook for Zsh-like 'precmd' functionality
	"nushell"
	"zsh"
)
package_group brew shells[@]

installation_section "Install cli tools\n"
cli_tools=(
	"1password-cli"
	"aria2"											# Download utility
	"atuin"											# A modern, easy-to-use shell history manager
	"autoconf"
	"bat"												# Cat with syntax highlighting and Git integration
	"beads"											# Distributed graph issue tracker for AI agents (bd)
	"binutils"
	"carapace"									# A shell autocomplete library
	"coreutils"
	"curl"											# Get a file from HTTP(s)/FTP servers
	"dav1d"											# AV1 decoder
	"ed"
	"exiftool"									# Read and write EXIF metadata
	"eza"												# ls replacement
	"fastfetch"									# Fast and customizable system info tool (written in C)
	"fd"												# Simple, fast and user-friendly alternative to find
	"ffmpeg"										# Audio/Video converter and manipulator
	"findutils"
	"folderify"									# Create macOS styled folder with icon
	"fzf"												# Command-line fuzzy finder written in Go
	"gawk"
	"gnu-indent"
	"gnu-sed"
	"gnu-tar"
	"gnu-which"
	"gnupg"
	"graphviz"
	"grep"
	"gzip"
	"krunkit"										# Start macOS Hypervisor framework virtual machines using the libkrun platform
	"librsvg"										# SVG rendering library
	"mac-cleanup-go"						# Cleanup macOS caches and temporary files using TUI
	"mailsy"										# Generate temporary email address
	"mas"
	"media-info"								# Display information about media files
	"mole"											# Deep clean and optimize your Mac
	"mpv"												# Media player
	"neovim"										# Vim-fork focused on extensibility and agility
	"rclone"										# Rsync for cloud storage
	"rg"												# Search tool, rg stands for ripgrep
	"rsync"											# Remote file synchronization tool (fast incremental file transfer)
	"rsyncy"										# Status/progress bar for rsync
	"screen"
	"spicetify-cli"							# Take control of the Spotify client
	"sshs"											# Graphical command-line client for SSH
	"starship"									# Cross-shell prompt for astronauts
	"syncthing"									# Open-source continuous file synchronization application
	"tart"											# macOS and Linux VMs on Apple Silicon
	"tlrc"											# Official tldr , Simplified and community-driven man pages
	"tmux"											# Terminal multiplexer
	"topgrade"									# Upgrade all the things
	"tpm"												# Plugin manager for tmux
	"tree"
	"tuios"											# Terminal UI OS (Terminal Multiplexer)
	"yt-dlp"										# Audio/Video downloader
	"zellij"										# A modern, extensible terminal multiplexer
	"zoxide"										# Shell extension to navigate filesystem faster
)
package_group brew cli_tools[@]

if ! $audit_mode && ! $retrying; then
	for tool in atuin zoxide; do
		init_dir="$HOME/.local/share/$tool"
		if ! mkdir -p "$init_dir"; then
			report_error "Cannot create $init_dir"
			continue
		fi
		if [[ $tool == atuin ]]; then
			init_args=(init nu)
		else
			init_args=(init nushell --cmd cd)
		fi
		if ! command -v "$tool" >/dev/null || ! "$tool" "${init_args[@]}" > "$run_dir/$tool.nu" 2>> "$log_file" ||
			! cp "$run_dir/$tool.nu" "$init_dir/init.nu"; then
			touch "$init_dir/init.nu"
			report_error "Could not initialize $tool for Nushell"
		fi
	done
fi

installation_section "Install developer cli tools\n"
developer_tools=(
	"beekeeper-studio"					# SQL editor and database manager
	"navicat-premium-lite"			# Database development and administration tool
	"tableplus"									# Modern, native tool for relational databases
	"ack"
	"android-cli"								# CLI for Android app development with AI agents
	"android-commandlinetools"	# Android Command-line tools for building and debugging apps
	"ansifilter"								# Strip or convert ANSI codes into HTML, (La)Tex, RTF, or BBCode
	"boost"
	"carthage"
	"chisel"
	"composer"
	"crane"											# Inspect and manage images in container registries
	"diffutils"
	"docker"										# Pack, ship and run any application as a lightweight container
	"file-formula"
	"firebase-cli"							# Firebase command line tools
	"flutter"										# UI toolkit for building applications for mobile, web and desktop
	"gh"												# GitHub command-line tool
	"git"
	"git-delta"									# A viewer for git and diff output
	"git-extras"								# Small git utilities
	"git-filter-repo"						# Rewrite git repository history
	"gitleaks"									# Audit git repos for secrets
	"git-lfs"
	"git-quick-stats"
	"gnutls"
	"grc"												# Colorize logfiles and command output
	"harper"										# Grammar checker for developers
	"hunk"											# Git hunks with syntax highlighting
	"httpie"
	"ios-deploy"								# CLI to Install and debug iPhone apps
	"jq"
	"mise"											# Polyglot runtime manager
	"mitmproxy"
	"mkcert"										# Simple tool to make locally-trusted development certificates
	"notation"									# Sign and verify container images and other OCI artifacts
	"nss"												# Libraries for security-enabled client and server applications
	"ocaml"
	"pinentry-mac"
	"podman"										# Tool for managing OCI containers and pods
	"perl"
	"scrcpy"										# Display and control Android devices
	"semgrep"										# Static analysis tool for finding bugs and security vulnerabilities
	"shellcheck"								# Static analysis and linter for shell scripts
	"swift-format"							# Formatting technology for Swift source code
	"swiftlint"									# Tool to enforce Swift style and conventions
	"svn"
	"tig"
	"tuist"											# Manage Xcode projects
	"vercel"										# Deploy and manage Vercel projects
	"vim"
	"watch"
	"watchman"
	"wdiff"
	"wget"
	"worktrunk"									# Git worktree manager for multi-task workflows
	"xcbeautify"								# Little beautifier tool for xcodebuild
	"xcode-build-server"				# Build server for integrating Xcode with sourcekit-lsp
	"xcodegen"									# Generate Xcode project from a spec file
	"xcodes"										# Manage multiple versions of Xcode
	"yazi"											# Modern, lightweight, and fast terminal file manager
)
package_group brew developer_tools[@]

installation_section "Update built-in macOS tools to last GNU version\n"
built_in_update=(
	"emacs"
	"gpatch"
	"m4"
	"make"
	"nano"
)
package_group brew built_in_update[@]

installation_section "Update non-GNU commands\n"
non_gnu=(
	"less"
)
package_group brew non_gnu[@]

installation_section "Install Image Tools\n"
image_tools=(
	"fftw"
	"graphicsmagick"
	"imagemagick"
)
package_group brew image_tools[@]

installation_section "Install Browsers (Cask)\n"
cask_browsers=(
	"blisk"											# Chromium based web browser (Developer-oriented browser)
	"firefox"										# Mozilla Web Browser
	"helium-browser"						# Chromium-based web browser (Privacy Focus)
	"responsively"							# Responsive web development Browser (Electron based)
	"search-browser"						# WebKit-based web browser
	"thebrowsercompany-dia"			# Chromium based web browser (AI Focused, The Browser Company)
	"tor-browser"								# Web Browser focusing on Security
	"zen"												# Zen Browser
)
package_group brew cask_browsers[@] --cask

installation_section "Install AI Apps (Cask)\n"
ai_apps=(
	"agent-orchestrator"				# Orchestrator for running parallel coding agents
	"antigravity"								# Google Antigravity — agent orchestration platform
	"antigravity-ide"						# Antigravity IDE — AI coding agent IDE (agy-ide)
	"anythingllm"								# Chat with any LLM
	"chatgpt"										# OpenAI's ChatGPT desktop app
	"claude"										# Anthropic's official Claude AI desktop app
	"claude-code"								# Anthropic's Terminal-based AI coding assistant
	"codex"											# OpenAI's terminal-based AI coding agent
	"conductor"									# Claude code parallelisation
	"cuadriver"									# Background desktop automation driver for AI agents (cua-driver)
	"google-gemini"							# Google's official Gemini AI desktop app
	"herdr-app"									# Desktop workspace for terminals and coding agents
	"jan"												# Offline AI chat tool
	"kimi"											# AI chat assistant from Moonshot
	"lm-studio"									# Discover, download, and run local LLMs
	"ollama-app"								# Discover, download, and run local LLMs
	"onlook"										# Open-Source AI-First Design tool
	"opcode"										# Claude Code desktop companion
	"opencode-desktop"					# Open-Source AI coding assistant (Electron based)
	"openusage"									# AI usage tracker for Claude Code, Cursor, Codex, Copilot and more
	"perplexity"								# AI-powered answer engine with Personal Computer agent
	"trae"											# AI code editor
	"void"											# Open-Source AI code editor
)
package_group brew ai_apps[@] --cask

installation_section "Install AI Tools (CLI)\n"
ai_tools=(
	"antigravity-cli"						# Antigravity CLI — terminal interface for agents (agy)
	"herdr"											# Agent multiplexer that lives in your terminal
	"omp"												# Coding agent with the IDE wired in
	"anomalyco/tap/opencode-v2"			# Open-Source AI coding assistant
	"pi-coding-agent"						# AI agent toolkit / coding agent from the command-line
	"skills"										# Open agent skills ecosystem CLI (skills.sh)
)
package_group brew ai_tools[@]

installation_section "Install Speech & Voice Apps (Cask)\n"
speech_apps=(
	"fluidvoice"								# Offline voice-to-text dictation app with AI enhancement
	"typewhisper"								# Speech-to-text and AI text processing
)
package_group brew speech_apps[@] --cask

installation_section "Install Applications (Cask)\n"
ui_apps=(
	"android-studio"
	"androidfilesync"						# Android file transfer and management over WiFi or USB
	"anydesk"
	"appcleaner"
	"applite"										# User-friendly GUI app for Homebrew
	"asset-catalog-tinkerer"
	"aya"												# Android ADB desktop app
	"beeper"										# Universal chat app powered by Matrix
	"calibre"										# E-book reader and manager
	"charles"										# Web debugging Proxy application
	"coconutbattery"						# Battery status and monitoring
	"dbeaver-community"
	"dbngin"
	"deezer"										# Music streaming service
	"devcleaner"								# Xcode cache cleaner
	"devtoys"										# Common development utilities
	"discord"										# Chat and messaging app
	"easyfind"									# Find files and folders quickly
	"etcher"							# Flash OS images to SD cards and USB drives
	"figma"
	"finetune"									# Per-application volume mixer and audio router
	"flixtools"
	"fork"
	"ghostty"										# Modern, lightweight, and fast terminal emulator
	"gitbutler"									# Git client for simultaneous branches
	"gitup-app"									# Git interface focused on visual interaction
	"grok-build-app"					# Write, edit, and chat about your code with AI
	"hammerspoon"								# macOS automation tool
	"handbrake-app"							# Open-source video transcoder
	"harper-desktop"						# Grammar checker for developers
	"hiddenbar"									# Customizable menu bar for macOS
	"iina"											# Media player
	"iloader"										# iOS sideloading companion
	"imageoptim"								# Image optimizer to a smaller size
	"intellij-idea-oss"
	"ios-app-signer"						# Signing iOS apps with a developer account
	"iptvnator"									# Open-source IPTV, m3u and m3u8 player
	"iterm2"
	"itsycal"										# Menu bar calendar
	"jdownloader"								# Download manager
	"jordanbaird-ice"						# Menu bar manager
	"keka"											# File archiver
	"keycastr"
	"keyclu"
	"kid3"											# Audio tagger focusing on efficiency
	"languagetool-desktop"			# Grammar, spelling and style suggestions
	"latest"										# Shows latest app updates
	"localsend"									# Open-source cross-platform alternative to AirDrop
	"lulu"											# Open-source firewall to block unknown outgoing connections
	"maccy"
	"macdown-3000"							# Markdown editor with live preview and syntax highlighting
	"maciasl"
	"macshot"												# Screenshot tool
	"miro"											# Realtime collaborative whiteboard app
	"mist"											# Utility to downloads macOS firmwares and installers
	"ngrok"											# Reverse proxy, secure introspectable tunnels to localhost
	"notion"
	"obsidian"
	"onyx"											# System maintenance and more
	"openmtp"										# Android file transfer
	"pearcleaner"								# Remove apps & leftover files
	"podman-desktop"						# Desktop interface for Podman
	"postman"										# API platform for building and using APIs
	"proxyman"
	"puremac"										# Application manager and system cleaner
	"raindropio"								# All-in-one bookmark manager
	"rapidapi"									# HTTP client that helps testing and describing APIs
	"raycast"										# Spotlight replacement
	"react-native-debugger"
	"rocket"										# Emoji picker
	"signal"
	"silentknight"
	"sloth"
	"nolight132/tap/sonora"			# Music streaming client
	"sourcetree"
	"spacedrive"								# Open-source cross-platform file explorer
	"spotify"
	"rustdesk"									# Remote desktop software
	"switchhosts"							# Manage and switch hosts profiles
	"syncthing-app"							# Real-time continuous file synchronization GUI
	"thorium"										# Epub reader
	"thunderbird"								# Email client
	"transmission"							# BitTorrent client
	"transnomino"								# Batch rename utility
	"Upscayl"										# AI image upscaler
	"utm"												# Virtual machines
	"virtualbuddy"							# Virtualization tool for macOS and Linux
	"visual-studio-code"				# Microsoft VS Code
	"vlc"
	"vorssaint"									# Menu bar toolkit (keep-awake, system monitor, volume mixer)
	"warp"											# Rust-based terminal
	"wezterm"										# GPU-accelerated cross-platform terminal emulator and multiplexer
	"whatsapp"									# WhatsApp Messenger
	"wwdc"
	"xattred"
	"xcodes-app"								# CLI to Manage multiple versions of Xcode
	"xnconvert"									# Image-converter and resizer tool
	"xykong/tap/flux-markdown"	# Markdown previewer
	"yaak"											# REST, GraphQL and gRPC client
	"zed"												# Multiplayer code editor
	"zeplin"
)
package_group brew ui_apps[@] --cask

installation_section "Install QuickLook Plugin (Cask)\n"
ql_plugins=(
	"qlmarkdown"
	"provisionql"
	"syntax-highlight"					# Syntax highlighting for QuickLook
)
package_group brew ql_plugins[@] --cask

installation_section "Install ScreenSavers (Cask)\n"
screensavers=(
	"aerial"													# Apple TV Aerial screensaver
	"fliqlo"													# Flip clock screensaver
)
package_group brew screensavers[@] --cask

installation_section "Install Fonts (Cask)\n"
fonts=(
	"font-noto-nerd-font"							# NotoMono Nerd Font + Mono/Propo
	"font-roboto-mono-nerd-font"			# RobotoMono Nerd Font (default) + Mono/Propo
	"font-dejavu-sans-mono-nerd-font"	# DejaVuSansM Nerd Font + Mono/Propo
	"font-hack-nerd-font"							# Hack Nerd Font + Mono/Propo
	"font-geist-mono-nerd-font"				# GeistMono Nerd Font + Mono/Propo
	"font-fira-mono-nerd-font"				# FiraMono Nerd Font + Mono/Propo
	"font-meslo-lg-nerd-font"					# MesloLGL Nerd Font / MesloLGLDZ Nerd Font / MesloLGM Nerd Font / MesloLGMDZ Nerd Font / MesloLGS Nerd Font / MesloLGSDZ Nerd Font (+ Mono/Propo)
	"font-lilex-nerd-font"						# Lilex Nerd Font + Mono/Propo
	"font-ubuntu-mono-nerd-font"			# UbuntuMono Nerd Font + Mono/Propo
)
package_group brew fonts[@] --cask

installation_section "Install Cask packages with user action required\n"
action_required=(
	"docker-desktop"									# Requires Password | App to build and share containerised applications
	"karabiner-elements"							# Requires Password | Keyboard customizer for macOS
	"oversight"												# Requires Password | Monitors computer mic and webcam
	"sdformatter"											# Requires Password | Formatter for SD cards
	"sf-symbols"											# Requires Password | Apple SF Symbols app
)
package_group brew action_required[@] --cask

installation_section "Drivers and other Hardware apps (Cask)\n"
drivers=(
	"logi-options+"										# Logitech Options+
)
if [[ "$ENV_ARCH_NAME" == "$ENV_ARCH_ARM64" ]]; then
	drivers+=("whatcable") # USB-C cable diagnostics
fi
package_group brew drivers[@] --cask

### ARCH TARGET APPS/TOOLS ###
installation_section "Install x86_64 arch tools & apps:\n"
arch_x86_64_only=(
	"clementine"
	"sonarqube"												# Requires Java
	"sonar-completion"								# Runs with sonarqube
)
arch_rosetta_compat=(
	"charles"
	"geektool"
	"mkvtoolnix-app"									# Create, alter and inspect Matroska files (MKV)
	"mkvtools"												# Create and edit Matroska files (MKV)
	"stremio"													# Media streaming client
)

if [ "$ENV_ARCH_NAME" == "$ENV_ARCH_X86_64" ]; then
	installation_section "Install x86_64 arch tools & apps:\n"
	package_group brew arch_x86_64_only[@]

	# If arch is emulated
	if [ "$(sysctl -in sysctl.proc_translated)" = "1" ]; then
		installation_section "Install Rosetta apps:\n"
		package_group brew arch_rosetta_compat[@]
	fi
fi

if $audit_mode; then
	audit_packages all
	exit $?
fi

if ! $retrying; then
	if (( failed || skipped || ${#errors[@]} )); then
		print_warning "Preserving the Homebrew cache after errors."
	elif run_logged brew cleanup -s; then
		if cache=$(brew --cache) && [[ -n $cache && $cache != / ]]; then
			rm -rf "$cache" || report_error "Homebrew cache removal failed"
		else
			report_error "Homebrew cache path unavailable"
		fi
	else
		report_error "Homebrew cleanup failed"
	fi

	echo
	print_title "Refreshing brew environment variables...\n"
	# From shell.utils: Refresh brew environment variables (specifically ANDROID_HOME)
	if _export_brew_packages_environment 2> /dev/null; then
		echo "Environment variables refreshed successfully."
	else
		report_error "Failed to refresh environment variables."
	fi

	echo
	print_title "Dotfiles installation\n"
	dotfiles_symlink "home_files" || report_error "dotfiles_symlink failed"
	vscode_family_keybindings_symlink || report_error "vscode_family_keybindings_symlink failed"

	echo
	print_title "Update user default Shell (Requires Password):\n"
	add_acceptable_shell "$(command -v bash)" default || report_error "add_acceptable_shell failed"
	add_acceptable_shell "$(command -v zsh)" || report_error "add_acceptable_shell failed"

	# Install global defaults from ~/.config/mise/config.toml without rewriting pins.
	if command -v mise &> /dev/null; then
		echo
		print_title "Install mise tools\n"
		_init_mise bash
		if (cd "$HOME" && run_logged mise install); then
			register_mise_java || report_error "Could not register the global mise JDK with macOS."
		else
			report_error "mise install failed. JDK registration skipped."
		fi
	else
		report_error "Skipping runtime installation. Install mise with 'brew install mise'."
	fi

	echo
	print_title "Install Android Development Environment\n"
	configure_gradle_jdks || report_error "Could not disable automatic Gradle JDK downloads."
	install_android_env || report_error "install_android_env failed"

	echo
	print_title "Git author information\n"
	if ./git_user_setup.sh; then
		if command -v dolt &> /dev/null; then
			./dolt_user_sync.sh || report_error "Dolt author setup did not complete"
		fi
	else
		report_error "Git author setup did not complete"
	fi

fi

install_store_apps
report_finish
