pragma ComponentBehavior: Bound
import QtQuick
import QtMultimedia
import Zalos

Item {
    id: root
    property bool crop: false
    readonly property bool useSoftware: ZaloClient.render.softwareRenderer || GraphicsInfo.api === GraphicsInfo.Software
    readonly property QtObject output: viewLoader.item
    readonly property VideoOutput hardwareOutput: viewLoader.item as VideoOutput
    readonly property ZSoftwareVideoItem softwareOutput: viewLoader.item as ZSoftwareVideoItem
    readonly property QtObject videoSink: root.hardwareOutput ? root.hardwareOutput.videoSink : root.softwareOutput ? root.softwareOutput.videoSink : null

    Loader {
        id: viewLoader
        anchors.fill: parent
        sourceComponent: root.useSoftware ? softwareComp : hardwareComp
    }

    Component {
        id: hardwareComp
        VideoOutput {
            fillMode: root.crop ? VideoOutput.PreserveAspectCrop : VideoOutput.PreserveAspectFit
        }
    }

    Component {
        id: softwareComp
        ZSoftwareVideoItem {
            fillMode: root.crop ? VideoOutput.PreserveAspectCrop : VideoOutput.PreserveAspectFit
        }
    }
}
