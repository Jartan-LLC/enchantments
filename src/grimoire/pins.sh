# shellcheck shell=bash disable=SC2034
# This Feature's pins: one single-quoted NAME='value' per line under its
# "# pin <kind> <tool>" header, so tooling can parse the file without running
# it. A tool name is unique across the Features, since pin-bumps titles its
# issues by tool.

# pin node grimoire-node
NODE_VERSION='v26.15.0'
NODE_SHA256_X86_64='a531f5c08156828506cb0db029ef0ed4c4411482a2961763bcb1408ff2dbc0c0'
NODE_SHA256_AARCH64='7fee839b2ac4e5f1ed4cf56c2e484b317e9ca8e06b7829fa10ba465a98251e67'
