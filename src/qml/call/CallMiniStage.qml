pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Zalos

Item {
    id: miniStage
    property bool groupVideoShown: false
    property bool miniHasVideo: false
    property string phase: ""
    property string durationText: ""
    property string phaseText: ""
    property bool screenShareOn: false
    property bool screenSharePending: false
    signal expandRequested()

    CallVideoSlot {
        id: miniVideo
        objectName: "callMiniFeatured"
        anchors.left: miniStage.left
        anchors.right: miniStage.right
        anchors.top: miniStage.top
        anchors.bottom: miniBar.top
        visible: miniStage.groupVideoShown && miniStage.miniHasVideo
        shown: miniVideo.visible
        feedSource: ZaloClient.calls.groupTiles.featuredSid
        mirrored: miniVideo.feedSource === CallVideoFeed.Local && !ZaloClient.calls.capture.screenShareOn
    }

    RowLayout {
        anchors.left: miniStage.left
        anchors.right: miniStage.right
        anchors.top: miniStage.top
        anchors.bottom: miniBar.top
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 10
        visible: !miniStage.miniHasVideo
        ZAvatar {
            size: 36
            isGroup: !!(ZaloClient.calls.isGroup)
            avatarUrl: ZaloClient.calls.peerAvatar
            name: ZaloClient.calls.peerName
            memberAvatars: ZaloClient.calls.peerMemberAvatars
            memberCount: ZaloClient.calls.peerMemberCount
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            ZText {
                Layout.fillWidth: true
                text: ZaloClient.calls.peerName
                elide: Text.ElideRight
                color: "#FFFFFF"
                font.weight: Font.DemiBold
            }
            ZText {
                Layout.fillWidth: true
                text: miniStage.phase === "connected" ? miniStage.durationText : miniStage.phaseText
                elide: Text.ElideRight
                color: miniStage.phase === "connected" ? "#42D58C" : "#CFD3D8"
                font.pixelSize: Theme.fontCaption
                font.weight: Font.Medium
            }
        }
    }

    component MiniButton: ZIconButton {
        id: mb
        property bool on: false
        width: Theme.dp(32)
        height: Theme.dp(32)
        opacity: mb.enabled ? 1.0 : 0.4
        color: "#24FFFFFF"
        hoverColor: "#42FFFFFF"
        iconSize: 16
        iconColor: mb.on ? "#E5383B" : "#FFFFFF"
        overlayStyle: true
        tooltipDelay: 400
    }

    Rectangle {
        id: miniBar
        z: 5
        anchors.left: miniStage.left
        anchors.right: miniStage.right
        anchors.bottom: miniStage.bottom
        height: Theme.dp(44)
        color: "transparent"

        Row {
            anchors.centerIn: parent
            spacing: Theme.dp(10)
            baselineOffset: 0

            MiniButton {
                visible: miniStage.phase === "connected" || miniStage.phase === "connecting" || miniStage.phase === "outgoing"
                iconName: ZaloClient.calls.muted ? "mic_off" : "mic"
                on: !!(ZaloClient.calls.muted)
                tooltip: ZaloClient.calls.muted ? I18n.t("Bật micro", "Unmute") : I18n.t("Tắt micro", "Mute")
                onClicked: ZaloClient.calls.setMuted(!ZaloClient.calls.muted)
            }
            MiniButton {
                visible: (miniStage.phase === "connected" || miniStage.phase === "connecting" || miniStage.phase === "outgoing")
                iconName: "record"
                on: !!(ZaloClient.calls.recording)
                tooltip: ZaloClient.calls.recording ? I18n.t("Dừng ghi âm", "Stop recording") : I18n.t("Ghi âm cuộc gọi", "Record call")
                onClicked: ZaloClient.calls.setRecording(!ZaloClient.calls.recording)
            }
            MiniButton {
                visible: !!(ZaloClient.calls.isVideo) && (miniStage.phase === "connected" || miniStage.phase === "connecting" || miniStage.phase === "outgoing")
                enabled: !!(ZaloClient.calls.capture.cameraAvailable || ZaloClient.calls.capture.cameraOn)
                iconName: ZaloClient.calls.capture.cameraOn ? "camera" : "camera_off"
                on: !(ZaloClient.calls.capture.cameraOn)
                tooltip: ZaloClient.calls.capture.cameraOn ? I18n.t("Tắt camera", "Turn off camera") : I18n.t("Bật camera", "Turn on camera")
                onClicked: ZaloClient.calls.capture.setCamera(!ZaloClient.calls.capture.cameraOn)
            }
            MiniButton {
                visible: !!(ZaloClient.calls.isVideo && ZaloClient.calls.videoSupported) && miniStage.phase === "connected"
                enabled: !!(ZaloClient.calls.capture.screenShareAvailable || ZaloClient.calls.capture.screenShareOn || ZaloClient.calls.capture.screenSharePending)
                iconName: (miniStage.screenShareOn || miniStage.screenSharePending) ? "stop_screen_share" : "screen_share"
                on: miniStage.screenShareOn || miniStage.screenSharePending
                tooltip: (miniStage.screenShareOn || miniStage.screenSharePending) ? I18n.t("Dừng chia sẻ màn hình", "Stop sharing screen") : I18n.t("Chia sẻ màn hình", "Share screen")
                onClicked: ZaloClient.calls.capture.requestScreenShare()
            }
            MiniButton {
                objectName: "callExpandBtn"
                iconName: "open_in_full"
                tooltip: I18n.t("Phóng to", "Expand")
                onClicked: miniStage.expandRequested()
            }
            MiniButton {
                iconName: miniStage.phase === "ended" ? "close" : "call_end"
                color: "#E5383B"
                hoverColor: "#F25558"
                tooltip: miniStage.phase === "ended" ? I18n.t("Đóng", "Close") : I18n.t("Kết thúc", "End call")
                onClicked: ZaloClient.calls.hangup()
            }
        }
    }
}
