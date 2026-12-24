#!/bin/sh
set -eu
case "$PLATFORM" in
  x86_64-linux-musl) arch=amd64; distro=alpine ;;
  aarch64-linux-musl) arch=arm64; distro=alpine ;;
  arm-linux-gnueabihf) arch=arm/v7; distro=bookworm ;;
  *) exit 2 ;;
esac
case "$ABI" in
  4.0) version=4.0 ;;
  4.1) version=4.1-rc ;;
  *) exit 2 ;;
esac
docker run --rm --platform "linux/$arch" -v "$PWD:/src" -w /src -e PLATFORM -e ABI -e SPEC_OPTS \
  -e CARGO_PROFILE_RELEASE_DEBUG=1 -e CARGO_PROFILE_RELEASE_SPLIT_DEBUGINFO=off \
  "ruby:$version-$distro" sh -ec '
  ruby -e "abort unless RUBY_VERSION.start_with?(ENV.fetch(:ABI.to_s) + %q[.])"
  if [ "$1" = verify ]; then
    gem install --local --no-document ./*.gem
    ruby script/verify_native.rb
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
  bundle install
  bundle exec rake compile
  ruby script/native.rb split "$PLATFORM"
  bundle exec rake spec
' sh "$1"
