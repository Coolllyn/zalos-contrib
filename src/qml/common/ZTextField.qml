pragma ComponentBehavior: Bound
import QtQuick
import Zalos

Rectangle {
    id: control
    property bool placeholderOnFocus: true
    property string placeholderText: ""
    property color placeholderTextColor: ThemeManager.placeholderColor
    property real leftPadding: Theme.dp(10)
    property real rightPadding: Theme.dp(10)
    property real topPadding: 0
    property real bottomPadding: 0
    property real padding: 0
    property Item background: null
    property alias text: input.text
    property alias length: input.length
    property alias preeditText: input.preeditText
    property alias readOnly: input.readOnly
    property alias echoMode: input.echoMode
    property alias maximumLength: input.maximumLength
    property alias validator: input.validator
    property alias inputMethodHints: input.inputMethodHints
    property alias cursorPosition: input.cursorPosition
    property alias selectionStart: input.selectionStart
    property alias selectionEnd: input.selectionEnd
    property alias selectedText: input.selectedText
    property alias color: input.color
    property alias font: input.font
    property alias horizontalAlignment: input.horizontalAlignment
    property alias verticalAlignment: input.verticalAlignment
    property alias selectionColor: input.selectionColor
    property alias selectedTextColor: input.selectedTextColor
    property alias inputActiveFocus: input.activeFocus
    readonly property TextInput innerInput: input
    signal accepted()
    signal textEdited()
    signal editingFinished()

    function selectAll(): void { input.selectAll(); }
    function clear(): void { input.clear(); }
    function copy(): void { input.copy(); }
    function paste(): void { input.paste(); }
    function cut(): void { input.cut(); }
    function forceActiveFocus(): void { input.forceActiveFocus(); }

    implicitHeight: Theme.dp(36)
    implicitWidth: Theme.dp(180)
    radius: Theme.radiusSmall
    color: control.background !== null ? "transparent" : ThemeManager.inputFillColor
    border.width: control.background !== null ? 0 : 1
    border.color: input.activeFocus ? Theme.zaloBlue : ThemeManager.controlBorderColor

    onActiveFocusChanged: {
        if (control.activeFocus) input.forceActiveFocus();
    }

    TextInput {
        id: input
        anchors.fill: control
        anchors.leftMargin: control.leftPadding
        anchors.rightMargin: control.rightPadding
        anchors.topMargin: control.topPadding
        anchors.bottomMargin: control.bottomPadding
        verticalAlignment: TextInput.AlignVCenter
        color: ThemeManager.textColor
        selectionColor: ThemeManager.accentColor
        selectedTextColor: ThemeManager.selectionTextColor
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontBody
        clip: true
        onAccepted: control.accepted()
        onTextEdited: control.textEdited()
        onEditingFinished: control.editingFinished()
        ZEditMenuTap { field: input }
    }

    Text {
        anchors.verticalCenter: control.verticalCenter
        x: control.leftPadding
        width: Math.max(0, control.width - control.leftPadding - control.rightPadding)
        visible: input.length === 0 && input.preeditText === "" && control.placeholderText !== ""
                 && (control.placeholderOnFocus || !input.activeFocus)
        text: control.placeholderText
        color: control.placeholderTextColor
        font: input.font
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }
}
