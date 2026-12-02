# Tell SwiftPM's clang linker which SDK it is using, so macOS selects the native
# appearance for that SDK. The deployment target still comes from each app.
if [[ -z "${MACOS_SDK_PATH:-}${DEVELOPER_DIR:-}${SDKROOT:-}" ]]; then
    installed_sdk_version="$(xcrun --sdk macosx --show-sdk-version)"
    user_command_line_tools="$HOME/Library/Developer/CommandLineTools-26.6/CommandLineTools"
    if [[ "${installed_sdk_version%%.*}" -lt 26 && -x "$user_command_line_tools/usr/bin/swift" &&
          -d "$user_command_line_tools/SDKs/MacOSX26.5.sdk" ]]; then
        export DEVELOPER_DIR="$user_command_line_tools"
        export PATH="$user_command_line_tools/usr/bin:$PATH"
        export SDKROOT="$user_command_line_tools/SDKs/MacOSX26.5.sdk"
    fi
fi
macos_sdk_path="${MACOS_SDK_PATH:-$(xcrun --sdk macosx --show-sdk-path)}"
macos_sdk_link_flags=(-Xswiftc -Xclang-linker -Xswiftc -isysroot -Xswiftc -Xclang-linker -Xswiftc "$macos_sdk_path")
