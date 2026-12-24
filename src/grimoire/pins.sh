# shellcheck shell=bash disable=SC2034
# This Feature's pins: one single-quoted NAME='value' per line under its
# "# pin <kind> <tool>" header, so tooling can parse the file without running
# it. A tool name is unique across the Features, since pin-bumps titles its
# issues by tool.

# pin node grimoire-node
NODE_VERSION='v26.15.1'
NODE_SHA256_X86_64='1866b4e5a0116e006cdffd40c32980429760613406df18fa5e8900efd0a662cd'
NODE_SHA256_AARCH64='445cbe20f8dd106dabd470c81bcb0f7758684dac81dc2b68dffcb8af6de927b5'
