# Retired migration command

`migrate-to-quickshell.sh` is now a compatibility adapter to `../install.sh`. It does not perform the old repository or system migration. Use the main [Yozora setup and recovery guide](../README.md) for Arch/CachyOS installation, updates, local overrides, Lua adoption, checks, and rollback.

The adapter accepts `--dry-run`, `--keep-lua`, and `--review-lua` and forwards them to `install.sh`. Legacy flags `--repo-only`, `--system-only`, `-y`, and `--yes` are not migration instructions; `--repo-only` exits without changes, and the others are ignored for compatibility. Do not use old migration commands or instructions that delete configuration, replace symlinks, or remove packages.
