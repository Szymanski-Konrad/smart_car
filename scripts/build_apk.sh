#!/bin/zsh
set -o errexit # make your script exit when a command fails
set -o pipefail # to exit when the status of the last command that threw a non-zero exit code is returned
set -o nounset # to exit when your script tries to use undeclared variables

# Always build from the project root, no matter where the script is invoked from.
cd "$(dirname "$0")/.."

# Building an APK compiles the app directly — no emulator/simulator is started.
flutter build apk --release

# Open the folder containing the generated APK (macOS Finder).
open "build/app/outputs/flutter-apk"
