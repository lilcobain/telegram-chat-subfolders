import Foundation
import UIKit
import Display
import SwiftSignalKit
import HarnessAppContext
import ChatListV2Screen
import AccountContext
import TelegramCore
import Postbox

@objc(ChatListHarnessApplication)
public final class ChatListHarnessApplication: UIApplication {}

@objc(ChatListHarnessAppDelegate)
public final class ChatListHarnessAppDelegate: NSObject, UIApplicationDelegate {
    public func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Default", sessionRole: session.role)
        configuration.delegateClass = ChatListHarnessSceneDelegate.self
        return configuration
    }
}

@objc(ChatListHarnessSceneDelegate)
public final class ChatListHarnessSceneDelegate: NSObject, UIWindowSceneDelegate {
    public var window: UIWindow?
    private var disposable: Disposable?
    private var context: HarnessAccountContext?

    public func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        let loading = ChatListHost()
        loading.view.backgroundColor = .systemBackground
        window.rootViewController = loading
        self.window = window
        window.makeKeyAndVisible()
        self.disposable = (HarnessAccount.make()
        |> mapToSignal { account in
            return seed(account) |> map { _ in account }
        }
        |> deliverOnMainQueue).start(next: { [weak self] account in
            guard let self else { return }
            let context = HarnessAccountContext(account: account, settings: HarnessSettings())
            self.context = context
            let screen = ChatListV2Screen(context: context, location: .chatList(groupId: .root), controlsHistoryPreload: false, hideNetworkActivityStatus: true, previewing: false, enableDebugActions: false, isSideList: false)
            loading.install(screen)
        })
    }
}

private func seed(_ harness: HarnessAccount) -> Signal<Void, NoError> {
    let names = ["Cat", "Pepe", "Dog", "Penguin", "Digital Nomads", "16Bit Team"]
    let peers = names.enumerated().map { index, name in
        TelegramUser(id: PeerId(namespace: Namespaces.Peer.CloudUser, id: PeerId.Id._internalFromInt64Value(Int64(778000 + index))), accessHash: nil, firstName: name, lastName: nil, username: nil, phone: nil, photo: [], botInfo: nil, restrictionInfo: nil, flags: [], emojiStatus: nil, usernames: [], storiesHidden: nil, nameColor: nil, backgroundEmojiId: nil, profileColor: nil, profileBackgroundEmojiId: nil, subscriberCount: nil, verificationIconFileId: nil)
    }
    return harness.account.postbox.transaction { transaction -> Void in
        // This account has no server that can fill the initial chat-list gaps.
        for hole in transaction.allChatListHoles(groupId: .root) {
            transaction.replaceChatListHole(groupId: .root, index: hole.index, hole: nil)
        }
        updatePeersCustom(transaction: transaction, peers: peers, update: { _, peer in peer })
        let now = Int32(Date().timeIntervalSince1970)
        for (index, peer) in peers.enumerated() {
            let message = StoreMessage(id: MessageId(peerId: peer.id, namespace: Namespaces.Message.Cloud, id: 1), customStableId: nil, globallyUniqueId: nil, groupingKey: nil, threadId: nil, timestamp: now - Int32(index * 60), flags: [.Incoming], tags: [], globalTags: [], localTags: [], forwardInfo: nil, authorId: peer.id, text: "Hello from \(names[index])", attributes: [], media: [])
            _ = transaction.addMessages([message], location: .UpperHistoryBlock)
            transaction.updatePeerChatListInclusion(peer.id, inclusion: .ifHasMessagesOrOneOf(groupId: .root, pinningIndex: nil, minTimestamp: nil))
        }
    }
}

private final class ChatListHost: UIViewController {
    private var screen: ChatListV2Screen?
    private var previousSize: CGSize = .zero
    private var previousInsets: UIEdgeInsets = .zero

    func install(_ child: ChatListV2Screen) {
        guard screen == nil else { return }
        screen = child
        addChild(child)
        child.view.frame = view.bounds
        view.addSubview(child.view)
        child.didMove(toParent: self)
        view.setNeedsLayout()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let screen, let scene = view.window?.windowScene else { return }
        let size = view.bounds.size
        let safe = view.safeAreaInsets
        guard size.width > 0, size.height > 0, previousSize != size || previousInsets != safe else { return }
        previousSize = size
        previousInsets = safe
        screen.view.frame = view.bounds
        let status = scene.statusBarManager?.statusBarFrame.height ?? safe.top
        let layout = ContainerViewLayout(
            size: size,
            metrics: LayoutMetrics(widthClass: .compact, heightClass: size.height > size.width ? .regular : .compact, orientation: scene.interfaceOrientation, windowSize: size),
            deviceMetrics: DeviceMetrics(screenSize: scene.screen.bounds.size, scale: scene.screen.scale, statusBarHeight: status, onScreenNavigationHeight: safe.bottom > 0 ? safe.bottom : nil),
            intrinsicInsets: .zero, safeInsets: safe, reservedCorners: .none, division: nil,
            additionalInsets: .zero, statusBarHeight: status, inputHeight: nil,
            inputHeightIsInteractivellyChanging: false, inVoiceOver: UIAccessibility.isVoiceOverRunning,
            presentedInFormSheet: false
        )
        screen.containerLayoutUpdated(layout, transition: ContainedViewLayoutTransition.immediate)
    }
}
