load("@rules_cc//cc:objc_library.bzl", "objc_library")
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
load("@build_bazel_rules_apple//apple:ios.bzl", "ios_application", "ios_ui_test", "ios_unit_test")
load("//build-system/bazel-utils:plist_fragment.bzl", "plist_fragment")
load("@build_bazel_rules_apple//apple/testing/default_runner:ios_test_runner.bzl", "ios_test_runner")
load("@rules_shell//shell:sh_binary.bzl", "sh_binary")

swift_library(
    name = "HarnessAppContext",
    module_name = "HarnessAppContext",
    srcs = glob(["AppContext/**/*.swift"]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/SSignalKit/SwiftSignalKit",
        "//submodules/Postbox",
        "//submodules/TelegramCore",
        # setupAccountManager lives here, not in TelegramCore.
        "//submodules/PasscodeCore",
        "//submodules/OpenSSLEncryptionProvider",
        "//submodules/AccountContext",
        "//submodules/FetchManagerImpl",
        "//submodules/TelegramUI:TelegramUI",
        "//submodules/TelegramPresentationData",
        "//submodules/TelegramUIPreferences",
        "//submodules/Display",
        # The generated stubs name every type AccountContext's own protocols mention, so this
        # target needs what //submodules/AccountContext itself deps on.
        "//submodules/AsyncDisplayKit",
        "//submodules/DeviceLocationManager",
        "//submodules/TemporaryCachedPeerDataManager",
        "//submodules/InAppPurchaseManager",
        "//submodules/TelegramUI/Components/AnimationCache",
        "//submodules/TelegramUI/Components/MultiAnimationRenderer",
        "//submodules/TelegramUI/Components/DCTAnimationCacheImpl",
        "//submodules/TelegramUI/Components/DCTMultiAnimationRendererImpl",
        "//submodules/TextFormat",
        "//submodules/WalletContext",
        "//submodules/TelegramAudio",
        "//submodules/MediaPlayer:UniversalMediaPlayer",
        "//submodules/MusicAlbumArtResources",
        "//submodules/Utils/RangeSet",
    ],
    visibility = ["//Tests:__subpackages__"],
)

plist_fragment(
    name = "HarnessInfoPlist",
    extension = "plist",
    template = """
    <key>CFBundleIdentifier</key>
    <string>org.telegram.ChatListHarness</string>
    <key>CFBundleName</key>
    <string>ChatListHarness</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>UILaunchScreen</key>
    <dict/>
    <key>UISupportedInterfaceOrientations</key>
    <array>
        <string>UIInterfaceOrientationPortrait</string>
        <string>UIInterfaceOrientationLandscapeLeft</string>
        <string>UIInterfaceOrientationLandscapeRight</string>
    </array>
    <key>UIApplicationSceneManifest</key>
    <dict>
        <key>UIApplicationSupportsMultipleScenes</key>
        <false/>
        <key>UISceneConfigurations</key>
        <dict>
            <key>UIWindowSceneSessionRoleApplication</key>
            <array>
                <dict>
                    <key>UISceneConfigurationName</key>
                    <string>Default</string>
                    <key>UISceneDelegateClassName</key>
                    <string>ChatListHarnessSceneDelegate</string>
                </dict>
            </array>
        </dict>
    </dict>
    """
)

swift_library(
    name = "ChatListHarnessLib",
    module_name = "ChatListHarnessLib",
    srcs = glob(["Sources/**/*.swift"]),
    deps = [
        ":HarnessAppContext",
        "//submodules/Display",
        "//submodules/SSignalKit/SwiftSignalKit",
        "//submodules/Postbox",
        "//submodules/TelegramCore",
        "//submodules/AccountContext",
        "//submodules/TelegramUI/Components/ChatList/ChatListV2Screen",
    ],
)

ios_application(
    name = "ChatListHarness",
    bundle_id = "org.telegram.ChatListHarness",
    families = ["iphone"],
    # ContextUI pulls LegacyComponents, whose TGMediaPickerGalleryVideoItemView references
    # MPVolumeView. The Telegram app target links MediaPlayer implicitly; a standalone app does not.
    linkopts = ["-framework", "MediaPlayer"],
    minimum_os_version = "15.0",
    infoplists = [":HarnessInfoPlist"],
    # `defaultPresentationStrings` force-unwraps getAppBundle().path(forResource: "Localizable"…),
    # and getAppBundle() is NSBundle.mainBundle for a plain app — so without these the harness
    # traps at launch the moment it builds a PresentationData.
    resources = [
        "//Telegram:AppStringResources",
        "//Telegram:GeneratedPresentationStrings/Resources/PresentationStrings.data",
        # The panel's icons (send, attach, mic, …) are `UIImage(bundleImageName:)` lookups into
        # this catalogue; without it they render blank and the panel looks broken.
        "//submodules/TelegramUI:TelegramUIAssets",
        # Sounds and animations (the send/mic/video button morphs are `.tgs` resources here).
        "//submodules/TelegramUI:TelegramUIResources",
        # The voice-record button and its overlay draw from LegacyComponents' own bundle.
        "//submodules/LegacyComponents:LegacyComponentsResources",
        "//submodules/LegacyComponents:LegacyComponentsAssets",
    ],
    deps = [
        ":ChatListHarnessMain",
        ":ChatListHarnessLib",
    ],
    visibility = ["//Tests:__subpackages__"],
)



objc_library(
    name = "ChatListHarnessMain",
    srcs = ["Main/main.m"],
    sdk_frameworks = ["UIKit"],
)
