#!/usr/bin/env bash

set -euo pipefail

# Brings a machine installed before Omarchy 4.6 to the defaults a new 4.6
# install has. Run it manually once on each such machine; setup does not run
# it. Every step is safe to repeat.

# New installs open text files in Plain, and setup leaves the default editor
# alone. Setting the default also points every text file type at the editor
# handler.
omarchy pkg add plain
omarchy default editor plain

printf 'Migration to Omarchy 4.6 complete.\n'
