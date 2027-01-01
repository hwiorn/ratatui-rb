#!/bin/sh
set -eu
case "$PLATFORM" in
  x86_64-linux-musl) arch=amd64; distro=alpine ;;
  aarch64-linux-musl) arch=arm64; distro=alpine ;;
  arm-linux-gnueabihf) arch=arm/v7; distro=bookworm ;;
  *) exit 2 ;;
esac
case "$ABI" in 4.0) version=4.0 ;; 4.1) version=4.1-rc ;; *) exit 2 ;; esac
docker run --rm --platform "linux/$arch" -v "$PWD:/src" -w /src -e PLATFORM -e ABI \
  -e CARGO_PROFILE_RELEASE_DEBUG=1 -e CARGO_PROFILE_RELEASE_SPLIT_DEBUGINFO=off \
  "ruby:$version-$distro" sh -ec '
  if [ "$1" = verify ]; then
    gem install ratatui-rb --version "~> 0.6" --no-document
    gem install --local --no-document ./dist/*.gem
    ruby script/verify_extension_native.rb
    exit
  fi
  if [ -f /etc/alpine-release ]; then
    apk add --no-cache build-base cargo rust clang-dev linux-headers
    export RUSTFLAGS="-C target-feature=-crt-static"
  else
    apt-get update
    apt-get install -y libclang-dev
    curl -fsSL https://sh.rustup.rs -o /tmp/rustup.sh
    sh /tmp/rustup.sh -y --profile minimal
    export PATH="$HOME/.cargo/bin:$PATH"
  fi
  gem install ratatui-rb --version "~> 0.6" --no-document
  for name in image tachyonfx; do
    cd "/src/gems/ratatui-$name"
    gem install rb_sys --version "~> 0.9.128" --no-document
    gem install rake --no-document
    CARGO_BUILD_JOBS=1 ruby -S rake compile
    ruby /src/script/extension_native.rb split "$name" "$PLATFORM"
  done
' sh "$1"
