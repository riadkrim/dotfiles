#!/usr/bin/env bash
# ~/.mas_installer.sh
# cspell:disable
#
# Install macOS applications from the App Store using 'mas' command line tool

# Include required libraries
source ./install_helper.sh || exit 1
source ./install_report.sh || exit 1

audit_mode=false
audit_items=()

# Route declarations through the same architecture checks in both modes.
package_group() {
	local manager=$1 group=$2
	shift 2
	if $audit_mode; then
		local item
		[[ $1 == --cask ]] && manager=cask
		for item in "${!group}"; do
			audit_items+=("$manager:$item")
		done
	else
		case $manager in
			tap) brew_register_taps "$group" ;;
			brew) brew_batch_install "$group" "$@" ;;
			mas) mas_batch_install "$group" ;;
		esac
	fi
}

installation_section() {
	if ! $audit_mode; then
		echo
		print_title "$1"
	fi
}

audit_packages() {
	store_groups || return 2
	python3 -B ./install_audit.py "$1" "${audit_items[@]}"
}

install_store_apps() {
	if $retrying && ! grep -q '^mas ' "$run_dir/selected"; then
		return 0
	fi
	local mas_blocker=""
	if ! command -v mas &>/dev/null; then
		mas_blocker="mas unavailable"
	elif ! read -rn 1 -p "Press any key to launch the App Store " ||
		! open -a "App Store" ||
		! read -rn 1 -p "Sign in, then press any key to continue "; then
		mas_blocker="App Store setup interrupted"
	elif ! mas list > "$run_dir/mas-list" 2>> "$log_file"; then
		mas_blocker="mas list failed"
	fi

	store_groups
}

store_groups() {
	local status=0
	installation_section "Install Apps\n"
	mas_apps=(

		# Unused
		# "1333542190"    # 1Password 7 | Install 1Password 8 from website
		# "803453959"     # Slack | Install from website

		# Tools
		"425424353"  # The Unarchiver
		"905953485"  # NordVPN: VPN Fast & Secure
		"1436994560" # Portal - Escape into Nature
		"1090488118" # Gemini 2: The Duplicate Finder
		"375589283"  # Parcel - Delivery Tracking
		"290986013"  # Deliveries: a package tracker
		"1056643111" # Clocker
		"1295203466" # Windows App

		# Developer
		"640199958"  # Apple Developer
		"1496833156" # Swift Playgrounds
		"1450874784" # Transporter
		"1287239339" # ColorSlurp
		"1499227284" # Push Hero - Test Notifications
		"1625396347" # ntfy
		"6737813684" # DataScout for SwiftData
		"6475956137" # Grab2Text
		"899247664"  # TestFlight
		"693112260"  # Sim Daltonism
		"1451685025" # WireGuard
		"1545870783" # Color Picker

		# Productivity
		"409183694"  # Keynote
		"1274495053" # Microsoft To-Do
		"409203825"  # Numbers
		"409201541"  # Pages
		"1278508951" # Trello (rosetta)
		"6469021132" # PDFgear - PDF Editor & Reader

		# Reference
		"430255202" # MacTracker
		"302584613" # Amazon Kindle
		"1615798039" # ReadKit

		# Communication
		"1176895641" # Spark – Email App by Readdle
		"747648890"  # Telegram

		# Media
		"408981434"  # iMovie
		"461369673"  # Vox-Mp3-Flac-Music-Player
		"1621435983" # AnyEXIF
		"953286746"  # Darkroom - Photo Editor
		"1514817810" # Poolsuite FM
		"933627574"  # Silicio Mini Player + Widgets
		"1500855883" # CapCut - Photo & Video Editor
		"1294126402" # HEIC Converter - Convert HEIC to JPEG & PNG

		# Safari Extensions
		"1440147259" # AdGuard-For-Safari

		# Customization
		"1284863847" # Unsplash Wallpapers
		"1181028777" # Flip Clock - Digital widgets
		"1039633667" # Irvue
		"1435296403" # Dynaper

		# AI & Automation
		"1586435171" # Actions
		"6753896649" # Mocolamma
		"1453273600" # Data Jar
		"6444050820" # Draw Things: Offline AI Art
		"6738511300" # Microsoft Copilot
		"6787279954" # Kassis – Dictée vocale
	)
	package_group mas mas_apps[@] || status=1

	rosetta_apps=(
		"935235287"  # Encrypto-Secure-Your-Files (rosetta)
		"407963104"  # Pixelmator-Classic (rosetta)
		"568494494"  # Pocket (rosetta)
		"512204619"  # Radiant Defense (rosetta)
		"592679713"  # GitStatX (rosetta)
	)

	if [ "$ENV_ARCH_NAME" == "$ENV_ARCH_X86_64" ]; then
		# If arch is emulated
		if [ "$(sysctl -in sysctl.proc_translated)" = "1" ]; then
			installation_section "Install Rosetta Apps\n"
		fi
		package_group mas rosetta_apps[@] || status=1
	fi
	return "$status"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
	if [[ $# == 1 && $1 == --audit ]]; then
		audit_mode=true
		audit_packages mas
		exit $?
	fi
	report_start mas_installer.sh "$@" || exit $?
	install_store_apps
	report_finish
fi
