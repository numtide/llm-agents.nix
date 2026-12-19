#!/usr/bin/env bash
# build-library.sh RATTLE OUTPUT: compiles the standard library, as `_compile` in `bazel/rules.bzl` does.
# `rattle build` finds a crate's other files beside its `.rti`.

set -euo pipefail

rattle=$1 out=$2
mkdir -p "$out"

# Each crate comes after its dependencies.
order=(core os access heap global alloc std)
declare -A deps=(
  [core]=""
  [os]="core"
  [access]="core os"
  [heap]="core access os"
  [global]="core"
  [alloc]="core global"
  [std]="core access alloc global heap os"
)

step() {
  local step=$1 crate=$2 output=$3
  shift 3
  "$rattle" "$step" --library-crates core,os,access,heap,global,alloc,std \
    --crate-name "$crate" --threads "$NIX_BUILD_CORES" --output "$output" "$@"
}

# below CRATE: lists all crates that it uses, also indirectly.
below() {
  local dep
  for dep in ${deps[$1]}; do
    below "$dep"
    echo "$dep"
  done | awk '!seen[$0]++'
}

for crate in "${order[@]}"; do
  echo "library: $crate"
  root=library/$crate/src/lib.rt
  interfaces=()
  for dep in ${deps[$crate]}; do
    interfaces+=(--interface "$out/$dep.rti" --codegen-interface "$out/$dep.rtc")
  done
  bodies=("$out/$crate.rtb")
  for dep in $(below "$crate"); do
    bodies+=("$out/$dep.rtb")
  done

  step interface "$crate" "$out/$crate.rti" --codegen-output "$out/$crate.rtc" "${interfaces[@]}" "$root"
  step bodies "$crate" "$out/$crate.rtb" --export-output "$out/$crate.rtg" "${interfaces[@]}" "$root"
  step object "$crate" "$out/$crate.baseline.rto" --baseline "${interfaces[@]}" "$root"
  step object "$crate" "$out/$crate.rto" -O3 "${bodies[@]}"
  ln -s "$crate.rto" "$out/$crate.rts"
done
