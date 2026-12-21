#!/bin/zsh -f
# The public launcher only prepares access to the private checkout.
emulate -LR zsh
setopt ERR_EXIT NO_UNSET PIPE_FAIL
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
fail() { print -ru2 -- "$*"; exit 1 }
readonly repo=thomey/mac-setup
readonly dest="$HOME/mac-setup"
readonly url="https://github.com/$repo.git"
export GH_HOST=github.com
[[ $OSTYPE == darwin* && $(uname -m) == arm64 && $EUID != 0 ]] ||
  fail "Run as your own user in a native Apple Silicon terminal."
if (( $# == 1 )) && [[ $1 == --dry-run ]]; then
  print -r -- "Prepare Homebrew and GitHub CLI, sign in, clone or fast-forward $repo in $dest, then run mac-bootstrap.sh."
  exit 0
fi
(( $# == 0 )) || fail "Expected no arguments or --dry-run."
[[ ! -L "$dest" ]] || fail "Unexpected symlink at $dest."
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
if [[ -d $dest/.git ]]; then
  cd "$dest"
  origin=$(git remote get-url origin)
  [[ ${origin%.git} == "${url%.git}" || ${origin%.git} == "git@github.com:$repo" ]] ||
    fail "Unexpected origin at $dest."
  flags=$(git ls-files -v)
  if grep -Eq '^[a-zS] ' <<< "$flags"; then fail "Review skipped or assume-unchanged files first."; fi
  changes=$(git status --porcelain --untracked-files=all)
  [[ -z $changes && $(git branch --show-current) == main ]] || fail "Use a clean main branch in $dest."
  git fetch "$url" refs/heads/main:refs/remotes/origin/main
  git merge-base --is-ancestor HEAD FETCH_HEAD || fail "Local branch is ahead of GitHub or has diverged. Review it first."
  git merge --ff-only FETCH_HEAD
else
  (umask 077; git clone --branch main "$url" "$dest")
fi
cd "$dest"
[[ -x "$dest/mac-bootstrap.sh" ]] || fail "Missing mac-bootstrap.sh in $repo."
exec "$dest/mac-bootstrap.sh"
