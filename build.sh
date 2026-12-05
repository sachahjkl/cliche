#!/usr/bin/env bash
# Shortcut: ./build.sh [debug|release] is clichetool build.
# Every other step: ./build/clichetool <command> (help lists them).
cd "$(dirname "$0")" && mkdir -p build && formula build --emit-obj --collection trame=ext/gui_toolkit/src --collection vendor=ext/gui_toolkit/vendor tools/clichetool -o build/clichetool.o && cc -no-pie build/clichetool.o -lm -ldl -lpthread -o build/clichetool && rm -f build/clichetool.o && exec ./build/clichetool build "$@"
