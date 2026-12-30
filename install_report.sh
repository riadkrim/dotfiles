# shellcheck shell=bash
# One report per invocation, shared by both package managers.
report_start() {
	report_script=$1
	shift
	retrying=false
	preserve_retry=false
	case "$#:${1-}" in
		0:) ;;
		1:--retry) retrying=true ;;
		*) echo "Usage: ./$report_script [--retry]" >&2; return 2 ;;
	esac

	local state="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
	retry_file="$state/$report_script.retry"
	if $retrying && [[ ! -s "$retry_file" ]]; then
		echo "No failed packages to retry for $report_script."
		exit 0
	fi
	(umask 077; mkdir -p "$state/logs") || return 1
	run_dir=$(mktemp -d "$state/logs/$(date +%Y%m%d-%H%M%S).XXXXXX") || return 1
	log_file="$run_dir/install.log"
	: > "$log_file" && : > "$run_dir/pending" || return 1
	if $retrying; then
		cp "$retry_file" "$run_dir/selected" || return 1
	fi
	report_started=$SECONDS
	already=0 installed=0 failed=0 skipped=0 updated=0
	errors=()
	echo "Installation log: $log_file"
}

selected() {
	! $retrying || grep -Fxq "$1 $2" "$run_dir/selected"
}

report_error() {
	errors+=("$1")
	printf 'Error: %s\n' "$1" | tee -a "$log_file" >&2
}

# Preserve the command's status even when displaying output through tee.
run_logged() {
	"$@" 2>&1 | tee -a "$log_file"
	local statuses=("${PIPESTATUS[@]}")
	[[ ${statuses[0]} == 0 && ${statuses[1]} == 0 ]]
}

package_result() {
	local manager=$1 name=$2 status=$3 detail=$4 color=$FG_COLOR_LIGHT_GREEN
	case "$status" in
		Already) already=$((already + 1)) ;;
		Installed) installed=$((installed + 1)) ;;
		Failed|Skipped)
			if [[ $status == Failed ]]; then
				failed=$((failed + 1))
				color=$FG_COLOR_LIGHT_RED
			else
				skipped=$((skipped + 1))
				color=$FG_COLOR_YELLOW
			fi
			errors+=("$manager $name — $detail")
			printf '%s %s\n' "$manager" "$name" >> "$run_dir/pending" || report_error "Cannot save retry entry"
			;;
	esac
	clear_line
	print_package_status "$name" "$status" "$color" "$detail\n"
	printf '%s %s %s %s\n' "$manager" "$name" "$status" "$detail" >> "$log_file" || report_error "Cannot write log"
	[[ $status != Failed && $status != Skipped ]]
}

report_finish() {
	local elapsed=$((SECONDS - report_started))
	$preserve_retry || mv -f "$run_dir/pending" "$retry_file" || report_error "Cannot save retry list"
	{
		printf '\nInstallation summary (%dm %ds)\n' "$((elapsed / 60))" "$((elapsed % 60))"
		printf 'Already installed: %d    Newly installed: %d    Skipped: %d    Failed: %d\n' "$already" "$installed" "$skipped" "$failed"
		printf 'Total package checks: %d\n' "$((already + installed + skipped + failed))"
		if [[ $report_script == cli_install.sh ]] && ! $retrying; then
			printf 'Homebrew updates (separate from package checks): %s\n' "$updated"
		fi
		if (( ${#errors[@]} )); then
			echo "Installation completed with errors"
			printf '  - %s\n' "${errors[@]}"
		else
			echo "Installation completed successfully"
		fi
		echo "Log: $log_file"
		if ! $preserve_retry && [[ -s $retry_file ]]; then
			echo "Retry packages: ./$report_script --retry"
		fi
	} | tee -a "$log_file" || return 1
	(( ${#errors[@]} == 0 ))
}
