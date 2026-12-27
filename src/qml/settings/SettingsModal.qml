pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import QtQuick.Layouts
import Zalos

Item {
    id: root
    readonly property bool compactWindow: (Window.window ? Window.window.width : 1000) < Theme.dp(720)
    readonly property bool shortWindow: (Window.window ? Window.window.height : 800) < Theme.dp(600)
    anchors.fill: parent
    visible: ZaloClient.ui.showSettingsModal
    z: 998

    readonly property var systemSounds: ZaloClient.soundPreview.systemSounds
    property int currentIndex: -1
    property string currentTab: ""
    property string currentPage: ""

    readonly property bool compact: dialogCard.width < Math.max(Theme.dp(500), navRail.naturalWidth + Theme.dp(260))

    property string pendingSection: ""

    function openTab(index: int): void {
        const tab = tabRepeater.itemAt(index) as NavTab;
        if (!tab) return;
        root.currentIndex = index;
        root.currentTab = tab.key;
        root.currentPage = tab.page;
    }

    function stepTab(delta: int): void {
        root.openTab(Math.max(0, Math.min(tabRepeater.count - 1, root.currentIndex + delta)));
    }

    function openInitialTab(): void {
        for (let i = 0; i < tabRepeater.count; ++i) {
            const tab = tabRepeater.itemAt(i) as NavTab;
            if (tab && tab.key === ZaloClient.ui.settingsInitialTab) {
                root.openTab(i);
                return;
            }
        }
        root.openTab(0);
    }

    function applyInitialTab(): void {
        root.openInitialTab();
        pendingSection = ZaloClient.ui.settingsInitialSection;
        pendingScrollY = -1;
        scrollToPendingSection(0);
    }

    onCurrentTabChanged: (settingsScroll.contentItem as Flickable).contentY = 0

    property int pendingScrollAttempt: 0
    property real pendingScrollY: -1
    Timer {
        id: pendingScrollTimer
        interval: 16
        onTriggered: root.scrollToPendingSection(root.pendingScrollAttempt)
    }

    function scrollToPendingSection(attempt: int): void {
        if (pendingSection === "") return;
        const page = currentTab === "data" ? (tabLoader.item as SettingsDataTab) : null;
        const target = !page ? null
            : (pendingSection === "backup" ? page.backupSectionItem
               : (pendingSection === "autosave" ? page.autoSaveSectionItem : null));
        if (!target || target.height <= 0 || target.y <= 0) {
            if (attempt < 8) {
                root.pendingScrollAttempt = attempt + 1;
                pendingScrollTimer.restart();
            }
            return;
        }
        const flick = (settingsScroll.contentItem as Flickable);
        const pad = contentContainer.contentPadding;
        const maxY = flick.contentHeight - flick.height;
        const y = PopupPlacement.mapY(target, contentContainer, 0, 0) - pad;
        flick.contentY = Math.max(0, Math.min(y, maxY));
        const settled = Math.abs(y - pendingScrollY) < 1;
        pendingScrollY = y;
        if ((y > maxY || !settled) && attempt < 8) {
            root.pendingScrollAttempt = attempt + 1;
            pendingScrollTimer.restart();
            return;
        }
        pendingSection = "";
    }

    function onShown(): void {
        applyInitialTab();
        tabFlick.forceActiveFocus();
        ZaloClient.soundPreview.loadSystemSounds();
    }

    Component.onCompleted: {
        if (visible) root.onShown();
    }
    onVisibleChanged: {
        if (visible) root.onShown();
    }

    Connections {
        target: ZaloClient.ui
        function onSettingsModalChanged(): void {
            if (ZaloClient.ui.showSettingsModal)
                root.applyInitialTab();
        }
    }

    component NavTab: Rectangle {
        id: tabItem
        objectName: "settingsNavTab"
        required property int index
        required property string key
        required property string iconName
        required property string vi
        required property string en
        required property string page
        readonly property string tabLabel: I18n.t(tabItem.vi, tabItem.en)
        readonly property bool active: root.currentIndex === tabItem.index

        TextMetrics {
            id: tabMetrics
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontBody
            font.weight: Font.DemiBold
            text: tabItem.tabLabel
        }

        Layout.fillWidth: true
        implicitWidth: Theme.dp(12) + tabIcon.scaledSize + Theme.dp(10)
                       + Math.max(Math.ceil(tabMetrics.advanceWidth), Math.ceil(tabMetrics.boundingRect.width))
                       + Theme.dp(14)
        Layout.preferredHeight: Theme.dp(40)
        radius: Theme.dp(8)
        color: active ? (ThemeManager.selectedColor)
                      : (tabMouse.containsMouse ? (ThemeManager.hoverColor) : ThemeManager.hoverClearColor)

        ZIcon {
            id: tabIcon
            objectName: "settingsNavIcon"
            x: root.compact ? Math.round((tabItem.width - width) / 2) : Theme.dp(12)
            anchors.verticalCenter: tabItem.verticalCenter
            name: tabItem.iconName
            size: 18
            color: tabItem.active ? Theme.zaloBlueTonalText : ThemeManager.secondaryTextColor
        }

        ZText {
            objectName: "settingsNavLabel"
            visible: !root.compact
            anchors.left: tabIcon.right
            anchors.leftMargin: Theme.dp(10)
            anchors.right: tabItem.right
            anchors.rightMargin: Theme.dp(10)
            anchors.verticalCenter: tabItem.verticalCenter
            text: tabItem.tabLabel
            font.weight: tabItem.active ? Font.DemiBold : Font.Normal
            color: tabItem.active ? Theme.zaloBlueTonalText : ThemeManager.textColor
            elide: Text.ElideRight
        }

        MouseArea {
            id: tabMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true
            onClicked: root.openTab(tabItem.index)
        }

        ZLazyTip {
            host: tabItem
            shown: root.compact && tabMouse.containsMouse
            openDelay: 400
            text: tabItem.tabLabel
        }
    }

    ZModalScrim {
        shade: 0.55
        onDismissed: ZaloClient.ui.closeSettings()
    }

    Rectangle {
        id: dialogCard
        anchors.centerIn: parent
        readonly property bool fullWindow: root.compactWindow || root.shortWindow
        width: fullWindow ? root.width : Math.max(0, Math.min(root.width - Theme.dp(32), Theme.dp(820)))
        height: fullWindow ? root.height : Math.max(0, Math.min(root.height - Theme.dp(32),
                                     Math.max(Theme.dp(520), Theme.dp(52) + contentContainer.implicitHeight + Theme.dp(8),
                                              Theme.dp(78) + tabColumn.implicitHeight)))
        Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        radius: fullWindow ? 0 : Theme.radiusLarge
        color: ThemeManager.surfaceColor
        border.width: 0
        clip: true

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onWheel: function(wheel: WheelEvent): void { wheel.accepted = true; }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: dialogCard.fullWindow ? 0 : 1
            spacing: 0

            Item {
                id: settingsHeaderBar
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.dp(52)

                ZText {
                    anchors.left: settingsHeaderBar.left
                    anchors.leftMargin: Theme.dp(20)
                    anchors.right: closeButton.left
                    anchors.rightMargin: Theme.dp(12)
                    anchors.verticalCenter: settingsHeaderBar.verticalCenter
                    text: I18n.t("Cài đặt", "Settings")
                    font.weight: Font.DemiBold
                    font.pixelSize: Theme.fontTitle
                    elide: Text.ElideRight
                }

                ZIconButton {
                    id: closeButton
                    anchors.right: settingsHeaderBar.right
                    anchors.rightMargin: Theme.dp(12)
                    anchors.verticalCenter: settingsHeaderBar.verticalCenter
                    width: Theme.dp(32)
                    height: Theme.dp(32)
                    iconName: "close"
                    iconSize: 14
                    iconColor: ThemeManager.secondaryTextColor
                    tooltip: I18n.t("Đóng", "Close")
                    onClicked: ZaloClient.ui.closeSettings()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                Rectangle {
                    id: navRail
                    objectName: "settingsNavRail"
                    readonly property int naturalWidth: Math.max(
                        Theme.dp(196),
                        Math.ceil(tabColumn.implicitWidth) + Theme.dp(17) + (tabFlick.contentHeight > tabFlick.height ? Theme.dp(8) : 0)
                    )
                    Layout.fillHeight: true
                    Layout.preferredWidth: root.compact ? Theme.dp(56) : navRail.naturalWidth
                    Layout.minimumWidth: root.compact ? Theme.dp(56) : navRail.naturalWidth
                    color: "transparent"

                    Rectangle {
                        antialiasing: true
                        objectName: "settingsNavDivider"
                        x: navRail.width - 1
                        y: tabFlick.y
                        width: 1
                        height: Math.min(tabColumn.implicitHeight, tabFlick.height)
                        color: ThemeManager.borderColor
                    }

                    Flickable {
                        id: tabFlick
                        T.ScrollBar.vertical: ZScrollBar { policy: T.ScrollBar.AsNeeded }
                        anchors.fill: parent
                        anchors.topMargin: Theme.dp(12)
                        anchors.bottomMargin: Theme.dp(12)
                        anchors.leftMargin: Theme.dp(8)
                        anchors.rightMargin: Theme.dp(9)
                        contentHeight: tabColumn.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true
                        activeFocusOnTab: true
                        TapHandler {
                            gesturePolicy: TapHandler.ReleaseWithinBounds
                            onTapped: tabFlick.forceActiveFocus()
                        }
                        Keys.onUpPressed: function(event: KeyEvent): void { root.stepTab(-1); event.accepted = true; }
                        Keys.onDownPressed: function(event: KeyEvent): void { root.stepTab(1); event.accepted = true; }

                        ColumnLayout {
                            id: tabColumn
                            width: tabFlick.width
                            spacing: Theme.dp(2)

                            Repeater {
                                id: tabRepeater
                                model: ListModel {
                                    ListElement { key: "general"; iconName: "settings"; vi: "Cài đặt chung"; en: "General"; page: "SettingsGeneralTab.qml" }
                                    ListElement { key: "appearance"; iconName: "palette"; vi: "Giao diện chung"; en: "Appearance"; page: "SettingsAppearanceTab.qml" }
                                    ListElement { key: "navigation"; iconName: "sidebar_panel"; vi: "Thanh điều hướng"; en: "Navigation bar"; page: "SettingsNavigationTab.qml" }
                                    ListElement { key: "conversations"; iconName: "format_list_bulleted"; vi: "Hội thoại"; en: "Conversations"; page: "SettingsConversationTab.qml" }
                                    ListElement { key: "chat"; iconName: "chat"; vi: "Trò chuyện"; en: "Chat Settings"; page: "SettingsChatTab.qml" }
                                    ListElement { key: "notifications"; iconName: "bell"; vi: "Thông báo"; en: "Notifications"; page: "SettingsNotificationsTab.qml" }
                                    ListElement { key: "privacy"; iconName: "lock"; vi: "Quyền riêng tư"; en: "Privacy"; page: "SettingsPrivacyTab.qml" }
                                    ListElement { key: "security"; iconName: "shield"; vi: "Bảo mật"; en: "Security"; page: "SettingsSecurityTab.qml" }
                                    ListElement { key: "data"; iconName: "archive"; vi: "Dữ liệu"; en: "Data"; page: "SettingsDataTab.qml" }
                                    ListElement { key: "cache"; iconName: "trash"; vi: "Bộ nhớ tạm"; en: "Temporary cache"; page: "SettingsCacheTab.qml" }
                                    ListElement { key: "about"; iconName: "info"; vi: "Về ứng dụng"; en: "About"; page: "SettingsAboutTab.qml" }
                                }
                                delegate: NavTab {}
                            }
                        }
                    }
                }

                ZScrollView {
                    id: settingsScroll
                    objectName: "settingsScroll"
                    T.ScrollBar.vertical.objectName: "settingsScrollBar"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: availableWidth
                    T.ScrollBar.horizontal.policy: T.ScrollBar.AlwaysOff

                    Item {
                        id: contentContainer
                        width: settingsScroll.availableWidth
                        implicitHeight: tabLoader.implicitHeight + 2 * contentPadding

                        readonly property int contentPadding: root.compact ? Theme.dp(14) : Theme.dp(20)

                        function syncTabProps(): void {
                            if (!tabLoader.item) return;
                            if (root.currentTab === "appearance") {
                                (tabLoader.item as SettingsAppearanceTab).compact = root.compact;
                            } else if (root.currentTab === "navigation") {
                                (tabLoader.item as SettingsNavigationTab).compact = root.compact;
                            } else if (root.currentTab === "notifications") {
                                (tabLoader.item as SettingsNotificationsTab).systemSounds = root.systemSounds;
                            }
                        }

                        Connections {
                            target: root
                            function onCompactChanged(): void { contentContainer.syncTabProps(); }
                            function onSystemSoundsChanged(): void { contentContainer.syncTabProps(); }
                        }

                        Loader {
                            id: tabLoader
                            x: contentContainer.contentPadding
                            y: contentContainer.contentPadding
                            width: contentContainer.width - 2 * contentContainer.contentPadding
                            source: root.currentPage !== "" ? Qt.resolvedUrl(root.currentPage) : ""
                            onLoaded: {
                                contentContainer.syncTabProps();
                                if (root.currentTab === "data") root.scrollToPendingSection(0);
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            objectName: "settingsDialogBorder"
            visible: !dialogCard.fullWindow
            anchors.fill: parent
            z: 100
            radius: dialogCard.radius
            color: "transparent"
            border.color: ThemeManager.borderColor
            border.width: 1
        }
    }
}
