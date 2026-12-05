//
//  TabView.swift
//  LiveContainerSwiftUI
//
//  Created by s s on 2024/8/21.
//

import Foundation
import SwiftUI
import UIKit


private struct LCTabBarVisibility: ViewModifier {
    let isHidden: Bool

    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content.toolbar(isHidden ? .hidden : .visible, for: .tabBar)
        } else {
            content
                .onAppear {
                    UITabBar.appearance().isHidden = isHidden
                }
                .onChange(of: isHidden) { hidden in
                    UITabBar.appearance().isHidden = hidden
                }
        }
    }
}

// A restrained press response shared by SwiftUI controls across LiveContainer.
private struct LCTabBarMaterialModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *) {
            content
                .toolbarBackground(.ultraThinMaterial, for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
        } else {
            content
        }
    }
}

private struct LCMotionButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.68),
                value: configuration.isPressed
            )
    }
}


struct LCTabView: View {
    @State var errorShow = false
    @State var crashReportShow = false
    @State private var showHiddenSources = false
    @State private var hasOpenContainerApp = MultitaskManager.isMultitasking()
    @State var errorInfo = ""
    
    @EnvironmentObject var sharedModel : SharedModel
    @EnvironmentObject var sceneDelegate: SceneDelegate
    @State var shouldToggleMainWindowOpen = false
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject var downloadHelper = DownloadHelper()

