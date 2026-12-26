# Preview a Blood upgrade

Work on a branch and start with passing app tests. Use the CLI from this checkout. Run `npx blood-native sync` to generate the workspace if needed. Keep the generated workspace and host files out of your commit. Blood refuses to write to a dirty checkout, including one with untracked files.

For example, with Blood 0.0.24 installed alongside 0.0.23, point `BLOOD` at the new executable for the preview.

```sh
BLOOD=/path/to/blood npx blood-native migrate --from 0.0.23 --to 0.0.24
```

The compiler shows its bundled rewrite rules in action. Read any notes and check each proposed edit. Zero changes means no matching automated rule. You may still have manual work.

To write the reviewed edits, repeat the command with `--apply`. For a specific syntax change you can instead try `npx blood-native migrate --pass namespace-semicolon` and add `--apply` after review. Run `git diff` and repeat the preview to check that it finds no more changes.

The CLI passes the configured app source directory to [Blood’s rewrite tool](https://github.com/anomalyco/blood). It leaves the toolchain pin, generated host, dependencies and package settings alone. This command does not certify a new compiler for Blood Native. Run `npx blood-native test`, build with the intended compiler and check your real screens on each target before changing the version your team uses.
