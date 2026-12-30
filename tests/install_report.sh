#!/usr/bin/env bash
# Run both real entry points in a disposable copy with simulated tools.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp install_inventory.py cli_install.sh mas_installer.sh install_{helper,report}.sh std.sh pretty-print.sh "$work"
cd "$work"
mkdir home_files bin
export HOME="$work" XDG_STATE_HOME="$work/state with spaces" PATH="$work/bin:/usr/bin:/bin"
export calls="$work/calls"
cat > home_files/shell.utils <<'STUB'
_export_brew_packages_environment() { return 0; }
_init_mise() { return 0; }
STUB
cat >> install_helper.sh <<'STUB'

brew_export_shell_environment() { return 0; }
dotfiles_symlink() { return 0; }
vscode_family_keybindings_symlink() { return 0; }
add_acceptable_shell() { return 0; }
install_android_env() { return 0; }
configure_gradle_jdks() { return 0; }
register_mise_java() { return 0; }
STUB
cat > bin/brew <<'STUB'
#!/bin/bash
echo "brew $*" >> "$calls"
case "$1" in
	info)
		echo '{"formulae":[{"name":"bash","tap":"homebrew/core","installed":[{"version":"2"}]}],"casks":[{"token":"chatgpt","tap":"homebrew/cask","installed":"1"}]}' ;;
	list)
		if [[ $# == 2 ]]; then
			if [[ -f upgraded ]]; then echo "bash 2"; else echo "bash 1"; fi
		else
			name=${!#}
			[[ $name != firefox || -f firefox ]] || exit 1
			echo "$name 1"
		fi ;;
	tap) [[ $2 != xykong/tap || ! -f blocked ]] ;;
	upgrade) touch upgraded ;;
	install)
		[[ $2 == firefox && $3 == --cask ]] || exit 4
		if [[ ! -f fixed ]]; then echo 'download error' >&2; exit 1; fi
		touch firefox ;;
	--cache) echo "$HOME/mock-cache" ;;
esac
STUB
cat > bin/mas <<'STUB'
#!/bin/bash
echo "mas $*" >> "$calls"
if [[ $1 == list ]]; then
	echo '  905953485  NordVPN (1.0)'
elif [[ $2 == 425424353 && ! -f fixed ]]; then
	echo 'store error' >&2
	exit 1
fi
STUB
chmod +x bin/*
for cmd in open mise atuin zoxide; do ln -s /usr/bin/true "bin/$cmd"; done
ln -s /usr/bin/true git_user_setup.sh

expect_failure() {
	local code=0
	"$@" <<< xx > output 2>&1 || code=$?
	[[ $code == 1 ]] || { tail -20 output; exit 1; }
}
state="$XDG_STATE_HOME/dotfiles"
expect_failure ./cli_install.sh
grep -q 'Failed: 2' output
[[ $(grep -c '^brew info --json=v2 --installed$' calls) == 1 ]]
if grep -Eq '^brew list .* (bash|chatgpt)$' calls; then exit 1; fi
[[ $(grep -c '^mas list$' calls) == 1 ]]
grep -q 'package checks): 1' output
grep -q 'download error' "$state"/logs/*/install.log
grep -q 'store error' "$state"/logs/*/install.log
if grep -q 'mas install 905953485' calls; then exit 1; fi
grep -q '^brew firefox$' "$state/cli_install.sh.retry"
grep -q '^mas 425424353$' "$state/cli_install.sh.retry"
expect_failure ./mas_installer.sh
touch fixed
: > calls
./cli_install.sh --retry <<< xx > output
grep -q 'Newly installed: 2' output
[[ $(grep -c '^brew list --cask --versions firefox$' calls) == 2 ]]
if grep -q '^brew info' calls; then exit 1; fi
grep -q 'Total package checks: 2' output
[[ ! -s "$state/cli_install.sh.retry" ]]
[[ $(grep -c ' install ' calls) == 2 ]]
if grep -Eq '^brew (upgrade|update|cleanup|tap|--cache)' calls; then exit 1; fi
./mas_installer.sh --retry <<< xx > output
grep -q 'Total package checks: 1' output
[[ ! -s "$state/mas_installer.sh.retry" ]]
mv bin/mas bin/disabled
expect_failure ./mas_installer.sh
grep -q 'mas unavailable' output
grep -Eq 'Skipped: [1-9]' output
./cli_install.sh --retry > output
grep -q 'No failed packages' output
touch blocked
echo 'brew xykong/tap/flux-markdown' > "$state/cli_install.sh.retry"
expect_failure ./cli_install.sh --retry
grep -q 'Skipped: 1' output
grep -q 'Tap setup failed' output
rm blocked
./cli_install.sh --retry > output
grep -q 'Already installed: 1' output
[[ ! -s "$state/cli_install.sh.retry" ]]
echo 'Installer report tests passed'
