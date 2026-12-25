#!/bin/zsh
# Runs NotchOne's tests on this Mac, without Xcode's test runner.
# usage: run.sh <folder with Debug/NotchOne.app and Debug/Testing.framework>
set -eu
HERE=${0:A:h}; DEBUG=${1:A}/Debug; W=$(mktemp -d)
ARCH=$(uname -m)
clang -c -target $ARCH-apple-macos14.0 $HERE/load.c -o $W/load.o
swiftc -target $ARCH-apple-macos14.0 -swift-version 5 -parse-as-library -emit-library $HERE/run.swift $W/load.o -o $W/run.dylib
# The bundle is linked to XCTest but has no XCTest tests: empty stand-ins are enough.
print 'void notchone_no_xctest(void) {}' > $W/empty.c
mkdir -p $W/lib/XCTest.framework/Versions/A
clang -dynamiclib -target $ARCH-apple-macos14.0 -install_name @rpath/XCTest.framework/Versions/A/XCTest $W/empty.c -o $W/lib/XCTest.framework/Versions/A/XCTest
clang -dynamiclib -target $ARCH-apple-macos14.0 -install_name @rpath/libXCTestSwiftSupport.dylib -compatibility_version 1 -current_version 1 $W/empty.c -o $W/lib/libXCTestSwiftSupport.dylib
APP=$DEBUG/NotchOne.app
# With XCTestConfigurationFilePath set, the app knows it's only a host for tests. One test at a
# time, as Xcode runs them: some measure short waits.
XCTestConfigurationFilePath=none NOTCHONE_TEST_BUNDLE=$APP/Contents/PlugIns/NotchOneTests.xctest \
  DYLD_INSERT_LIBRARIES=$W/run.dylib DYLD_LIBRARY_PATH=$W/lib:$DEBUG DYLD_FRAMEWORK_PATH=$W/lib:$DEBUG \
  $APP/Contents/MacOS/NotchOne -AppleLanguages "(en)" -AppleLocale en_US -AppleTextDirection NO --no-parallel
