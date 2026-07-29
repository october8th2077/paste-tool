#!/bin/bash
set -e

echo "Starting build process..."

# 1. Create build directories
APP_DIR="build/PasteTool.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

rm -rf build/PasteTool.app
mkdir -p "${MACOS_DIR}"
mkdir -p "${RESOURCES_DIR}"

# 2. Compile assets & copy icon
echo "Compiling assets..."
if [ -d "PasteTool/Assets.xcassets" ]; then
    actool PasteTool/Assets.xcassets --compile "${RESOURCES_DIR}" --platform macosx --minimum-deployment-target 12.0
fi
if [ -f "PasteTool/AppIcon.icns" ]; then
    cp PasteTool/AppIcon.icns "${RESOURCES_DIR}/AppIcon.icns"
fi

# 3. Create Info.plist
echo "Creating Info.plist..."
cat <<EOF > "${CONTENTS_DIR}/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key>
	<string>PasteTool</string>
	<key>CFBundleIdentifier</key>
	<string>com.example.PasteTool</string>
	<key>CFBundleName</key>
	<string>PasteTool</string>
	<key>CFBundleDisplayName</key>
	<string>PasteTool</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>1.1.0</string>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIconName</key>
	<string>AppIcon</string>
	<key>LSMinimumSystemVersion</key>
	<string>12.0</string>
	<key>LSUIElement</key>
	<true/>
</dict>
</plist>
EOF

OPT_FLAG="-Onone"
if [ "$1" == "--release" ]; then
    OPT_FLAG="-O"
fi

# 4. Compile Swift sources
echo "Compiling Swift source files (${OPT_FLAG})..."

SWIFT_SOURCES=(
    "PasteTool/PasteToolApp.swift"
    "PasteTool/AppDelegate.swift"
    "PasteTool/Models/ClipboardItem.swift"
    "PasteTool/Models/SnippetItem.swift"
    "PasteTool/Services/ClipboardDatabase.swift"
    "PasteTool/Services/ClipboardMonitor.swift"
    "PasteTool/Services/ClipboardStore.swift"
    "PasteTool/Services/PasteToAppService.swift"
    "PasteTool/Services/SettingsManager.swift"
    "PasteTool/Views/ClipboardListView.swift"
    "PasteTool/Views/ClipboardItemCards.swift"
    "PasteTool/Views/ClipboardSheets.swift"
    "PasteTool/Views/CompactPanelLayout.swift"
    "PasteTool/Views/FloatingPanel.swift"
    "PasteTool/Views/ItemDetailPreviewOverlay.swift"
    "PasteTool/Views/SettingsView.swift"
)

echo "Building for arm64..."
swiftc -sdk $(xcrun --show-sdk-path --sdk macosx) \
    -target arm64-apple-macos12.0 \
    -lsqlite3 \
    ${OPT_FLAG} \
    -o "build/PasteTool.arm64" \
    "${SWIFT_SOURCES[@]}"

echo "Building for x86_64..."
swiftc -sdk $(xcrun --show-sdk-path --sdk macosx) \
    -target x86_64-apple-macos12.0 \
    -lsqlite3 \
    ${OPT_FLAG} \
    -o "build/PasteTool.x86_64" \
    "${SWIFT_SOURCES[@]}"

echo "Creating Universal Binary via lipo..."
lipo -create -output "${MACOS_DIR}/PasteTool" build/PasteTool.arm64 build/PasteTool.x86_64
rm -f build/PasteTool.arm64 build/PasteTool.x86_64

# 5. Ad-hoc Sign the App Bundle
echo "Signing app bundle..."
codesign --force --deep --sign - "${APP_DIR}"

echo "Build successful! The app is located at: $(pwd)/${APP_DIR}"
echo "You can copy it to your Applications folder or open it directly."