    let pub = NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification)
    
    var body: some View {
        TabView(selection: $sharedModel.selectedTab) {
            LCHomeView()
                .tabItem { Label("首页", systemImage: "house.fill") }
                .tag(LCTabIdentifier.home)

            LCAppListView()
                .tabItem { Label("lc.tabView.apps".loc, systemImage: "square.stack.3d.up.fill") }
                .tag(LCTabIdentifier.apps)

            if DataManager.shared.model.multiLCStatus != 2 {
                LCTweaksView()
                    .tabItem { Label("lc.tabView.tweaks".loc, systemImage: "wrench.and.screwdriver") }
                    .tag(LCTabIdentifier.tweaks)
            }

            LCSettingsView()
                .tabItem { Label("lc.tabView.settings".loc, systemImage: "gearshape.fill") }
                .tag(LCTabIdentifier.settings)
        }
        .modifier(LCTabBarVisibility(isHidden: hasOpenContainerApp))
        .modifier(LCTabBarMaterialModifier())
        .buttonStyle(LCMotionButtonStyle())
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.86), value: sharedModel.selectedTab)
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.84), value: hasOpenContainerApp)
        .onAppear {
            hasOpenContainerApp = MultitaskManager.isMultitasking()
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .lcMultitaskContainerStateDidChange)
                .receive(on: DispatchQueue.main)
        ) { _ in
            withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.84)) {
                hasOpenContainerApp = MultitaskManager.isMultitasking()
            }
        }
        .tint(.blue)
        .background {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()
        }
        .preferredColorScheme(nil)
        .sheet(isPresented: $showHiddenSources) {
            NavigationView {
                LCSourcesView()
                    .navigationTitle("lc.tabView.sources".loc)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("lc.common.done".loc) { showHiddenSources = false }
                        }
                    }
            }
        }
        .downloadAlert(helper: downloadHelper)
        .environmentObject(downloadHelper)
        .alert("lc.common.error".loc, isPresented: $errorShow){
            Button("lc.common.ok".loc, action: {
            })
            Button("lc.common.copy".loc, action: {
                copyError()
            })
        } message: {
            Text(errorInfo)
        }
        .sheet(isPresented: $crashReportShow) {
            NavigationView {
                ScrollView {
                    Text(errorInfo)
                        .font(.system(size: 12).monospaced())
                        .fixedSize(horizontal: false, vertical: false)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        if #available(iOS 16.0, *) {
                            if let log = UserDefaults.lcShared().url(forKey: "LC32BitTranslationLayerLogFile") {
                                ShareLink(item: log)
                            } else {
                                ShareLink(item: errorInfo)
                            }
                        } else {
                            Button("lc.common.copy".loc) {
                                copyError()
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("lc.common.ok".loc, action: {
                            crashReportShow = false
                        })
                    }
                }
                .navigationTitle("lc.common.error".loc)
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .task {
            closeDuplicatedWindow()
            checkLastLaunchError()
            checkTeamId()
            checkAndSaveBundleId()
            checkGetTaskAllow()
            checkPrivateContainerBookmark()
        }
        .onReceive(pub) { out in
            if let scene1 = sceneDelegate.window?.windowScene, let scene2 = out.object as? UIWindowScene, scene1 == scene2 {
                if shouldToggleMainWindowOpen {
                    DataManager.shared.model.mainWindowOpened = false
                }
            }
        }
        .onOpenURL { url in
            dispatchURL(url: url)
        }
    }
    
    
    func dispatchURL(url: URL) {
        repeat {
            if url.isFileURL {
                sharedModel.selectedTab = .apps
                break
            }
            if url.scheme?.lowercased() == "sidestore" {
                sharedModel.selectedTab = .apps
                break
            }
            
            guard let host = url.host?.lowercased() else {
                return
            }
            
            switch host {
            case "livecontainer-launch", "install", "open-web-page", "open-url":
                sharedModel.selectedTab = .apps
            case "certificate":
                sharedModel.selectedTab = .settings
            case "source":
                // Keep Sources functional but hidden from the bottom tab bar.
                showHiddenSources = true
            default:
                return
            }
            
        } while(false)

        sharedModel.deepLink = url
    }
    
    func closeDuplicatedWindow() {
        if let session = sceneDelegate.window?.windowScene?.session, DataManager.shared.model.mainWindowOpened {
            UIApplication.shared.requestSceneSessionDestruction(session, options: nil) { e in
                print(e)
            }
        } else {
            shouldToggleMainWindowOpen = true
        }
        DataManager.shared.model.mainWindowOpened = true
    }
    
    func checkLastLaunchError() {
        var errorStr = UserDefaults.standard.string(forKey: "error")
        
        if errorStr == nil && UserDefaults.standard.bool(forKey: "SigningInProgress") {
            errorStr = "lc.signer.crashDuringSignErr".loc
            UserDefaults.standard.removeObject(forKey: "SigningInProgress")
        }
        
        guard let errorStr else {
            return
        }
        UserDefaults.standard.removeObject(forKey: "error")
        errorInfo = errorStr
        crashReportShow = true
    }
    
    func copyError() {
        UIPasteboard.general.string = errorInfo
    }
    
    func checkTeamId() {
        if let certificateTeamId = UserDefaults.standard.string(forKey: "LCCertificateTeamId") {
            if DataManager.shared.model.multiLCStatus != 2 {
                return
            }
            
            guard let primaryLCTeamId = Bundle.main.infoDictionary?["PrimaryLiveContainerTeamId"] as? String else {
                print("Unable to find PrimaryLiveContainerTeamId")
                return
            }
            if certificateTeamId != primaryLCTeamId {
                errorInfo = "lc.settings.multiLC.teamIdMismatch".loc
                errorShow = true
                return
            }
            return
        }
        
        guard let currentTeamId = LCSharedUtils.teamIdentifier() else {
            print("Failed to determine team id.")
            return
        }
        
        if DataManager.shared.model.multiLCStatus == 2 {
            guard let primaryLCTeamId = Bundle.main.infoDictionary?["PrimaryLiveContainerTeamId"] as? String else {
                print("Unable to find PrimaryLiveContainerTeamId")
                return
            }
            if currentTeamId != primaryLCTeamId {
                errorInfo = "lc.settings.multiLC.teamIdMismatch".loc
                errorShow = true
                return
            }
        }
        UserDefaults.standard.set(currentTeamId, forKey: "LCCertificateTeamId")
    }
    
    func checkAndSaveBundleId() {
        if DataManager.shared.model.multiLCStatus == 2 {
            let scheme = UserDefaults.lcAppUrlScheme() ?? ""
            LCUtils.appGroupUserDefault.set(Bundle.main.bundleIdentifier, forKey: "LCBundleID.\(scheme)")
        }
        
        if UserDefaults.standard.bool(forKey: "LCBundleIdChecked") {
            return
        }
        
        let task = SecTaskCreateFromSelf(nil)
        guard let value = SecTaskCopyValueForEntitlement(task, "application-identifier" as CFString, nil), let appIdentifier = value.takeRetainedValue() as? String else {
            errorInfo = "Unable to determine application-identifier"
            errorShow = true
            return
        }
        
        guard let bundleId = Bundle.main.bundleIdentifier else {
            return
        }
        
        var correctBundleId = ""
        if appIdentifier.count > 11 {
            let startIndex = appIdentifier.index(appIdentifier.startIndex, offsetBy: 11)
            correctBundleId = String(appIdentifier[startIndex...])
        }
        
        if(bundleId != correctBundleId) {
            errorInfo = "lc.settings.bundleIdMismatch %@ %@".localizeWithFormat(bundleId, correctBundleId)
            errorShow = true
        }
        UserDefaults.standard.set(true, forKey: "LCBundleIdChecked")
    }
    
    func checkGetTaskAllow() {
        let task = SecTaskCreateFromSelf(nil)
        guard let value = SecTaskCopyValueForEntitlement(task, "get-task-allow" as CFString, nil), (value.takeRetainedValue() as? NSNumber)?.boolValue ?? false else {
            errorInfo = "lc.settings.notDevCert".loc
            errorShow = true
            return
        }
    }
    
    func checkPrivateContainerBookmark() {
        if sharedModel.multiLCStatus == 2 {
            return
        }
        if LCUtils.appGroupUserDefault.object(forKey: "LCLaunchExtensionPrivateDocBookmark") != nil {
            return
        }
        
        guard let bookmark = LCUtils.bookmark(for: LCPath.docPath) else {
            errorInfo = "Failed to create bookmark for Documents folder?"
            errorShow = true
            return
        }
        LCUtils.appGroupUserDefault.set(bookmark, forKey: "LCLaunchExtensionPrivateDocBookmark")
    }
}


