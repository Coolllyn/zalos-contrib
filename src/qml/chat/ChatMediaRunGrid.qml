pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Zalos

Item {
    id: runItem
    required property MediaRunView run
    required property real maxBubble
    required property real listWidth
    required property bool bubbleRight
    required property bool inViewport

    signal menuRequested(Item item, var info, real mx, real my)
    signal viewerRequested(string msgId)

    readonly property real maxW: Math.max(150, Math.min(runItem.maxBubble, runItem.listWidth - 140))
    readonly property real maxH: Theme.dp(560)
    readonly property int runRevision: runItem.run.revision
    MediaRunLayoutBox {
        id: layoutBox
        run: runItem.run
        availableWidth: runItem.maxW
        maxHeight: runItem.maxH
        bubbleRight: runItem.bubbleRight
        revision: runItem.runRevision
    }
    implicitWidth: layoutBox.width
    implicitHeight: layoutBox.height
    Repeater {
        model: layoutBox.cells
        delegate: Item {
            id: tile
            objectName: "mediaRunTile"
            required property mediaRunCell modelData
            readonly property MediaTileView media: tile.modelData.tile
            readonly property bool sticker: tile.media.isSticker
            x: tile.modelData.x
            y: tile.modelData.y
            width: tile.modelData.width
            height: tile.modelData.height
            Loader {
                id: mediaLoader
                anchors.fill: tile
                sourceComponent: tile.sticker ? stickerComp : imageComp
            }
            readonly property ZRoundedImage tileImage: tile.sticker ? null : (mediaLoader.item as ZRoundedImage)
            readonly property ZSticker tileSticker: tile.sticker ? (mediaLoader.item as ZSticker) : null
            Component {
                id: imageComp
                ZRoundedImage {
                    cache: false
                    autoRetryRecent: tile.media.ts > 0 && (TextUtils.nowMs() - tile.media.ts) < 300000
                    animate: runItem.inViewport
                    source: tile.media.mediaUrl
                    animatedSource: tile.media.animatedUrl
                    errorGlyph: false
                }
            }
            Component {
                id: stickerComp
                ZSticker {
                    info: tile.media.stickerInfo
                    fallbackUrl: tile.media.mediaUrl
                    playing: tile.sticker && runItem.inViewport
                }
            }
            ColumnLayout {
                objectName: "mediaRunExpiredHint"
                visible: !tile.sticker && tile.tileImage !== null && tile.tileImage.status === Image.Error
                anchors.centerIn: tile
                spacing: 6
                ZIcon {
                    Layout.alignment: Qt.AlignHCenter
                    name: tile.media.messageType === "video" ? "video" : "image"
                    size: 24
                    color: ThemeManager.secondaryTextColor
                }
                ZText {
                    Layout.alignment: Qt.AlignHCenter
                    text: tile.media.messageType === "video" ? I18n.t("Không mở được video", "Couldn't open this video")
                                                             : I18n.t("Không mở được ảnh", "Couldn't open this photo")
                    font.pixelSize: Theme.fontSmall
                    color: ThemeManager.secondaryTextColor
                }
                ZText {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !ZaloClient.isMediaTooLarge(tile.media.mediaUrl)
                    text: I18n.t("Nhấn để thử lại", "Click to retry")
                    font.pixelSize: Theme.fontCaption
                    color: Theme.zaloBlue
                }
            }
            Rectangle {
                id: stickerPlaceholder
                anchors.fill: tile
                visible: tile.sticker && (tile.tileSticker === null || tile.tileSticker.status !== Image.Ready)
                radius: 12
                color: Theme.mediaPlaceholder
                ZIcon { anchors.centerIn: stickerPlaceholder; name: "sticker"; size: 28; color: ThemeManager.secondaryTextColor }
            }
            Rectangle {
                anchors.fill: tile
                radius: 8
                color: Theme.mediaHover
                visible: tileMouse.containsMouse && !tile.sticker
            }
            MouseArea {
                id: tileMouse
                anchors.fill: tile
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: function(mouse: MouseEvent): void {
                    if (mouse.button === Qt.RightButton) {
                        runItem.menuRequested(tile, tile.media.menuInfo, mouse.x, mouse.y);
                    } else if (tile.sticker) {
                        if (tile.tileSticker !== null && tile.tileSticker.status === Image.Ready)
                            ImageViewerState.show(tile.media.viewerItems, 0);
                    } else if (tile.tileImage !== null && tile.tileImage.status === Image.Error
                               && !ZaloClient.isMediaTooLarge(tile.media.mediaUrl)) {
                        tile.tileImage.retry();
                    } else {
                        runItem.viewerRequested(tile.media.msgId);
                    }
                }
            }
        }
    }
}
