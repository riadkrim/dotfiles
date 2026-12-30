#!/usr/bin/env bash
# Audit both entry points with a disposable inventory and strict command allowlist.
set -eu
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp cli_install.sh mas_installer.sh install_{helper,report}.sh install_audit.py std.sh pretty-print.sh "$work"
cd "$work"
mkdir home_files bin cellar casks
touch home_files/shell.utils
export HOME="$work" XDG_STATE_HOME="$work/state" PATH="$work/bin:$PATH"
mkdir -p cellar/ripgrep/1 cellar/dependency/1 casks/firefox/{1,.metadata}
echo '{"source":{"tap":"homebrew/core"},"installed_on_request":true}' > cellar/ripgrep/1/INSTALL_RECEIPT.json
echo '{"source":{"tap":"homebrew/core"},"installed_on_request":false}' > cellar/dependency/1/INSTALL_RECEIPT.json
echo '{"source":{"tap":"homebrew/cask","version":"1"},"installed_on_request":true}' > casks/firefox/.metadata/INSTALL_RECEIPT.json
ln -s firefox casks/old-name
cat > bin/brew <<'STUB'
#!/bin/bash
echo "$*" >> brew-calls
case "$*" in
	'info --json=v2 --installed')
		echo '{"formulae":[{"name":"ripgrep","aliases":["rg"],"oldnames":[]}],"casks":[{"token":"firefox","artifacts":[{"app":["Firefox.app"],"target":"absent.app"}]}]}' ;;
	'info --json=v2 '*) echo '{"formulae":[],"casks":[]}' ;;
	tap) ;;
	'trust --json=v1') echo '{"formulae":[],"casks":[],"taps":[]}' ;;
	--cellar) echo "$HOME/cellar" ;;
	--caskroom) echo "$HOME/casks" ;;
	*) touch mutation; exit 1 ;;
esac
STUB
cat > bin/mas <<'STUB'
#!/bin/bash
[[ $MAS_NO_AUTO_INDEX == 1 ]] || exit 1
case "$*" in
	'list --help') echo --json ;;
	'list --json')
		[[ ! -e unavailable ]] || exit 1
		echo '{"adamID":123,"displayName":"Pages.app"}'
		echo '{"adamID":425424353,"displayName":"The Unarchiver"}' ;;
	*) touch mutation; exit 1 ;;
esac
STUB
printf '#!/bin/bash\ntouch mutation\n' > bin/open
chmod +x bin/*
check_status() {
	local expected=$1 actual=0
	shift
	"$@" >output 2>&1 || actual=$?
	[[ $expected == "$actual" ]] || { cat output; exit 1; }
	[[ ! -e mutation && ! -e state && ! -e .local ]]
}
check_status 1 ./mas_installer.sh --audit
[[ ! -e brew-calls ]]
grep -q 'Pages  declared 409201541, installed 123' output
touch unavailable
check_status 2 ./mas_installer.sh --audit
grep -q 'Audit incomplete' output
if grep -q 'Missing App Store apps' output; then exit 1; fi
rm unavailable
check_status 1 ./cli_install.sh --audit
grep -q 'Missing Homebrew app bundles' output
grep -q 'firefox  absent.app' output
if grep -Eq '^  (rg|old-name|dependency)$' output; then exit 1; fi
check_status 0 python3 -B install_audit.py mas mas:123 mas:425424353
grep -q '0 findings' output
echo 'Installer audit tests passed'
