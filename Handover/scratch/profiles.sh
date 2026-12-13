#!/bin/sh
S=/tmp/claude-0/s/930045544621/scratchpad
cd $S/wt/Rust
for v in lto3:fat:1:3 ltos:fat:1:s; do
  n=$(echo $v | cut -d: -f1); lto=$(echo $v | cut -d: -f2); cgu=$(echo $v | cut -d: -f3); o=$(echo $v | cut -d: -f4)
  start=$(date +%s)
  if [ $n = base ]; then
    CARGO_TARGET_DIR=$S/t-$n cargo build --release --locked --target x86_64-unknown-linux-gnu >$S/build-$n.log 2>&1
  else
    CARGO_TARGET_DIR=$S/t-$n CARGO_PROFILE_RELEASE_LTO=$lto CARGO_PROFILE_RELEASE_CODEGEN_UNITS=$cgu CARGO_PROFILE_RELEASE_OPT_LEVEL=$o cargo build --release --locked --target x86_64-unknown-linux-gnu >$S/build-$n.log 2>&1
  fi
  rc=$?
  echo "$n build $(( $(date +%s)-start ))s rc=$rc"
  cp $S/t-$n/x86_64-unknown-linux-gnu/release/libswift_typst_bridge.a $S/lib-$n.a
done
ls -l $S/lib-*.a
