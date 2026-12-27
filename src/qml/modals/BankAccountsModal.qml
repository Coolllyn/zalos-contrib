pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import Zalos

Item {
    id: root
    visible: ZaloClient.ui.showBankAccountsModal
    anchors.fill: parent
    z: 215

    property string viewMode: "list"
    property int editingId: 0
    property int selectedBin: 0
    property string selectedBankName: ""
    property string numberText: ""
    property string holderText: ""
    property string hintLine: ""
    property string pendingPrefill: ""
    property string pasteText: ""
    property string bankSearchText: ""
    property int pendingDeleteId: 0
    property bool pendingDeleteDefault: false
    property ZConfirmDialog deleteDialogItem: null
    property int qrBin: 0
    property string qrBankName: ""
    property string qrAccount: ""
    property string qrHolder: ""
    readonly property bool inConversation: ZaloClient.currentConversationId !== ""
    readonly property int listVisibleRows: Math.max(5, Math.min(7, ZaloClient.bankAccounts.list.count))
    readonly property real listPreferredHeight: root.listVisibleRows * Theme.dp(74) + (root.listVisibleRows - 1) * Theme.dp(10) + Theme.dp(128)
    BankQrView {
        id: bankQr
        bin: root.numberText.length >= 6 ? root.selectedBin : 0
        account: root.numberText
        holder: root.holderText
    }
    BankQrView {
        id: accountQrView
        bin: root.qrBin
        account: root.qrAccount
        holder: root.qrHolder
    }
    BankHintsView {
        id: bankHints
        directory: ZaloClient.bankDirectory
    }
    BankSearchView {
        id: bankRows
        directory: ZaloClient.bankDirectory
        query: root.bankSearchText
        limit: 6
    }
    readonly property bool isDuplicate: ZaloClient.bankAccounts.list.count > 0 && root.selectedBin > 0
                                        && root.numberText.length >= 6
                                        && ZaloClient.bankAccounts.contains(root.selectedBin, root.numberText, root.editingId)
    readonly property bool canSave: root.selectedBin > 0 && root.numberText.length >= 6 && root.numberText.length <= 19
                                    && root.holderText.length > 0 && !root.isDuplicate

    function resetForm(): void {
        root.editingId = 0;
        root.selectedBin = 0;
        root.selectedBankName = "";
        root.numberText = "";
        root.holderText = "";
        root.hintLine = "";
        root.pendingPrefill = "";
        root.pasteText = "";
        root.bankSearchText = "";
        if (bankFormLoader.item) {
            (bankFormLoader.item as BankAccountForm).pasteInputText = "";
            (bankFormLoader.item as BankAccountForm).bankSearchText = "";
        }
    }

    function showList(): void {
        root.resetForm();
        root.viewMode = "list";
    }

    function showCreateForm(): void {
        root.resetForm();
        root.viewMode = "form";
    }

    function initOnOpen(): void {
        ZaloClient.bankAccounts.refresh();
        root.resetForm();
        const prefill = ZaloClient.ui.bankPrefillText;
        if (prefill !== "") {
            root.viewMode = "form";
            root.pendingPrefill = prefill;
            root.pasteText = TextUtils.flattenLines(prefill);
            root.applyHints(prefill);
        } else {
            root.viewMode = "list";
        }
    }

    function closeModal(): void {
        root.closeAccountQr();
        root.resetForm();
        ZaloClient.ui.closeBankAccounts();
    }

    function openAccountQr(account: BankAccountView): void {
        root.qrBin = account.bin;
        root.qrBankName = account.bankName;
        root.qrAccount = account.numAccBank;
        root.qrHolder = account.nameAccBank;
    }

    function closeAccountQr(): void {
        root.qrBin = 0;
        root.qrBankName = "";
        root.qrAccount = "";
        root.qrHolder = "";
    }

    function applyHints(text: string): void {
        bankHints.text = text;
        if (bankHints.count === 0) {
            root.hintLine = !TextUtils.isBlank(text) ? I18n.t("Chưa nhận diện được tài khoản trong đoạn này.",
                                                             "No bank account found in this text.") : "";
            return;
        }
        const hint = bankHints.first;
        if (hint.bin > 0) {
            root.selectedBin = hint.bin;
            root.selectedBankName = hint.bankName;
        }
        root.numberText = hint.accountNumber;
        if (hint.holderName !== "") root.holderText = hint.holderName;
        root.hintLine = I18n.t("Đã nhận diện: ", "Detected: ") + (hint.bankName !== "" ? hint.bankName : I18n.t("chưa rõ ngân hàng", "bank not recognised"))
                        + " · " + hint.accountNumber;
    }

    function startEdit(account: BankAccountView): void {
        root.resetForm();
        root.editingId = account.accountId;
        root.selectedBin = account.bin;
        root.selectedBankName = account.bankName;
        root.numberText = account.numAccBank;
        root.holderText = account.nameAccBank;
        root.hintLine = "";
        root.viewMode = "form";
    }

    function submit(): void {
        if (!root.canSave) return;
        if (root.editingId > 0) {
            ZaloClient.bankAccounts.update(root.editingId, root.selectedBin, root.numberText, root.holderText);
        } else {
            ZaloClient.bankAccounts.create(root.selectedBin, root.numberText, root.holderText);
        }
        root.showList();
    }

    Component.onCompleted: {
        if (root.visible) root.initOnOpen();
    }

    onVisibleChanged: {
        if (visible) root.initOnOpen();
    }

    Connections {
        target: ZaloClient.bankDirectory
        function onChanged(): void {
            if (!root.visible || root.selectedBin > 0) return;
            const src = root.pendingPrefill !== "" ? root.pendingPrefill : root.pasteText;
            if (src !== "") root.applyHints(src);
        }
    }

    ZModalScrim {
        onDismissed: root.closeModal()
    }

    ZModalCard {
        id: card
        width: Math.min(root.width - Theme.dp(32), Theme.dp(480))
        height: Math.min(root.height - Theme.dp(40), root.viewMode === "list" ? root.listPreferredHeight : Theme.dp(680))
        title: root.viewMode === "form"
               ? (root.editingId > 0 ? I18n.t("Chỉnh sửa tài khoản", "Edit bank account")
                                     : I18n.t("Thêm tài khoản ngân hàng", "Add bank account"))
               : I18n.t("Tài khoản ngân hàng", "Bank accounts")
        leadingVisible: root.viewMode === "form"
        onCloseRequested: root.closeModal()
        headerLeading: ZIconButton {
            objectName: "bankBackButton"
            visible: root.viewMode === "form"
            width: Theme.dp(28)
            height: Theme.dp(28)
            iconName: "arrow_left"
            iconSize: 16
            iconColor: ThemeManager.secondaryTextColor
            tooltip: I18n.t("Quay lại danh sách tài khoản", "Back to saved accounts")
            onClicked: root.showList()
        }

        ZScrollView {
            id: bodyScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: availableWidth

            ColumnLayout {
                width: bodyScroll.availableWidth
                spacing: 10

                Loader {
                    id: bankFormLoader
                    active: root.viewMode === "form"
                    visible: active
                    Layout.fillWidth: true
                    sourceComponent: BankAccountForm {
                        id: bankForm
                        editingId: root.editingId
                        selectedBin: root.selectedBin
                        selectedBankName: root.selectedBankName
                        numberText: root.numberText
                        holderText: root.holderText
                        hintLine: root.hintLine
                        pasteText: root.pasteText
                        isDuplicate: root.isDuplicate
                        canSave: root.canSave
                        bankQr: bankQr
                        bankRows: bankRows
                        onPasteEdited: root.pendingPrefill = ""
                        onPasteChanged: function(text: string): void {
                            root.pasteText = text;
                            root.applyHints(text);
                        }
                        onBankSearchChanged: function(text: string): void {
                            root.bankSearchText = text;
                            if (TextUtils.hasSixDigits(text) && ZaloClient.bankAccounts.hintCount(text) > 0) {
                                root.applyHints(text);
                                bankForm.bankSearchText = "";
                                root.bankSearchText = "";
                            }
                        }
                        onBankSelected: function(bin: int, name: string): void {
                            root.selectedBin = bin;
                            root.selectedBankName = name;
                            root.bankSearchText = "";
                        }
                        onBankCleared: {
                            root.selectedBin = 0;
                            root.selectedBankName = "";
                        }
                        onNumberEdited: function(text: string): void { root.numberText = text; }
                        onHolderEdited: function(text: string): void { root.holderText = text; }
                        onCancelRequested: root.showList()
                        onSaveRequested: root.submit()
                    }
                }

                ColumnLayout {
                    objectName: "bankListSection"
                    visible: root.viewMode === "list"
                    Layout.fillWidth: true
                    spacing: 10

                Item {
                    id: bankLoadingState
                    objectName: "bankLoadingState"
                    visible: ZaloClient.bankAccounts.list.count === 0 && ZaloClient.bankAccounts.loading
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.dp(320)

                    ColumnLayout {
                        anchors.centerIn: parent
                        width: Math.min(bankLoadingState.width - Theme.dp(24), Theme.dp(320))
                        spacing: Theme.dp(12)

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: Theme.dp(52)
                            Layout.preferredHeight: Theme.dp(52)
                            radius: width / 2
                            color: ThemeManager.inputFillColor
                            border.color: ThemeManager.borderColor
                            border.width: 1

                            ZBusyIndicator {
                                anchors.centerIn: parent
                                width: Theme.dp(26)
                                height: Theme.dp(26)
                                running: bankLoadingState.visible
                            }
                        }

                        ZText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: I18n.t("Đang tải danh sách tài khoản…", "Loading saved accounts…")
                            font.pixelSize: Theme.fontBodyLarge
                            font.weight: Font.DemiBold
                            wrapMode: Text.Wrap
                        }

                        ZText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: I18n.t("Đang đồng bộ các tài khoản ngân hàng đã lưu của bạn",
                                         "Syncing your saved bank accounts")
                            font.pixelSize: Theme.fontSmall
                            color: ThemeManager.secondaryTextColor
                            wrapMode: Text.Wrap
                        }
                    }
                }

                ZEmptyState {
                    objectName: "bankEmptyState"
                    Layout.fillWidth: true
                    visible: ZaloClient.bankAccounts.list.count === 0 && !ZaloClient.bankAccounts.loading
                    iconName: "bank"
                    title: I18n.t("Chưa có tài khoản nào", "No saved accounts yet")
                    subtitle: I18n.t("Thêm tài khoản để gửi nhanh cho người khác trong cuộc trò chuyện.",
                                     "Add an account to send it quickly in a conversation.")
                }

                Repeater {
                    model: ZaloClient.bankAccounts.list.count
                    delegate: Rectangle {
                        id: accountRow
                        required property int index
                        readonly property BankAccountView account: ZaloClient.bankAccounts.list.at(accountRow.index)
                        Layout.fillWidth: true
                        implicitHeight: accountContent.implicitHeight + Theme.dp(16)
                        radius: Theme.radiusSmall
                        color: ThemeManager.inputFillColor
                        border.color: ThemeManager.borderColor
                        border.width: 1

                        RowLayout {
                            id: accountContent
                            anchors.fill: parent
                            anchors.margins: Theme.dp(8)
                            spacing: 10
                            BankLogo {
                                bin: accountRow.account.bin
                                shortName: accountRow.account.bankName
                                size: Theme.dp(34)
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                ZText {
                                    Layout.fillWidth: true
                                    text: accountRow.account.bankName + (accountRow.account.isDefault ? "  ·  " + I18n.t("Mặc định", "Default") : "")
                                    elide: Text.ElideRight
                                    font.weight: Font.DemiBold
                                }
                                ZText {
                                    Layout.fillWidth: true
                                    text: accountRow.account.numAccBank
                                    elide: Text.ElideRight
                                    font.pixelSize: Theme.fontSmall
                                    color: Theme.zaloBlueTonalText
                                }
                                ZText {
                                    Layout.fillWidth: true
                                    visible: accountRow.account.nameAccBank !== ""
                                    text: accountRow.account.nameAccBank
                                    elide: Text.ElideRight
                                    font.pixelSize: Theme.fontCaption
                                    color: ThemeManager.secondaryTextColor
                                }
                            }
                            ZButton {
                                visible: root.inConversation
                                variant: "primary"
                                text: I18n.t("Gửi", "Send")
                                onClicked: {
                                    ZaloClient.sendBankCard(accountRow.account.bin, accountRow.account.numAccBank,
                                                            accountRow.account.nameAccBank);
                                    root.closeModal();
                                }
                            }
                            ZIconButton {
                                objectName: "bankRowQrButton"
                                width: Theme.dp(28)
                                height: Theme.dp(28)
                                iconName: "qr_code"
                                iconSize: 16
                                iconColor: ThemeManager.secondaryTextColor
                                tooltip: I18n.t("Hiện mã QR", "Show QR code")
                                onClicked: root.openAccountQr(accountRow.account)
                            }
                            ZIconButton {
                                width: Theme.dp(28)
                                height: Theme.dp(28)
                                iconName: "edit"
                                iconSize: 16
                                iconColor: ThemeManager.secondaryTextColor
                                tooltip: I18n.t("Sửa tài khoản", "Edit account")
                                onClicked: root.startEdit(accountRow.account)
                            }
                            ZIconButton {
                                width: Theme.dp(28)
                                height: Theme.dp(28)
                                iconName: "trash"
                                iconSize: 16
                                iconColor: ThemeManager.secondaryTextColor
                                tooltip: I18n.t("Xóa tài khoản", "Delete account")
                                onClicked: {
                                    root.pendingDeleteId = accountRow.account.accountId;
                                    root.pendingDeleteDefault = accountRow.account.isDefault;
                                    root.openDeleteDialog();
                                }
                            }
                        }
                    }
                }
                }
            }
        }

        RowLayout {
            visible: root.viewMode === "list"
            Layout.fillWidth: true
            spacing: 8

            ZButton {
                objectName: "bankAddAccountButton"
                Layout.fillWidth: true
                variant: "primary"
                iconName: "plus"
                text: I18n.t("Thêm tài khoản ngân hàng", "Add bank account")
                onClicked: root.showCreateForm()
            }
        }
    }

    function openDeleteDialog(): void {
        if (!root.deleteDialogItem) root.deleteDialogItem = deleteDialogComponent.createObject(root) as ZConfirmDialog;
        root.deleteDialogItem.open();
    }
    Component {
        id: deleteDialogComponent
        ZConfirmDialog {
            id: deleteDialog
            maxWidth: 340
            danger: true
            title: I18n.t("Xóa tài khoản ngân hàng?", "Delete this bank account?")
            okText: I18n.t("Xóa", "Delete")
            onAccepted: ZaloClient.bankAccounts.remove(root.pendingDeleteId, root.pendingDeleteDefault)
            onClosed: {
                const d = deleteDialog;
                if (root.deleteDialogItem === d) root.deleteDialogItem = null;
                d.destroy();
            }
        }
    }

    Loader {
        id: accountQrPopupLoader
        active: root.qrBin > 0 && root.qrAccount !== ""
        sourceComponent: Component {
            ZPopup {
                id: accountQrPopup
                objectName: "bankAccountQrPopup"
                parent: T.Overlay.overlay
                anchors.centerIn: parent
                modal: true
                padding: Theme.dp(20)
                closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutside
                onClosed: root.closeAccountQr()
                Component.onCompleted: accountQrPopup.open()

                background: ZSurface {
                    border.color: ThemeManager.popupBorderColor
                    radius: Theme.dp(16)
                }

                contentItem: ColumnLayout {
                    spacing: Theme.dp(12)

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.dp(10)

                        BankLogo {
                            bin: root.qrBin
                            shortName: root.qrBankName
                            size: Theme.dp(30)
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Theme.dp(1)
                            ZText {
                                Layout.fillWidth: true
                                text: root.qrHolder !== "" ? (root.qrBankName + " (" + root.qrHolder + ")") : root.qrBankName
                                elide: Text.ElideRight
                                font.pixelSize: Theme.fontBodyLarge
                                font.weight: Font.DemiBold
                            }
                            RowLayout {
                                spacing: Theme.dp(4)
                                ZText {
                                    text: root.qrAccount
                                    font.pixelSize: Theme.fontSubtitle
                                    font.weight: Font.Bold
                                    color: Theme.zaloBlueTonalText
                                }
                                ZIconButton {
                                    width: Theme.dp(24)
                                    height: Theme.dp(24)
                                    iconName: "copy"
                                    iconSize: 14
                                    iconColor: Theme.zaloBlueTonalText
                                    tooltip: I18n.t("Sao chép số tài khoản", "Copy account number")
                                    onClicked: {
                                        ZaloClient.copyText(root.qrAccount);
                                        ZaloClient.showNotice(I18n.t("Đã sao chép số tài khoản", "Account number copied"));
                                    }
                                }
                            }
                        }
                        ZIconButton {
                            width: Theme.dp(28)
                            height: Theme.dp(28)
                            iconName: "close"
                            iconSize: 16
                            iconColor: ThemeManager.secondaryTextColor
                            tooltip: I18n.t("Đóng", "Close")
                            onClicked: accountQrPopup.close()
                        }
                    }

                    ZQrCode {
                        objectName: "bankAccountQrCode"
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: Theme.dp(280)
                        qr: accountQrView
                    }

                    ZText {
                        Layout.alignment: Qt.AlignHCenter
                        text: I18n.t("Quét mã để chuyển khoản.", "Scan to transfer.")
                        font.pixelSize: Theme.fontSmall
                        color: ThemeManager.secondaryTextColor
                    }
                }
            }
        }
    }
}
