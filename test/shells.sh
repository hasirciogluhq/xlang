#!/usr/bin/env bash
# The scripts of `xl completion` in the real shells: each installed shell loads its script and completes lines with it. A shell that is
# not installed is skipped. test/run.sh runs this; the harness of each shell is that of github.com/hasirciogluhq/xl-cmd test/shells.sh.
#
# Usage: test/shells.sh <directory with the xl binary>
set -u
bin=$(cd "$1" && pwd)
export PATH="$bin:$PATH"
work=$(mktemp -d); zdot=$(mktemp -d)
trap 'rm -rf "$work" "$zdot"' EXIT
cd "$work" || exit 1
mkdir subdir; touch notes.txt app.xl
printf '[scripts]\nserve = "echo serving"\nstop = "echo stopping"\n\n[dependencies]\n"github.com/u/one" = "v1.0.0"\n' >xlang.toml
pass=0; fail=0

# check <shell> <line> <candidates, blank-separated and sorted> <what the shell offered, one per line>
check() {
  local got
  got=$(printf '%s\n' "$4" | tr -d '\r' | sed '/^$/d' | LC_ALL=C sort | tr '\n' ' ')
  if [ "$got" = "$3 " ]; then pass=$((pass + 1)); else echo "FAIL [$1] \`$2\`: want \`$3\`, got \`$got\`"; fail=$((fail + 1)); fi
}

# The same lines for every shell.
cases() {
  check "$1" 'xl pk' 'pkg' "$($1_offers 'xl pk')"
  check "$1" 'xl pkg l' 'list' "$($1_offers 'xl pkg l')"
  check "$1" 'xl task ' 'serve stop' "$($1_offers 'xl task ')"
  check "$1" 'xl pkg remove git' 'github.com/u/one' "$($1_offers 'xl pkg remove git')"
  check "$1" 'xl test --qu' '--quiet' "$($1_offers 'xl test --qu')"
}

bash_offers() { bash --norc --noprofile "$work/offers.bash" "$1"; }
cat >"$work/offers.bash" <<'EOF'
# Splits the line as Readline does, blanks and `=` and `:` as words of their own, and calls the completion function.
# `source <(...)` reads nothing in Bash 3.2, the one of macOS.
eval "$(xl completion bash)"
COMP_LINE=$1; COMP_POINT=${#1}; COMP_WORDS=(); word=
for ((i = 0; i < ${#1}; i++)); do
  c=${1:i:1}
  case $c in
    ' ') [ -n "$word" ] && COMP_WORDS+=("$word"); word= ;;
    = | :) [ -n "$word" ] && COMP_WORDS+=("$word"); COMP_WORDS+=("$c"); word= ;;
    *) word+=$c ;;
  esac
done
last=${1: -1}
if [ -n "$word" ] || [ "$last" = ' ' ]; then COMP_WORDS+=("$word"); fi
COMP_CWORD=$((${#COMP_WORDS[@]} - 1))
_xl_complete xl "$word" "${COMP_WORDS[COMP_CWORD - 1]}"
printf '%s\n' "${COMPREPLY[@]}"
EOF
cases bash
check bash 'xl run ' 'app.xl subdir' "$(bash_offers 'xl run ')"

if command -v zsh >/dev/null; then
  # A real interactive zsh on a pseudo terminal; the candidates are caught where the completion system adds them. The setup is a
  # start-up file, and the line is typed only once the line editor runs. The output is read all the time: on macOS a shell that sets
  # its terminal up waits until what it printed was read.
  export ZDOTDIR=$zdot
  cat >"$zdot/.zshrc" <<'EOF'
PROMPT=
autoload -Uz compinit
compinit -u -d $ZDOTDIR/.zcompdump
source <(xl completion zsh)
compadd() { local -a hits; builtin compadd -O hits "$@"; (( $#hits )) && print -rl -- "${hits[@]}" >>$ZDOTDIR/hits; builtin compadd "$@" }
finish() { zle complete-word; : >$ZDOTDIR/done }
zle -N finish
bindkey '^X' finish
zle-line-init() { : >$ZDOTDIR/ready }
zle -N zle-line-init
EOF
  cat >"$work/offers.zsh" <<'EOF'
zmodload zsh/zpty
zpty -b z zsh -d -i
await() {
  for i in {1..100}; do
    while zpty -r -t z chunk; do out+=$chunk; done
    [[ -e $ZDOTDIR/$1 ]] && return
    sleep 0.1
  done
}
await ready
zpty -w -n z "$1"$'\x18'
await done
if [[ -e $ZDOTDIR/hits ]]; then sort -u $ZDOTDIR/hits
else print -u2 -r -- "zsh offered nothing; ready and done:" $ZDOTDIR/(ready|done)(N) "output: $out"; fi
zpty -d z
rm -f $ZDOTDIR/(hits|ready|done)(N)
EOF
  zsh_offers() { zsh -f "$work/offers.zsh" "$1"; }
  cases zsh
  check zsh 'xl run ' 'app.xl subdir' "$(zsh_offers 'xl run ' | sed 's,/$,,')"
else
  echo "skip [zsh]"
fi

if command -v fish >/dev/null; then
  fish_offers() { fish --no-config -c 'xl completion fish | source; complete -C "$argv[1]"' -- "$1" | cut -f1; }
  cases fish
  check fish 'xl run ' 'app.xl subdir/' "$(fish_offers 'xl run ')"
else
  echo "skip [fish]"
fi

if command -v pwsh >/dev/null; then
  cat >"$work/offers.ps1" <<'EOF'
xl completion powershell | Out-String | Invoke-Expression
(TabExpansion2 -inputScript $args[0] -cursorColumn $args[0].Length).CompletionMatches | ForEach-Object { $_.CompletionText }
EOF
  pwsh_offers() { pwsh -NoProfile -File "$work/offers.ps1" "$1"; }
  cases pwsh
  check pwsh 'xl run ' 'app.xl subdir' "$(pwsh_offers 'xl run ' | sed 's,^\.[/\\],,')"
else
  echo "skip [pwsh]"
fi

echo "shells: $pass passed, $fail failed"
[ "$fail" = 0 ]
