# Mac setup public installer

Personal installer for an Apple Silicon Mac. Sign in to the Mac App Store, open Terminal and run the following command as your normal user.

```sh
installer=$(curl -fsSL https://raw.githubusercontent.com/thomey/mac-setup-public/main/install.sh) && test -n "$installer" && /bin/zsh -fc "$installer"
```

The launcher prepares Homebrew and GitHub CLI, requests browser sign-in if needed, and checks the GitHub account. It uses HTTPS for the first clone so it works before SSH is configured. The additional GitHub permissions allow the private setup to register public keys for authentication and commit signing.

The private checkout lives in `~/mac-setup`. Existing checkouts must have the expected origin and a clean main branch. Rerunning the command accepts fast-forward updates and runs the full setup again. The private setup registers SSH access before retrieving the separate package list. After an interrupted setup you can also run `~/mac-setup/mac-bootstrap.sh` directly.

To inspect the launcher before running it, open [install.sh](install.sh). To preview the launcher without installing anything, append ` -- --dry-run` to the command above.

Test the launcher with local Git repositories and simulated GitHub authentication using `/bin/zsh -f tests/launcher.zsh`.
