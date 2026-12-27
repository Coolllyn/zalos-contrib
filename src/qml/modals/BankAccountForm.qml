pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Zalos

ColumnLayout {
    id: form
    objectName: "bankFormSection"

    required property int editingId
    required property int selectedBin
    required property string selectedBankName
    required property string numberText
    required property string holderText
    required property string hintLine
    required property string pasteText
    required property bool isDuplicate
    required property bool canSave
    required property BankQrView bankQr
    required property BankSearchView bankRows

    signal pasteEdited()
    signal pasteChanged(string text)
    signal bankSearchChanged(string text)
    signal bankSelected(int bin, string name)
    signal bankCleared()
    signal numberEdited(string text)
    signal holderEdited(string text)
    signal cancelRequested()
    signal saveRequested()

    property alias pasteInputText: pasteInput.text
    property alias bankSearchText: bankSearch.text

    Layout.fillWidth: true
    spacing: 10

    ZText {
        Layout.fillWidth: true
        text: I18n.t("Dán tin nhắn chuyển khoản để tự điền", "Paste a transfer message to fill in automatically")
        font.pixelSize: Theme.fontCaption
        font.weight: Font.DemiBold
        color: ThemeManager.secondaryTextColor
    }

    ZTextField {
        id: pasteInput
        objectName: "bankPasteInput"
        Layout.fillWidth: true
        text: form.pasteText
        placeholderText: I18n.t("Ví dụ: Vietcombank 0123456789 NGUYEN VAN A",
                                "e.g. Vietcombank 0123456789 NGUYEN VAN A")
        onTextEdited: form.pasteEdited()
        onTextChanged: form.pasteChanged(text)
    }

    ZText {
        visible: form.hintLine.length > 0
        Layout.fillWidth: true
        text: form.hintLine
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontCaption
        color: Theme.zaloBlueTonalText
    }

    Rectangle {
        objectName: "bankPreviewCard"
        visible: form.selectedBin > 0 || form.numberText.length > 0
        Layout.fillWidth: true
        implicitHeight: previewRow.implicitHeight + Theme.dp(20)
        radius: Theme.dp(10)
        color: ThemeManager.inputFillColor
        border.color: ThemeManager.borderColor
        border.width: 1

        RowLayout {
            id: previewRow
            anchors.fill: parent
            anchors.margins: Theme.dp(10)
            spacing: 10
            ZQrCode {
                objectName: "bankPreviewQr"
                visible: form.bankQr.size > 0
                zoomable: true
                zoomCaption: I18n.t("Quét mã để chuyển khoản.", "Scan to transfer.")
                implicitWidth: Theme.dp(84)
                qr: form.bankQr
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                ZText {
                    Layout.fillWidth: true
                    text: form.selectedBin > 0 ? form.selectedBankName
                                               : I18n.t("Chưa chọn ngân hàng", "No bank selected")
                    elide: Text.ElideRight
                    font.weight: Font.DemiBold
                }
                ZText {
                    Layout.fillWidth: true
                    visible: form.numberText.length > 0
                    text: form.numberText
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSubtitle
                    font.weight: Font.Bold
                    color: Theme.zaloBlueTonalText
                }
                ZText {
                    Layout.fillWidth: true
                    text: form.holderText.length > 0 ? form.holderText
                                                     : I18n.t("Chưa có tên chủ tài khoản", "Account holder not set")
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSmall
                    color: ThemeManager.secondaryTextColor
                }
            }
            ZIconButton {
                visible: form.selectedBin > 0
                width: Theme.dp(26)
                height: Theme.dp(26)
                iconName: "close"
                iconSize: 14
                iconColor: ThemeManager.secondaryTextColor
                tooltip: I18n.t("Bỏ chọn ngân hàng", "Clear bank")
                onClicked: form.bankCleared()
            }
        }
    }

    ZText {
        visible: form.selectedBin === 0
        Layout.fillWidth: true
        text: I18n.t("Ngân hàng", "Bank")
        font.pixelSize: Theme.fontCaption
        font.weight: Font.DemiBold
        color: ThemeManager.secondaryTextColor
    }
    ZTextField {
        id: bankSearch
        objectName: "bankSearchInput"
        Layout.fillWidth: true
        visible: form.selectedBin === 0
        placeholderText: I18n.t("Tìm ngân hàng hoặc gõ: ACB 9489627", "Search bank or type e.g. ACB 9489627")
        onTextChanged: form.bankSearchChanged(text)
    }

    Repeater {
        model: form.selectedBin === 0 && !TextUtils.isBlank(bankSearch.text) ? form.bankRows.count : 0
        delegate: Rectangle {
            id: bankRow
            required property int index
            readonly property BankRowView row: form.bankRows.at(bankRow.index)
            Layout.fillWidth: true
            implicitHeight: Theme.dp(40)
            radius: Theme.radiusSmall
            color: bankMouse.containsMouse ? ThemeManager.hoverColor : ThemeManager.hoverClearColor
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.dp(8)
                anchors.rightMargin: Theme.dp(8)
                spacing: 10
                BankLogo {
                    bin: bankRow.row.bin
                    shortName: bankRow.row.shortName
                    size: Theme.dp(28)
                }
                ZText {
                    Layout.fillWidth: true
                    text: bankRow.row.shortName
                    elide: Text.ElideRight
                }
            }
            MouseArea {
                id: bankMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    form.bankSelected(bankRow.row.bin, bankRow.row.shortName);
                    bankSearch.text = "";
                }
            }
        }
    }

    ZText {
        Layout.fillWidth: true
        text: I18n.t("Số tài khoản", "Account number")
        font.pixelSize: Theme.fontCaption
        font.weight: Font.DemiBold
        color: ThemeManager.secondaryTextColor
    }
    ZTextField {
        id: numberInput
        objectName: "bankNumberInput"
        Layout.fillWidth: true
        placeholderText: I18n.t("Số tài khoản", "Account number")
        inputMethodHints: Qt.ImhDigitsOnly
        text: form.numberText
        onTextEdited: form.numberEdited(text)
    }
    ZText {
        objectName: "bankDuplicateWarning"
        visible: form.isDuplicate
        Layout.fillWidth: true
        text: I18n.t("Tài khoản ngân hàng này đã tồn tại.", "This bank account already exists.")
        wrapMode: Text.Wrap
        font.pixelSize: Theme.fontCaption
        color: Theme.badgeRed
    }

    ZText {
        Layout.fillWidth: true
        text: I18n.t("Tên chủ tài khoản", "Account holder")
        font.pixelSize: Theme.fontCaption
        font.weight: Font.DemiBold
        color: ThemeManager.secondaryTextColor
    }
    ZTextField {
        id: holderInput
        objectName: "bankHolderInput"
        Layout.fillWidth: true
        placeholderText: I18n.t("Tên chủ tài khoản (không dấu, viết hoa)", "Account holder (no accents, capitals)")
        text: form.holderText
        onTextEdited: form.holderEdited(text)
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Item { Layout.fillWidth: true }
        ZButton {
            objectName: "bankCancelEditButton"
            variant: "secondary"
            text: I18n.t("Quay lại", "Back")
            onClicked: form.cancelRequested()
        }
        ZButton {
            objectName: "bankSaveButton"
            enabled: form.canSave
            text: form.editingId > 0 ? I18n.t("Cập nhật", "Update") : I18n.t("Lưu tài khoản", "Save account")
            onClicked: form.saveRequested()
        }
    }
}
