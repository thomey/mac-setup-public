#!/bin/zsh -f
# Local remotes only. Never run the actual bootstrap in a launcher test.
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
setopt ERR_EXIT NO_UNSET PIPE_FAIL
base=$(mktemp -d)
trap 'rm -rf "$base"' EXIT
src=${0:A:h:h}
export HOME="$base/home" GIT_CONFIG_NOSYSTEM=1 GIT_ALLOW_PROTOCOL=file
export GIT_CONFIG_GLOBAL="$HOME/.gitconfig" PATH="$base/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export LOG="$base/actions"
mkdir -p "$HOME" "$base/bin"
git config --global user.name Test
git config --global user.email test@example.invalid
git init -q -b main "$base/source"
cat > "$base/source/mac-bootstrap.sh" <<'SCRIPT'
#!/bin/zsh -f
[[ $PWD == "$HOME/mac-setup" ]] || exit 1
print launch >> "$LOG"
SCRIPT
chmod +x "$base/source/mac-bootstrap.sh"
git -C "$base/source" add mac-bootstrap.sh
git -C "$base/source" commit -qm seed
sed -e "s|/opt/homebrew|$base|g" -e "s|https://github.com/\$repo.git|$base/source|g" "$src/install.sh" > "$base/launch"
if grep -Fq -e /opt/homebrew -e 'https://github.com/$repo.git' "$base/launch"; then exit 1; fi
cat > "$base/bin/brew" <<'SCRIPT'
#!/bin/zsh -f
[[ $* == 'shellenv zsh' ]] || exit 1
SCRIPT
cat > "$base/bin/gh" <<'SCRIPT'
#!/bin/zsh -f
case "$*" in
  'auth status -h github.com') [[ -f "$HOME/login" ]] ;;
  'auth login '*) touch "$HOME/login" ;;
  'api user --jq .login') print "${ACCOUNT:-thomey}" ;;
  'auth setup-git -h github.com') ;;
  *) exit 1 ;;
esac
SCRIPT
# Exercise the published command with a failed transfer that returns partial content.
cat > "$base/bin/curl" <<'SCRIPT'
#!/bin/zsh -f
print 'print partial >> "$LOG"'
exit 18
SCRIPT
chmod +x "$base/bin/"*
launcher=$(grep '^installer=' "$src/README.md")
if /bin/zsh -fc "$launcher"; then exit 1; fi
[[ ! -e "$LOG" ]]
run_launcher() { /bin/zsh -fc "$(<"$base/launch")" -- "$@"; }
expect_rejection() {
  local why=$1
  shift
  if run_launcher "$@" 2>"$base/rejection"; then exit 1; fi
  grep -Fq -- "$why" "$base/rejection" || { cat "$base/rejection"; exit 1; }
}
run_launcher --dry-run
expect_rejection "Expected no arguments" --dry-run extra
dest="$HOME/mac-setup"
[[ ! -e "$HOME/login" && ! -e $dest ]]
ln -s "$base/source" "$dest"
expect_rejection "Unexpected symlink"
unlink "$dest"
mkdir "$dest"
expect_rejection "Destination already exists"
rmdir "$dest"
ACCOUNT=wrong expect_rejection "wrong GitHub account"
[[ ! -e "$dest" ]]
unlink "$HOME/login"
run_launcher
[[ -f "$HOME/login" ]]
git -C "$base/source" commit --allow-empty -qm next
for origin in "$base/source" "$base/source.git" git@github.com:thomey/mac-setup{,.git}; do
  git -C "$dest" remote set-url origin "$origin"
  run_launcher
  [[ $(git -C "$dest" rev-parse HEAD) == $(git -C "$base/source" rev-parse HEAD) ]]
  [[ $(git -C "$dest" rev-parse origin/main) == $(git -C "$dest" rev-parse HEAD) ]]
done
git -C "$dest" remote set-url origin "$base/unexpected"
expect_rejection "Unexpected origin"
git -C "$dest" remote set-url origin "$base/source"
git -C "$dest" switch -qc feature
expect_rejection "clean main branch"
git -C "$dest" switch -q main
git -C "$dest" update-index --assume-unchanged mac-bootstrap.sh
expect_rejection "assume-unchanged"
git -C "$dest" update-index --no-assume-unchanged mac-bootstrap.sh
git -C "$dest" config status.showUntrackedFiles no
print local > "$dest/pending"
expect_rejection "clean main branch"
[[ $(<"$dest/pending") == local ]]
git -C "$dest" add pending
git -C "$dest" commit -qm ahead
expect_rejection "ahead of GitHub"
git -C "$base/source" commit --allow-empty -qm diverged
expect_rejection "diverged"
[[ $(grep -cx launch "$LOG") == 5 ]]
print 'Launcher tests passed.'
