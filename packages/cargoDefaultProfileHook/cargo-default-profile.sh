# shellcheck shell=bash
# Upstreams tune their release profile for shipping binaries: LTO with one
# (or few) codegen units. That ends in a single rustc job which stays silent
# past the CI builders' timeout or runs them out of memory. Cargo's defaults
# keep the build parallel; packages can still set either variable themselves.

export CARGO_PROFILE_RELEASE_LTO="${CARGO_PROFILE_RELEASE_LTO-false}"
export CARGO_PROFILE_RELEASE_CODEGEN_UNITS="${CARGO_PROFILE_RELEASE_CODEGEN_UNITS-16}"
