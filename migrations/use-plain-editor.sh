#!/usr/bin/env bash

set -euo pipefail

# Run manually once on each machine installed before Omarchy 4.6. New installs
# open text files in Plain, and setup leaves the default editor alone, so this
# brings older machines to the same default. Both commands are safe to repeat.
# Setting the default also points every text file type at the editor handler.
omarchy pkg add plain
omarchy default editor plain

printf 'Plain is now the default editor.\n'
