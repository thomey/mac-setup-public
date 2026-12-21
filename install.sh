#!/bin/zsh -f
# The public launcher only prepares access to the private checkout.
emulate -LR zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL
umask 077
fail() { print -ru2 -- "$*"; exit 1 }
readonly repo=thomey/mac-setup
readonly dest="$HOME/Toolbox/mac-setup"
readonly url="https://github.com/$repo.git"
export GH_HOST=github.com
[[ $OSTYPE == darwin* && $(uname -m) == arm64 && $EUID != 0 ]] ||
  fail "Run as your own user in a native Apple Silicon terminal."
if [[ ${1:-} == --dry-run ]]; then
  print -r -- "Prepare Homebrew and GitHub CLI, sign in, clone or fast-forward $repo in $dest, then run bootstrap-device.sh."
  exit 0
fi
(( $# == 0 )) || fail "Expected no arguments or --dry-run."
[[ ! -L "$HOME/Toolbox" && ! -L "$dest" ]] || fail "Check the Toolbox paths for symlinks."
if [[ -e $dest && ! -d $dest/.git ]]; then fail "Destination already exists at $dest."; fi
if [[ ! -x /opt/homebrew/bin/brew ]]; then
  installer=$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)
  [[ -n $installer ]] || fail "Homebrew installer was empty."
  /bin/bash -c "$installer"
fi
env_setup=$(/opt/homebrew/bin/brew shellenv zsh)
eval "$env_setup"
command -v gh >/dev/null || brew install gh
if ! gh auth status -h github.com >/dev/null 2>&1; then
  gh auth login -h github.com -p https -w -s write:public_key,write:ssh_signing_key
fi
account=$(gh api user --jq .login)
[[ $account == "${repo%%/*}" ]] || fail "Signed into the wrong GitHub account. Check gh auth status."
gh auth setup-git -h github.com
mkdir -p "$HOME/Toolbox"
if [[ -d $dest/.git ]]; then
  cd "$dest"
  origin=$(git remote get-url origin)
  [[ $origin == "$url" || $origin == "git@github.com:$repo" || $origin == "git@github.com:$repo.git" ]] ||
    fail "Unexpected origin at $dest."
  changes=$(git status --porcelain)
  [[ -z $changes && $(git branch --show-current) == main ]] || fail "Use a clean main branch in $dest."
  git fetch "$url" refs/heads/main
  git merge --ff-only FETCH_HEAD
  [[ $(git rev-parse HEAD) == $(git rev-parse FETCH_HEAD) ]] || fail "Local branch is ahead of GitHub. Review it first."
else
  git clone --branch main "$url" "$dest"
fi
[[ -x "$dest/bootstrap-device.sh" ]] || fail "Missing bootstrap-device.sh in $repo."
exec "$dest/bootstrap-device.sh"
