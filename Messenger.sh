#!/bin/sh
printf '\033c\033]0;%s\a' Messenger
base_path="$(dirname "$(realpath "$0")")"
"$base_path/Messenger.x86_64" "$@"
