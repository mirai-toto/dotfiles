#!/usr/bin/env bash
# Isolated wrapper checks; does not send notifications or modify Windows.
set -euo pipefail

repo=$(dirname "$(dirname "$(realpath "$0")")")
script="$repo/private_dot_local/bin/executable_win-notify"
temporary=$(mktemp -d "${TMPDIR:-/tmp/opencode}/win-notify-test.XXXXXX")
trap 'rm -rf -- "$temporary"' EXIT
export CAPTURE="$temporary/command.ps1"
mkdir -p "$temporary/bin"
cat > "$temporary/bin/powershell.exe" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
[[ $1 == -NoLogo && $2 == -NoProfile && $3 == -NonInteractive ]]
[[ $4 == -OutputFormat && $5 == Text && $6 == -EncodedCommand && $# == 7 ]]
printf '%s' "$7" | base64 -d | iconv -f UTF-16LE -t UTF-8 > "$CAPTURE"
exit "${MOCK_EXIT:-0}"
MOCK
chmod +x "$temporary/bin/powershell.exe"
export PATH="$temporary/bin:$PATH"

bash "$script" --help | grep -q '^Usage:'
if bash "$script" title 2> "$temporary/error"; then
  echo 'Expected a usage error' >&2
  exit 1
else
  [[ $? == 2 ]]
fi
[[ ! -e $CAPTURE ]]

title='Quotes: "hello" & <world> — café'
message=$'Line one\n$(touch /never-run); `exit`; \'quoted\''
bash "$script" "$title" "$message"
grep -Fq "FromBase64String('$(printf '%s' "$title" | base64 -w 0)')" "$CAPTURE"
grep -Fq "FromBase64String('$(printf '%s' "$message" | base64 -w 0)')" "$CAPTURE"
grep -Fq 'Dotfiles.WSLNotify' "$CAPTURE"
grep -Fq '$nodes.Item(1).InnerText = $message' "$CAPTURE"
if grep -Fq 'Import-Module' "$CAPTURE"; then
  echo 'Unexpected PowerShell module dependency' >&2
  exit 1
fi
if MOCK_EXIT=7 bash "$script" title message; then
  echo 'Expected the PowerShell error to propagate' >&2
  exit 1
else
  [[ $? == 7 ]]
fi
printf 'win-notify checks passed.\n'
