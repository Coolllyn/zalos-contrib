pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import QtQuick.Layouts
import Zalos

Item {
    id: popups

    required property string groupDesc
    required property string myRole
    signal changePhotoRequested()
    signal saveReminderRequested(string id, string title, string dateText, string timeText, string emoji, int repeatIndex)

    readonly property list<var> reminderRepeatLabels: [I18n.t("Không lặp", "No repeat"), I18n.t("Hàng ngày", "Daily"),
        I18n.t("Hàng tuần", "Weekly"), I18n.t("Hàng tháng", "Monthly")]
    readonly property ReminderDetailView reminderDetail: ZaloClient.reminderDetail

    property string confirmAction: ""
    property string confirmTarget: ""
    property string confirmName: ""
    property string menuMemberId: ""
    property string menuMemberName: ""
    property string menuMemberRole: "member"
    property string reminderEditId: ""
    property string reminderEditTitle: ""
    property string reminderEditEmoji: ""
    property real reminderEditMs: 0
    property int reminderEditRepeat: 0
    property string reminderRemoveId: ""

    property ConversationInfoEditDialog infoEditItem: null
    property ZConfirmDialog confirmItem: null
    property ZConfirmDialog blockUserItem: null
    property ZPopupMenu reportMenuItem: null
    property ZConfirmDialog reportOtherItem: null
    property ZConfirmDialog deleteHistoryItem: null
    property ZPopupMenu memberMenuItem: null
    property ZConfirmDialog reminderEditorItem: null
    property ZConfirmDialog reminderRemoveItem: null
    property ZDialog reminderDetailItem: null

    readonly property string openMemberMenuFor: popups.memberMenuItem !== null && popups.memberMenuItem.opened ? popups.menuMemberId : ""

    MemberRoster { id: leaveOwnerRoster }

    Component.onCompleted: popups.syncReminderDetail()

    Connections {
        target: popups.reminderDetail
        function onChanged(): void { popups.syncReminderDetail(); }
    }

    function infoEditPopup(): ConversationInfoEditDialog {
        if (!popups.infoEditItem) popups.infoEditItem = infoEditComponent.createObject(popups) as ConversationInfoEditDialog;
        return popups.infoEditItem;
    }
    function confirmPopup(): ZConfirmDialog {
        if (!popups.confirmItem) popups.confirmItem = confirmComponent.createObject(popups) as ZConfirmDialog;
        return popups.confirmItem;
    }
    function blockUserPopup(): ZConfirmDialog {
        if (!popups.blockUserItem) popups.blockUserItem = blockUserComponent.createObject(popups) as ZConfirmDialog;
        return popups.blockUserItem;
    }
    function reportMenuPopup(): ZPopupMenu {
        if (!popups.reportMenuItem) popups.reportMenuItem = reportMenuComponent.createObject(popups, { parent: popups }) as ZPopupMenu;
        return popups.reportMenuItem;
    }
    function reportOtherPopup(): ZConfirmDialog {
        if (!popups.reportOtherItem) popups.reportOtherItem = reportOtherComponent.createObject(popups) as ZConfirmDialog;
        return popups.reportOtherItem;
    }
    function deleteHistoryPopup(): ZConfirmDialog {
        if (!popups.deleteHistoryItem) popups.deleteHistoryItem = deleteHistoryComponent.createObject(popups) as ZConfirmDialog;
        return popups.deleteHistoryItem;
    }
    function memberMenuPopup(): ZPopupMenu {
        if (!popups.memberMenuItem) popups.memberMenuItem = memberMenuComponent.createObject(popups) as ZPopupMenu;
        return popups.memberMenuItem;
    }
    function reminderEditorPopup(): ZConfirmDialog {
        if (!popups.reminderEditorItem) popups.reminderEditorItem = reminderEditorComponent.createObject(popups) as ZConfirmDialog;
        return popups.reminderEditorItem;
    }
    function reminderRemovePopup(): ZConfirmDialog {
        if (!popups.reminderRemoveItem) popups.reminderRemoveItem = reminderRemoveComponent.createObject(popups) as ZConfirmDialog;
        return popups.reminderRemoveItem;
    }
    function reminderDetailPopup(): ZDialog {
        if (!popups.reminderDetailItem) popups.reminderDetailItem = reminderDetailComponent.createObject(popups) as ZDialog;
        return popups.reminderDetailItem;
    }

    function openInfoEditor(): void {
        popups.infoEditPopup().openEditor();
    }
    function openInfoEditorWithAvatar(avatarUrl: url): void {
        const path = TextUtils.urlText(avatarUrl);
        const dialog = popups.infoEditPopup();
        dialog.pendingAvatarUrl = avatarUrl;
        dialog.pendingAvatarPath = path;
        dialog.open();
    }
    function openInfoEditorDialog(): void {
        popups.infoEditPopup().open();
    }
    function askConfirm(action: string, target: string, name: string): void {
        popups.confirmAction = action;
        popups.confirmTarget = target;
        popups.confirmName = name;
        if (action === "leave") {
            leaveOwnerRoster.setAll(ZaloClient.groupMembers(ZaloClient.currentConversationId));
        }
        popups.confirmPopup().open();
    }
    function openBlockUser(): void {
        popups.blockUserPopup().open();
    }
    function openDeleteHistory(): void {
        popups.deleteHistoryPopup().open();
    }
    function openReportMenu(anchor: Item): void {
        const menu = popups.reportMenuPopup();
        PopupPlacement.placeMenuAtItem(menu, anchor, popups, anchor.width / 2, anchor.height);
        menu.open();
    }
    function openMemberMenu(anchor: Item, id: string, name: string, role: string): void {
        const px = PopupPlacement.mapX(anchor, T.Overlay.overlay, anchor.width, anchor.height);
        const py = PopupPlacement.mapY(anchor, T.Overlay.overlay, anchor.width, anchor.height);
        popups.menuMemberId = id;
        popups.menuMemberName = name;
        popups.menuMemberRole = role;
        const menu = popups.memberMenuPopup();
        menu.x = px - menu.width;
        menu.y = py + Theme.dp(4);
        menu.open();
    }
    function openReminderEditor(id: string, title: string, emoji: string, whenMs: real, repeat: int): void {
        popups.reminderEditId = id;
        popups.reminderEditTitle = title;
        popups.reminderEditEmoji = emoji;
        popups.reminderEditMs = whenMs;
        popups.reminderEditRepeat = repeat;
        popups.reminderEditorPopup().open();
    }
    function confirmRemoveReminder(id: string): void {
        popups.reminderRemoveId = id;
        popups.reminderRemovePopup().open();
    }
    function syncReminderDetail(): void {
        if (popups.reminderDetail.active) {
            const popup = popups.reminderDetailPopup();
            if (!popup.opened) popup.open();
        } else if (popups.reminderDetailItem && popups.reminderDetailItem.opened) {
            popups.reminderDetailItem.close();
        }
    }

    Component {
        id: infoEditComponent
        ConversationInfoEditDialog {
            id: infoEditDialog
            groupDesc: popups.groupDesc
            onChangePhotoRequested: popups.changePhotoRequested()
            onClosed: {
                const dlg = infoEditDialog;
                if (popups.infoEditItem === dlg) popups.infoEditItem = null;
                dlg.destroy();
            }
        }
    }

    Component {
        id: confirmComponent
        ConversationLeaveConfirmDialog {
            id: confirmDialog
            confirmAction: popups.confirmAction
            confirmTarget: popups.confirmTarget
            confirmName: popups.confirmName
            myRole: popups.myRole
            leaveOwnerRoster: leaveOwnerRoster
            onClosed: {
                const dlg = confirmDialog;
                if (popups.confirmItem === dlg) popups.confirmItem = null;
                dlg.destroy();
            }
        }
    }

    Component {
        id: blockUserComponent
        ZConfirmDialog {
            id: blockUserConfirm
            objectName: "blockUserConfirmDialog"
            danger: true
            title: I18n.t("Chặn người này?", "Block this person?")
            message: I18n.t("Người này sẽ không gửi được tin nhắn hay gọi cho bạn. Bạn có thể bỏ chặn bất cứ lúc nào.",
                            "This person will not be able to message or call you. You can unblock at any time.")
            okText: I18n.t("Chặn", "Block")
            onAccepted: ZaloClient.blockList.block(ZaloClient.currentConversationId)
            onClosed: {
                const dlg = blockUserConfirm;
                if (popups.blockUserItem === dlg) popups.blockUserItem = null;
                dlg.destroy();
            }
        }
    }

    Component {
        id: reportMenuComponent
        ZPopupMenu {
            id: reportMenu
            objectName: "reportAbuseMenu"
            onClosed: {
                const m = reportMenu;
                if (popups.reportMenuItem === m) popups.reportMenuItem = null;
                m.destroy();
            }
            contentItem: ColumnLayout {
                spacing: Theme.dp(2)
                ZMenuRow {
                    objectName: "reportReasonSensitive"
                    label: I18n.t("Nội dung nhạy cảm", "Sensitive content")
                    onTriggered: { reportMenu.close(); ZaloClient.reportAbuse(ZaloClient.currentConversationId, false, 1, ""); }
                }
                ZMenuRow {
                    objectName: "reportReasonAnnoy"
                    label: I18n.t("Làm phiền", "Harassment")
                    onTriggered: { reportMenu.close(); ZaloClient.reportAbuse(ZaloClient.currentConversationId, false, 2, ""); }
                }
                ZMenuRow {
                    objectName: "reportReasonFraud"
                    label: I18n.t("Lừa đảo", "Fraud")
                    onTriggered: { reportMenu.close(); ZaloClient.reportAbuse(ZaloClient.currentConversationId, false, 3, ""); }
                }
                ZMenuRow {
                    objectName: "reportReasonOther"
                    label: I18n.t("Lý do khác…", "Other reason…")
                    onTriggered: { reportMenu.close(); popups.reportOtherPopup().open(); }
                }
            }
        }
    }

    Component {
        id: reportOtherComponent
        ZConfirmDialog {
            id: reportOtherConfirm
            objectName: "reportOtherConfirmDialog"
            danger: true
            title: I18n.t("Báo xấu: lý do khác", "Report: other reason")
            okText: I18n.t("Báo xấu", "Report")
            okEnabled: TextUtils.trimmed(reportOtherInput.text) !== ""
            onAboutToShow: reportOtherInput.text = ""
            onAccepted: ZaloClient.reportAbuse(ZaloClient.currentConversationId, false, 0, TextUtils.trimmed(reportOtherInput.text))
            onClosed: {
                const dlg = reportOtherConfirm;
                if (popups.reportOtherItem === dlg) popups.reportOtherItem = null;
                dlg.destroy();
            }
            ZTextField {
                id: reportOtherInput
                Layout.fillWidth: true
                placeholderText: I18n.t("Mô tả ngắn lý do", "Briefly describe the reason")
            }
        }
    }

    Component {
        id: deleteHistoryComponent
        ZConfirmDialog {
            id: deleteHistoryConfirm
            objectName: "deleteHistoryConfirmDialog"
            property string pendingId: ""
            maxWidth: 340
            danger: true
            title: I18n.t("Xóa hội thoại?", "Delete conversation?")
            message: I18n.t("Toàn bộ tin nhắn của hội thoại này sẽ bị xóa ở phía bạn trên mọi thiết bị. Người kia vẫn giữ tin nhắn.",
                            "All messages of this conversation will be deleted for you on every device. The other side keeps them.")
            okText: I18n.t("Xóa", "Delete")
            onAboutToShow: deleteHistoryConfirm.pendingId = ZaloClient.currentConversationId
            onAccepted: ZaloClient.removal.deleteConversationWithUndo(deleteHistoryConfirm.pendingId)
            onClosed: {
                const dlg = deleteHistoryConfirm;
                if (popups.deleteHistoryItem === dlg) popups.deleteHistoryItem = null;
                dlg.destroy();
            }
        }
    }

    Component {
        id: memberMenuComponent
        ZPopupMenu {
            id: memberMenu
            objectName: "memberMenu"
            parent: T.Overlay.overlay
            onClosed: {
                const m = memberMenu;
                if (popups.memberMenuItem === m) popups.memberMenuItem = null;
                m.destroy();
            }
            contentItem: ColumnLayout {
                spacing: Theme.dp(2)
                ZMenuRow {
                    visible: popups.myRole === "owner"
                    icon: popups.menuMemberRole === "admin" ? "group_remove" : "user_check"
                    label: popups.menuMemberRole === "admin" ? I18n.t("Gỡ quyền phó nhóm", "Remove as deputy")
                                                             : I18n.t("Thêm làm phó nhóm", "Make deputy")
                    onTriggered: {
                        memberMenu.close();
                        ZaloClient.groupAdmin.setGroupDeputy(ZaloClient.currentConversationId, popups.menuMemberId,
                                                             popups.menuMemberRole !== "admin");
                    }
                }
                ZMenuRow {
                    visible: popups.myRole === "owner"
                    icon: "shield"
                    label: I18n.t("Chuyển quyền trưởng nhóm", "Transfer ownership")
                    onTriggered: {
                        memberMenu.close();
                        popups.askConfirm("owner", popups.menuMemberId, popups.menuMemberName);
                    }
                }
                ZMenuRow {
                    icon: "group_remove"
                    danger: true
                    label: I18n.t("Xóa khỏi nhóm", "Remove from group")
                    onTriggered: {
                        memberMenu.close();
                        popups.askConfirm("kick", popups.menuMemberId, popups.menuMemberName);
                    }
                }
                ZMenuRow {
                    icon: "block"
                    danger: true
                    label: I18n.t("Chặn khỏi nhóm", "Block from group")
                    onTriggered: {
                        memberMenu.close();
                        popups.askConfirm("block", popups.menuMemberId, popups.menuMemberName);
                    }
                }
            }
        }
    }

    Component {
        id: reminderRemoveComponent
        ZConfirmDialog {
            id: removeReminderConfirm
            objectName: "removeReminderConfirmDialog"
            maxWidth: 320
            danger: true
            title: I18n.t("Xóa nhắc hẹn này?", "Delete this reminder?")
            message: I18n.t("Nhắc hẹn sẽ bị xóa cho mọi thành viên trong nhóm.", "The reminder will be removed for every member of the group.")
            okText: I18n.t("Xóa", "Delete")
            onAccepted: ZaloClient.reminderBoard.remove(popups.reminderRemoveId)
            onClosed: {
                const dlg = removeReminderConfirm;
                if (popups.reminderRemoveItem === dlg) popups.reminderRemoveItem = null;
                dlg.destroy();
            }
        }
    }

    Component {
        id: reminderEditorComponent
        ConversationReminderEditorDialog {
            id: reminderDialog
            editId: popups.reminderEditId
            editTitle: popups.reminderEditTitle
            editEmoji: popups.reminderEditEmoji
            editMs: popups.reminderEditMs
            editRepeat: popups.reminderEditRepeat
            repeatLabels: popups.reminderRepeatLabels
            onSaveRequested: function(id: string, title: string, dateText: string, timeText: string, emoji: string, repeatIndex: int): void {
                popups.saveReminderRequested(id, title, dateText, timeText, emoji, repeatIndex);
            }
            onClosed: {
                const dlg = reminderDialog;
                if (popups.reminderEditorItem === dlg) popups.reminderEditorItem = null;
                dlg.destroy();
            }
        }
    }

    Component {
        id: reminderDetailComponent
        ConversationReminderDetailDialog {
            id: reminderDetailDialog
            reminderDetail: popups.reminderDetail
            hostWidth: popups.width
            hostHeight: popups.height
            onEditRequested: function(id: string, title: string, emoji: string, startTime: real, repeat: int): void {
                popups.openReminderEditor(id, title, emoji, startTime, repeat);
            }
            onDeleteRequested: function(id: string): void {
                popups.confirmRemoveReminder(id);
            }
            onClosed: {
                const dlg = reminderDetailDialog;
                if (popups.reminderDetailItem === dlg) popups.reminderDetailItem = null;
                ZaloClient.reminderBoard.closeDetail();
                dlg.destroy();
            }
        }
    }
}
