pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Zalos

Item {
    id: miniStage
    property bool groupVideoShown: false
    property bool miniHasVideo: false
    property int featuredSid: 0
    property bool featuredHasVideo: false
    property string phase: ""
    property string durationText: ""
    property string phaseText: ""
    property bool screenShareOn: false
    property bool screenSharePending: false
    signal expandRequested()

    Item {
        id: miniFeatured
        objectName: "callMiniFeatured"
        anchors.left: miniStage.left
        anchors.right: miniStage.right
        anchors.top: miniStage.top
        anchors.bottom: miniBar.top
        visible: miniStage.groupVideoShown && miniStage.featuredHasVideo && miniStage.featuredSid !== 0
        readonly property int sid: miniStage.featuredSid
        readonly property ZVideoView featuredView: miniFeaturedVideo.item as ZVideoView
        property int boundSid: 0

        function unbindSink(): void {
            if (boundSid === -1) ZaloClient.calls.capture.setLocalVideoSink(null);
            else if (boundSid !== 0) ZaloClient.calls.setMemberVideoSink(boundSid, null);
            boundSid = 0;
        }

        function bindSink(): void {
            if (boundSid !== sid) unbindSink();
            if (sid === 0 || !featuredView) return;
            boundSid = sid;
            if (sid === -1) ZaloClient.calls.capture.setLocalVideoSink(featuredView.videoSink);
            else ZaloClient.calls.setMemberVideoSink(sid, featuredView.videoSink);
        }

        function reportTileWidth(): void {
            if (!miniFeatured.visible || miniFeatured.sid <= 0) return;
            ZaloClient.calls.reportTileWidth(miniFeatured.sid, Math.round(miniFeatured.width * Screen.devicePixelRatio));
        }

        onSidChanged: {
            miniFeatured.bindSink();
            miniTileWidthTimer.restart();
        }
        onVisibleChanged: {
            if (miniFeatured.visible) bindMiniSinkTimer.restart();
            miniTileWidthTimer.restart();
        }
        onWidthChanged: miniTileWidthTimer.restart()

        Timer {
            id: miniTileWidthTimer
            interval: 300
            onTriggered: miniFeatured.reportTileWidth()
        }

        Timer {
            id: bindMiniSinkTimer
            interval: 0
            onTriggered: miniFeatured.bindSink()
        }
        Loader {
            id: miniFeaturedVideo
            anchors.fill: parent
            active: miniFeatured.visible
            source: active ? "../common/ZVideoView.qml" : ""
            transform: Scale { origin.x: miniFeaturedVideo.width / 2; xScale: (miniFeatured.sid === -1 && !ZaloClient.calls.capture.screenShareOn) ? -1 : 1 }
            onLoaded: bindMiniSinkTimer.restart()
            onActiveChanged: if (!active) miniFeatured.unbindSink()
        }
        Connections {
            target: miniFeaturedVideo.item
            function onVideoSinkChanged(): void { miniFeatured.bindSink(); }
        }
        Connections {
            target: ZaloClient.calls
            function onStateChanged(): void { bindMiniSinkTimer.restart(); }
            function onGroupVideoChanged(): void { bindMiniSinkTimer.restart(); }
        }
        Component.onCompleted: bindMiniSinkTimer.restart()
        Component.onDestruction: miniFeatured.unbindSink()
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
        pressedScale: 1.0
        activeFocusOnTab: false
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
