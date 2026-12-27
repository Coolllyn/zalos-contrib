pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Zalos

ColumnLayout {
    id: previews
    required property ConversationInfoView info
    signal sectionRequested(string section)
    signal openViewerRequested(string msgId)
    spacing: 8

    InfoSectionHeader {
        objectName: "infoSectionMedia"
        Layout.leftMargin: Theme.dp(12)
        Layout.rightMargin: Theme.dp(12)
        iconName: "image"
        title: I18n.t("Ảnh/Video", "Photos/Videos")
        count: previews.info.sharedMediaCount
        onActivated: previews.sectionRequested("media")
    }
    GridLayout {
        visible: previews.info.sharedMediaCount > 0
        Layout.fillWidth: true
        Layout.leftMargin: Theme.dp(16)
        Layout.rightMargin: Theme.dp(16)
        columns: 4
        columnSpacing: 4
        rowSpacing: 4
        Repeater {
            model: previews.info.mediaPreview
            delegate: Item {
                id: mediaCell
                required property string msgId
                required property string thumb
                required property bool isVideo
                Layout.fillWidth: true
                Layout.preferredHeight: width
                Rectangle {
                    anchors.fill: parent
                    radius: 4
                    color: Theme.mediaPlaceholder
                    ZIcon {
                        objectName: "sharedMediaGlyph"
                        anchors.centerIn: parent
                        visible: !(mediaThumb.status === Image.Ready && TextUtils.urlText(mediaThumb.source) !== "")
                                 && !mediaCell.isVideo
                        name: "image"
                        size: 20
                        color: ThemeManager.secondaryTextColor
                    }
                }
                Image {
                    id: mediaThumb
                    anchors.fill: parent
                    source: mediaCell.thumb !== "" ? MediaSource.toSource(mediaCell.thumb) : ""
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 160
                    clip: true
                }
                ZIcon {
                    visible: mediaCell.isVideo
                    anchors.centerIn: parent
                    name: "play"
                    size: 20
                    color: "#FFFFFF"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: previews.openViewerRequested(mediaCell.msgId)
                }
            }
        }
    }

    ZDivider {
        Layout.leftMargin: Theme.dp(8)
        Layout.rightMargin: Theme.dp(8)
        Layout.topMargin: 8
        Layout.bottomMargin: 8
    }

    InfoSectionHeader {
        objectName: "infoSectionFiles"
        Layout.leftMargin: Theme.dp(12)
        Layout.rightMargin: Theme.dp(12)
        iconName: "file"
        title: I18n.t("File", "Files")
        count: previews.info.sharedFilesCount
        onActivated: previews.sectionRequested("files")
    }
    Repeater {
        model: previews.info.filePreview
        delegate: ZText {
            id: fileLine
            required property string title
            required property string url
            Layout.fillWidth: true
            Layout.leftMargin: Theme.dp(16)
            Layout.rightMargin: Theme.dp(16)
            text: fileLine.title
            elide: Text.ElideMiddle
            font.pixelSize: Theme.fontSmall
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: ZaloClient.files.open(fileLine.url, fileLine.title)
            }
        }
    }

    ZDivider {
        Layout.leftMargin: Theme.dp(8)
        Layout.rightMargin: Theme.dp(8)
        Layout.topMargin: 8
        Layout.bottomMargin: 8
    }

    InfoSectionHeader {
        objectName: "infoSectionLinks"
        Layout.leftMargin: Theme.dp(12)
        Layout.rightMargin: Theme.dp(12)
        iconName: "link"
        title: I18n.t("Link", "Links")
        count: previews.info.sharedLinksCount
        onActivated: previews.sectionRequested("links")
    }
    Repeater {
        model: previews.info.linkPreview
        delegate: ZText {
            id: linkLine
            required property string title
            required property string url
            Layout.fillWidth: true
            Layout.leftMargin: Theme.dp(16)
            Layout.rightMargin: Theme.dp(16)
            text: linkLine.title
            elide: Text.ElideRight
            font.pixelSize: Theme.fontSmall
            color: Theme.linkColor
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: ZaloClient.links.openLink(linkLine.url)
            }
        }
    }
}