// MARK: - LiveContainer Home

struct LCHomeView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false
    @State private var hasShownContent = false

    var body: some View {
        NavigationView {
            List {
                homeOverview
                quickActions
                quickLaunch
                if #available(iOS 16.0, *) {
                    LCHomeMultitaskSummary()
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color(uiColor: .systemGroupedBackground))
            .opacity(hasShownContent || reduceMotion ? 1 : 0)
            .offset(y: hasShownContent || reduceMotion ? 0 : 8)
            .onAppear {
                guard !hasShownContent else { return }
                if reduceMotion {
                    hasShownContent = true
                } else {
                    withAnimation(.spring(response: 0.52, dampingFraction: 0.9).delay(0.03)) {
                        hasShownContent = true
                    }
                }
            }
            .navigationTitle("LiveContainer")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        sharedModel.selectedTab = .settings
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("设置")
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var homeOverview: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(
                            LinearGradient(
                                colors: [Color.blue, Color.purple.opacity(0.88)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                        )
                    VStack(alignment: .leading, spacing: 3) {
                        Text("签名与运行中心")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.primary)
                        Text("SideStore + LiveContainer")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.green)
                        .accessibilityLabel("应用中心已就绪")
                }

                HStack(spacing: 8) {
                    Label("\(sharedModel.apps.count) 个应用", systemImage: "square.grid.2x2")
                    Spacer()
                    Text("快速管理与启动")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }
            .padding(.vertical, 7)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
        }
    }

    private var quickActions: some View {
        Section {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                homeActionCard(title: "导入 IPA", subtitle: "从文件安装", symbol: "square.and.arrow.down.fill", tint: .blue) {
                    openAppList(action: .chooseIPA)
                }
                homeActionCard(title: "在线安装", subtitle: "输入安装链接", symbol: "link", tint: .purple) {
                    openAppList(action: .installFromURL)
                }
                homeActionCard(title: "内置浏览器", subtitle: "浏览与下载", symbol: "safari.fill", tint: .teal) {
                    openAppList(action: .openBrowser)
                }
                homeActionCard(title: "应用管理", subtitle: "查看已安装应用", symbol: "square.stack.3d.up.fill", tint: .orange) {
                    sharedModel.selectedTab = .apps
                }
            }
            .padding(.vertical, 5)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
        } header: {
            Text("快捷入口")
        }
    }

    private func homeActionCard(title: String, subtitle: String, symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 38, height: 38)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.045), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
        .buttonStyle(LCMotionButtonStyle())
        .accessibilityElement(children: .combine)
    }

    private var quickLaunch: some View {
        Section {
            if sharedModel.apps.isEmpty {
                Button {
                    openAppList(action: .chooseIPA)
                } label: {
                    Label("导入第一个应用", systemImage: "plus.app")
                }
            } else {
                ForEach(Array(sharedModel.apps.prefix(4)), id: \.self) { app in
                    Button {
                        sharedModel.requestedQuickLaunchApp = app
                        sharedModel.selectedTab = .apps
                    } label: {
                        HStack(spacing: 12) {
                            Image(uiImage: app.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                                .resizable()
                                .scaledToFit()
                                .frame(width: 42, height: 42)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(app.displayName)
                                    .foregroundStyle(.primary)
                                Text(app.version)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .buttonStyle(LCMotionButtonStyle())
                    .accessibilityLabel("启动 \(app.displayName)")
                }

                Button {
                    sharedModel.selectedTab = .apps
                } label: {
                    HStack {
                        Text("全部应用")
                        Spacer()
                        Text("\(sharedModel.apps.count)")
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        } header: {
            Text("快速启动")
        } footer: {
            Text("\(sharedModel.apps.count) 个可用应用")
        }
    }

    private func openAppList(action: LCHomeAction) {
        sharedModel.requestedHomeAction = action
        sharedModel.selectedTab = .apps
    }
}

@available(iOS 16.0, *)
private struct LCHomeMultitaskSummary: View {
    @ObservedObject private var dockManager = MultitaskDockManager.shared

    var body: some View {
        Section {
            if dockManager.apps.isEmpty {
                Label("暂无运行中的多任务窗口", systemImage: "rectangle.on.rectangle")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(dockManager.apps.prefix(3)), id: \.id) { app in
                    Label(app.appName, systemImage: "app")
                }
            }
        } header: {
            Text("多任务")
        } footer: {
            Text(dockManager.apps.isEmpty ? "当前没有正在运行的窗口" : "\(dockManager.apps.count) 个窗口正在运行")
        }
    }
}
