#!/usr/bin/env bash
# ~/.install_helper.sh
# cspell:disable
#
# Utilities to manage install and uninstall

# Include required libraries
source ./std.sh
source ./pretty-print.sh
source ./home_files/shell.utils

# brew_export_shell_environment
# Attempt to detect the right command path to export brew shell environments
#
brew_export_shell_environment() {
	# Brew is installed on different path following architecture
	# Check that brew exist in preferred location
	local BREW_CMD_X86_64="/usr/local/bin/brew"
	local BREW_CMD_ARM64="/opt/homebrew/bin/brew"

	if command -v "$BREW_CMD_X86_64" &> /dev/null; then
		eval "$($BREW_CMD_X86_64 shellenv)"
	elif command -v "$BREW_CMD_ARM64" &> /dev/null; then
		eval "$($BREW_CMD_ARM64 shellenv)"
	fi
}

# brew_register_taps()
# Register Homebrew taps and trust them for Homebrew tap-trust security
brew_register_taps() {
	if [[ $# -ne 1 || -z "$1" ]]; then
		echo "${FUNCNAME[0]}() :: bad_arguments"
		false
		return "$EXIT_FAILURE"
	fi

	declare -a taps=("${!1}")

	if [ ${#taps[@]} -eq 0 ]; then
		print_warning "No taps to register."
		return 0
	fi

	local tap status=0
	blocked_taps=()
	for tap in "${taps[@]}"; do
		if $retrying && ! grep -Fq "brew $tap/" "$run_dir/selected"; then
			continue
		fi
		if ! run_logged brew tap "$tap" ||
			{ brew trust --help &>/dev/null && ! run_logged brew trust "$tap"; }; then
			report_error "Tap setup failed for $tap"
			blocked_taps+=("$tap")
			status=1
		fi
	done
	return "$status"
}

# Bash 3.2 has indexed arrays only. Keep the snapshot in this process.
# A miss is never conclusive: installs can add dependencies during the run.
load_brew_inventory() {
	brew_inventory=()
	local snapshot row
	if command -v python3 >/dev/null && [[ -r ./install_inventory.py ]] &&
		snapshot=$(set -o pipefail; brew info --json=v2 --installed | command python3 -IB ./install_inventory.py) 2>> "$log_file"; then
		while IFS= read -r row; do
			[[ -n $row ]] && brew_inventory+=("$row")
		done <<< "$snapshot"
	else
		print_warning "Homebrew snapshot unavailable. Using individual checks."
	fi
}

cached_brew_version() {
	local key="$1:$2 " row
	for row in "${brew_inventory[@]}"; do
		if [[ $row == "$key"* ]]; then
			printf '%s\n' "${row#* }"
			return 0
		fi
	done
	return 1
}

load_mas_inventory() {
	local listing id rest
	mas_ids=" "
	listing=$(mas list 2>> "$log_file") || return 1
	while read -r id rest; do
		[[ $id =~ ^[0-9]+$ ]] && mas_ids+="$id "
	done <<< "$listing"
	return 0
}

# is_brew_package_installed()
# Check if a brew package is already installed
# brew command must be installed
# @param1 required, Package name, or package name with flags
# @param2+ optional, additional brew flags (e.g. --cask or --formula)
# @return: The version number of the package if its installed
function is_brew_package_installed {
	if [[ $# -lt 1 || -z "$1" ]]; then
		echo "${FUNCNAME[0]}() :: bad_arguments"
		false
		return "$EXIT_FAILURE"
	fi

	local -a package_tokens
	read -r -a package_tokens <<< "$1"
	package_tokens+=("${@:2}")
	local is_cask=0
	local is_formula=0
	local target_name=""

	for token in "${package_tokens[@]}"; do
		if [[ "$token" == "--cask" ]]; then
			is_cask=1
		elif [[ "$token" == "--formula" ]]; then
			is_formula=1
		elif [[ "$token" != -* ]]; then
			target_name="$token"
		fi
	done

	if [[ -z "$target_name" ]]; then
		false
		return 1
	fi

	# If the package is under homebrew/cask/..., treat as cask
	if [[ "$target_name" =~ ^homebrew/cask/ ]]; then
		is_cask=1
	fi

	if [[ ${verify_live:-false} != true ]] && (( ${#brew_inventory[@]} )); then
		if (( ! is_cask && ! is_formula )) && cached_brew_version brew "$target_name"; then
			return 0
		fi
		if (( ! is_cask )) && cached_brew_version formula "$target_name"; then
			return 0
		fi
		if (( ! is_formula )) && cached_brew_version cask "$target_name"; then
			return 0
		fi
	fi

	local check_name="${target_name##*/}"

	local result
	local flags=()
	if (( is_cask )); then
		flags=(--cask)
	elif (( is_formula )); then
		flags=(--formula)
	fi
	if ! result=$(brew list "${flags[@]}" --versions "$check_name" 2>/dev/null) || [[ -z $result ]]; then
		# Some CLI tools are distributed as casks without an explicit --cask.
		(( is_formula || is_cask )) && return 1
		result=$(brew list --cask --versions "$check_name" 2>/dev/null) || return 1
	fi
	[[ -n $result ]] || return 1
	printf '%s\n' "${result#* }"
}

brew_package_install() {
	local name=$1 version tap trust_flag=--formula
	local tokens=()
	read -r -a tokens <<< "$name"
	shift
	selected brew "$name" || return 0
	print_package_status "$name" Processing "$FG_COLOR_YELLOW" "Checking installation..."
	for tap in "${blocked_taps[@]}"; do
		if [[ $name == "$tap/"* ]]; then
			package_result brew "$name" Skipped "Tap unavailable: $tap"
			return 1
		fi
	done
	if [[ $name == */*/* && $name != homebrew/* ]] && brew trust --help &>/dev/null; then
		[[ " $* " == *" --cask "* ]] && trust_flag=--cask
		if ! brew trust "$trust_flag" "$name" >> "$log_file" 2>&1; then
			package_result brew "$name" Failed "Trust failed"
			return 1
		fi
	fi
	if version=$(is_brew_package_installed "$name" "$@"); then
		package_result brew "$name" Already "$version"
	elif ! brew install "${tokens[@]}" "$@" >> "$log_file" 2>&1; then
		package_result brew "$name" Failed "brew install failed"
	elif version=$(verify_live=true is_brew_package_installed "$name" "$@"); then
		# Cache the verified result only for the same declaration type.
		local kind=brew
		[[ " $* " == *" --cask "* ]] && kind=cask
		[[ " $* " == *" --formula "* ]] && kind=formula
		brew_inventory+=("$kind:$name $version")
		package_result brew "$name" Installed "$version"
	else
		package_result brew "$name" Failed "Installation could not be verified"
	fi
}

brew_batch_install() {
	[[ -n $1 ]] || return 1
	local packages=("${!1}") package status=0
	shift
	for package in "${packages[@]}"; do
		brew_package_install "$package" "$@" || status=1
	done
	return "$status"
}

mas_batch_install() {
	local packages=("${!1}") package status=0
	for package in "${packages[@]}"; do
		selected mas "$package" || continue
		if [[ -n $mas_blocker ]]; then
			package_result mas "$package" Skipped "$mas_blocker" || status=1
		elif [[ $mas_ids == *" $package "* ]]; then
			package_result mas "$package" Already "App Store"
		elif run_logged mas install "$package"; then
			mas_ids+="$package "
			package_result mas "$package" Installed "App Store"
		else
			package_result mas "$package" Failed "mas install failed" || status=1
		fi
	done
	return "$status"
}

# add_acceptable_shell()
# Add a shell path to acceptable login shells (chpass)
# @param1: required, shell path
# @param2: optional, switch parameter, if true: make shell the default one for the current user, default: false
function add_acceptable_shell {
	if [[ $# == 0 || $# -gt 2 || $1 == "" ]]; then
		echo "${FUNCNAME[0]}() :: bad_arguments"
		return "$EXIT_FAILURE"
	fi

	shell_path=$1
	make_default_shell=false
	if [[ -n $2 && ($2 == "default" || $2 == "true") ]]; then
		make_default_shell=true
	fi

	if [[ -n $shell_path ]] && ! grep -q "$shell_path" /etc/shells; then
		echo "$shell_path" | sudo tee -a /etc/shells || return 1

		# Change the current user default shell to the new one
		if $make_default_shell && command -v chsh &> /dev/null; then
			chsh -s "$shell_path"
		fi
	fi
}

# dotfiles_symlink()
# Create symbolic link for dotfiles found in arg 1, in home folder
# links are prefixed with '.'
# original files will be moved to a backup folder
function dotfiles_symlink {
	if [[ $# -ne 1 || -z "$1" ]]; then
		echo "${FUNCNAME[0]}() :: bad_arguments"
		return "$EXIT_FAILURE"
	fi

	files_location=$1
	working_directory=$(pwd)

	dotfiles_backup=".dotfiles.old"
	dotfiles=()
	if [ -d "$files_location" ] && [ "$(ls -A "$files_location")" ]; then
		for file_path in "$files_location"/*; do
			# Dolt owns its machine-specific state under ~/.dolt.
			[[ "$file_path" == home_files/dolt ]] && continue
			dotfiles+=("${file_path##*/}")
		done
	fi
	files_count=${#dotfiles[*]}

	if [[ $files_count -eq 0 || ($files_count -eq 1 && ${dotfiles[0]} == "") ]]; then
		echo >&2 "${FUNCNAME[0]}() :: No file found in provided dotfiles folder"
		return "$EXIT_FAILURE"
	fi

	# Create backup folder
	if [ ! -d ~/$dotfiles_backup ]; then
		if ! mkdir ~/$dotfiles_backup &> /dev/null; then
			echo >&2 "${FUNCNAME[0]}() :: Error: Can't create bakup folder, skipping simlink"
			return "$EXIT_FAILURE"
		fi
	fi

	files_location_path=$working_directory/$files_location
	link_count=0
	for file in "${dotfiles[@]}"; do
		file_path=$files_location_path/$file
		link_name=~/.$file

		# Skip if the link is the same
		if [[ -L $link_name && $(readlink "$link_name") == "$file_path" ]]; then
			link_count=$((link_count + 1))
			continue
		fi

		# Try to move existing file to backup folder, skip current link if it fails
		if [ -e "$link_name" ]; then
			if ! mv -n "$link_name" ~/$dotfiles_backup &> /dev/null; then
				continue
			fi
		fi

		# echo "ln -s $file_path $link_name"
		if ln -s "$file_path" "$link_name" &> /dev/null; then
			link_count=$((link_count + 1))
		fi
	done

	# Remove backup folder if empty
	if [ -z "$(ls -A ~/$dotfiles_backup 2> /dev/null)" ]; then
		rm -rf ~/$dotfiles_backup
	fi

	if [[ $link_count != "$files_count" ]]; then
		print_warning "${FUNCNAME[0]}() :: Created '$link_count' links, while expecting '$files_count'"
		return "$EXIT_FAILURE"
	fi

	return "$EXIT_SUCCESS"
}

# vscode_family_keybindings_symlink()
# Link VS Code-compatible macOS user keybindings to the tracked configuration.
# Existing files are preserved beside the original path with a .bak suffix.
function vscode_family_keybindings_symlink {
	local source_path

	source_path="$(pwd)/home_files/config/vscode/keybindings.json"

	if [[ ! -f "$source_path" ]]; then
		print_warning "${FUNCNAME[0]}() :: Source file not found: '$source_path'"
		return "$EXIT_FAILURE"
	fi

	local target_path
	for target_path in \
		"$HOME/Library/Application Support/Code/User/keybindings.json" \
		"$HOME/Library/Application Support/Antigravity IDE/User/keybindings.json"; do
		local backup_path="$target_path.bak"

		mkdir -p "$(dirname "$target_path")"

		if [[ -L "$target_path" && "$(readlink "$target_path")" == "$source_path" ]]; then
			continue
		fi

		if [[ -e "$target_path" || -L "$target_path" ]]; then
			if [[ -e "$backup_path" || -L "$backup_path" ]]; then
				print_warning "${FUNCNAME[0]}() :: Backup already exists: '$backup_path'"
				return "$EXIT_FAILURE"
			fi
			mv "$target_path" "$backup_path" || return "$EXIT_FAILURE"
		fi

		ln -s "$source_path" "$target_path" || return "$EXIT_FAILURE"
	done
}

# Register the global mise JDK for macOS tools launched outside the shell.
register_mise_java() {
	local selected global_jdk
	local directory="$HOME/Library/Java/JavaVirtualMachines"
	local link="$directory/mise-java.jdk"

	selected=$(mise --cd "$HOME" where java) || return 1
	# mise refreshes this alias on install, including when the pinned version changes.
	global_jdk="${selected%/*}/global"
	[[ "$global_jdk" -ef "$selected" && -x "$global_jdk/bin/java" && -f "$global_jdk/Contents/Info.plist" ]] || return 1
	mkdir -p "$directory" || return 1
	if [[ -L "$link" ]]; then
		[[ "$(readlink "$link")" == "$global_jdk" ]] && return 0
		[[ "$(readlink "$link")" == */installs/java/global ]] || return 1
	elif [[ -e "$link" ]]; then
		return 1
	fi
	ln -sfn "$global_jdk" "$link"
}

# Keep Gradle on locally managed JDKs without replacing user properties.
configure_gradle_jdks() {
	local directory="${GRADLE_USER_HOME:-$HOME/.gradle}"
	local properties="$directory/gradle.properties"
	mkdir -p "$directory" || return 1
	[[ -e "$properties" ]] || touch "$properties" || return 1
	if grep -Eq '^[[:space:]]*org\.gradle\.java\.installations\.auto-download([:=[:space:]]|$)' "$properties"; then
		sed -i '' -E 's/^[[:space:]]*org\.gradle\.java\.installations\.auto-download([:=[:space:]].*)?$/org.gradle.java.installations.auto-download=false/' "$properties"
	else
		[[ ! -s "$properties" || -z "$(tail -c 1 "$properties")" ]] || printf '\n' >> "$properties" || return 1
		printf '%s\n' 'org.gradle.java.installations.auto-download=false' >> "$properties"
	fi
}

# install_android_env()
# Install Android development environment packages using sdkmanager
# Checks for sdkmanager, sets ANDROID_HOME, fetches latest versions, and installs essential packages
function install_android_env {

	# Refresh tools version manager environment (for java detection)
	_init_mise bash

	if ! command -v sdkmanager &> /dev/null; then
		print_warning "sdkmanager not found. Skipping Android environment setup."
		return "$EXIT_FAILURE"
	fi

	# Check for Java (required by sdkmanager)
	if ! command -v java &> /dev/null; then
		print_warning "Java not found. Android SDK requires Java."
		return "$EXIT_FAILURE"
	fi

	# Define installation location
	if [[ -z "$ANDROID_HOME" ]]; then
		local default_android_root="$HOME/Library/Android/sdk"

		# Colors
		local color_yellow=$(txt_attr "$FG_COLOR_YELLOW")
		local color_red=$(txt_attr "$FG_COLOR_RED")
		local color_bold=$(txt_attr "$ATTR_BOLD")

		print_warning "ANDROID_HOME is not set."
		print_warning "Default installation location is: ${color_bold}$default_android_root${reset_all}"

		# Prompt user for confirmation
		while true; do
			echo -en "${color_yellow}Do you want to install Android SDK to the default location? (y/n): ${reset_all}"
			read -r yn
			case $yn in
				[Yy]* )
					android_sdk_root="$default_android_root"
					break;;
				[Nn]* )
					echo -e "${color_red}Installation aborted by user.${reset_all}"
					return "$EXIT_FAILURE";;
				* ) echo "Please answer yes or no.";;
			esac
		done
	else
		android_sdk_root="$ANDROID_HOME"
	fi

	echo "Using Android SDK Root: $android_sdk_root"

	# Determine latest versions
	echo "Determining latest Android SDK versions..."

	# Get list of all available packages
	# Note: --sdk_root is passed to ensure we list packages relevant to our target or generic ones correctly
	local sdk_list=$(sdkmanager --list --sdk_root="$android_sdk_root" 2>/dev/null)

	if [[ -z "$sdk_list" ]]; then
		print_warning "Failed to fetch SDK list (sdkmanager --list returned empty)."
	fi

	# Find latest build-tools
	local latest_build_tools=$(echo "$sdk_list" | grep -E "^\s*build-tools;[0-9]+(\.[0-9]+)*\s*\|" | awk '{print $1}' | sort -V | tail -1)
	if [[ -z "$latest_build_tools" ]]; then
		latest_build_tools="build-tools;37.0.0" # Fallback
		print_warning "Could not detect latest build-tools, using fallback: $latest_build_tools"
	else
		echo "Latest build-tools detected: $latest_build_tools"
	fi

	# Find latest platform
	local latest_platform=$(echo "$sdk_list" | grep -E "^\s*platforms;android-[0-9]+(\.[0-9]+)?\s*\|" | awk '{print $1}' | sort -V | tail -1)
	if [[ -z "$latest_platform" ]]; then
		latest_platform="platforms;android-36" # Fallback
		print_warning "Could not detect latest platform, using fallback: $latest_platform"
	else
		echo "Latest platform detected: $latest_platform"
	fi

	# Install essential Android SDK packages
	echo "Installing Android SDK packages to $android_sdk_root..."
	# yes | handles license acceptance
	# cmdline-tools handled by homebrew (install leads to duplicate)
	local install_output
	if ! install_output=$(yes | sdkmanager --sdk_root="$android_sdk_root" \
		"platform-tools" \
		"$latest_build_tools" \
		"$latest_platform" \
		"emulator" 2>&1); then
		print_warning "Error: Failed to install Android SDK packages."
		echo "$install_output" | grep -E "Warning:|Error:" >&2
		return "$EXIT_FAILURE"
	fi

	# Accept any remaining licenses
	echo "Accepting licenses..."
	yes | sdkmanager --licenses --sdk_root="$android_sdk_root" > /dev/null 2>&1
}
