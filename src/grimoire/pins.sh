# shellcheck shell=bash disable=SC2034
# This Feature's pins: one single-quoted NAME='value' per line under its
# "# pin <kind> <tool>" header, so tooling can parse the file without running
# it. A tool name is unique across the Features, since pin-bumps titles its
# issues by tool.

# pin node grimoire-node
NODE_VERSION='v26.14.0'
NODE_SHA256_X86_64='a7fa9204c3f21869de0e3e6658ad8fbd119ade99de373d5791c3b72a7f34341c'
NODE_SHA256_AARCH64='206121672327663b8b41d73a3a72bd412f4e5d336aad55cbdb3abe4af06787c7'
