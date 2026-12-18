#!/usr/bin/env bash
# build-stage.sh STAGE..: runs stages of `bootstrap.sh`, in the `rattle` folder of the source.
# Stage 5 is absent. It only repeats stage 4, to compare the two.

set -euo pipefail

# shellcheck source=/dev/null
source bootstrap/steps.sh

# `steps.sh` sets `image`.
# shellcheck disable=SC2154
for stage; do
  echo "Stage $stage"
  mkdir -p "build/stage$stage"
  previous=build/stage$((stage - 1))/rattle
  case $stage in
  1)
    export ANTT_CACHE_DIR=$PWD/build/stage1/antt-cache
    build_antt
    generate_sources
    bootstrap/mounts/generate.sh
    compile_with_antt build/stage1/bootstrap
    ;;
  2)
    compile_with_prover build/stage1/bootstrap build/stage2
    build_image
    link build/stage1/bootstrap build/stage2 rattle --image "$image"
    ;;
  3)
    optimize "$previous" build/stage3
    link "$previous" build/stage3 rattle --image "$image"
    ;;
  4)
    optimize "$previous" build/stage4 -O3 --profile compiler/cli/rattle/profile.txt
    link "$previous" build/stage4 rattle --image "$image"
    ;;
  esac
done
